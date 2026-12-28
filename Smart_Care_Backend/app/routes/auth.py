import os
import secrets
import re
from datetime import datetime, timedelta

from flask import Blueprint, jsonify, request
from sqlalchemy import func
from werkzeug.security import generate_password_hash, check_password_hash
from flask_jwt_extended import jwt_required, create_access_token, get_jwt_identity
from app.extensions import db, limiter
from app.models import UserProfile, PasswordResetCode
from app.services.mailer import send_email

auth_bp = Blueprint("auth", __name__)


EMAIL_PATTERN = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
MIN_PASSWORD_LENGTH = 8


@auth_bp.route("/api/user/profile", methods=["POST"])
@limiter.limit("10 per hour")
def create_profile():
    data = request.get_json(silent=True) or {}

    if not data.get("name") or not data.get("age"):
        return jsonify({"status": "error", "message": "Name and Age are required!"}), 400
    if not data.get("email") or not data.get("password"):
        return jsonify({"status": "error", "message": "Email and password are required!"}), 400

    email = str(data.get("email")).strip().lower()
    password = str(data.get("password"))

    if not EMAIL_PATTERN.match(email) or len(email) > 120:
        return jsonify({"status": "error", "message": "Please enter a valid email address"}), 400
    if len(password) < MIN_PASSWORD_LENGTH:
        return jsonify({
            "status": "error",
            "message": f"Password must be at least {MIN_PASSWORD_LENGTH} characters",
        }), 400
    if _find_user_by_email(email):
        return jsonify({"status": "error", "message": "An account with this email already exists"}), 409

    new_user = UserProfile(
        name=data.get("name"),
        email=email,
        password_hash=generate_password_hash(password),
        age=data.get("age"),
        height=data.get("height"),
        weight=data.get("weight"),
        allergies=data.get("allergies"),
        existing_conditions=data.get("existing_conditions"),
        current_medications=data.get("current_medications"),
    )
    db.session.add(new_user)
    db.session.commit()

    return jsonify({
        "status": "success",
        "message": "User profile created successfully!",
        "user": new_user.to_dict(),
    }), 201


@auth_bp.route("/api/user/profile/<int:user_id>", methods=["GET"])
@jwt_required()
def get_profile(user_id):
    # A user may only read their own profile.
    if str(user_id) != get_jwt_identity():
        return jsonify({"status": "error", "message": "Not allowed"}), 403
    user = UserProfile.query.get(user_id)
    if not user:
        return jsonify({"status": "error", "message": "User not found"}), 404
    return jsonify({"status": "success", "user": user.to_dict()}), 200

@auth_bp.route("/api/auth/me", methods=["PUT"])
@jwt_required()
def update_current_user():
    user_id = get_jwt_identity()
    user = UserProfile.query.get(user_id)
    if not user:
        return jsonify({"status": "error", "message": "User not found"}), 404

    data = request.get_json() or {}

    if "age" in data:
        user.age = data["age"]
    if "height" in data:
        user.height = data["height"]
    if "weight" in data:
        user.weight = data["weight"]
    if "allergies" in data:
        user.allergies = data["allergies"]
    if "existing_conditions" in data:
        user.existing_conditions = data["existing_conditions"]
    if "current_medications" in data:
        user.current_medications = data["current_medications"]

    db.session.commit()

    return jsonify({"status": "success", "user": user.to_dict()}), 200

@auth_bp.route("/api/auth/login", methods=["POST"])
@limiter.limit("5 per minute")
def auth_login():
    data = request.get_json(silent=True) or {}
    email = str(data.get("email") or "").strip().lower()
    user = _find_user_by_email(email)

    if user and check_password_hash(user.password_hash, data.get("password", "")):
        access_token = create_access_token(identity=str(user.id))
        return jsonify({
            "status": "success",
            "access_token": access_token,
            "user": user.to_dict(),
        }), 200

    return jsonify({"status": "error", "message": "Invalid email or password"}), 401


# Kept for backward compatibility with earlier testing
@auth_bp.route("/api/login", methods=["POST"])
def login():
    return auth_login()


RESET_CODE_MINUTES = 10
RESET_MAX_ATTEMPTS = 5
RESET_RESEND_SECONDS = 60


def _find_user_by_email(email):
    return UserProfile.query.filter(func.lower(UserProfile.email) == email).first()


@auth_bp.route("/api/auth/forgot-password", methods=["POST"])
@limiter.limit("10 per hour")
def forgot_password():
    # Step 1: email a 6-digit code. The reply is the same whether or not the email is registered.
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    generic = jsonify({
        "status": "success",
        "message": "If that email is registered, a reset code has been sent.",
    })

    if not email:
        return jsonify({"status": "error", "message": "Email is required"}), 400

    user = _find_user_by_email(email)
    if not user:
        return generic, 200

    # Do not send a new code if one was sent in the last minute.
    latest = (PasswordResetCode.query.filter_by(user_id=user.id)
              .order_by(PasswordResetCode.id.desc()).first())
    if latest and latest.created_at > datetime.utcnow() - timedelta(seconds=RESET_RESEND_SECONDS):
        return generic, 200

    # Old unused codes stop working.
    PasswordResetCode.query.filter_by(user_id=user.id, used=False).update({"used": True})

    code = f"{secrets.randbelow(1000000):06d}"
    db.session.add(PasswordResetCode(
        user_id=user.id,
        code_hash=generate_password_hash(code),
        expires_at=datetime.utcnow() + timedelta(minutes=RESET_CODE_MINUTES),
    ))
    db.session.commit()

    try:
        send_email(
            user.email,
            "Your Smart Care password reset code",
            f"Your Smart Care password reset code is {code}.\n\n"
            f"It works for {RESET_CODE_MINUTES} minutes. "
            "If you did not ask for this, you can ignore this email.",
        )
    except Exception as e:
        # The error goes to the terminal only, never to the app.
        print(f"[forgot-password] could not send email: {e}")

    return generic, 200


@auth_bp.route("/api/auth/reset-password", methods=["POST"])
@limiter.limit("10 per hour")
def reset_password():
    # Step 2: check the code from the email and set the new password.
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    code = str(data.get("code") or "").strip()
    new_password = data.get("new_password") or ""

    if not email or not code or not new_password:
        return jsonify({"status": "error", "message": "Email, code and new password are required"}), 400
    if len(new_password) < 8:
        return jsonify({"status": "error", "message": "New password must be at least 8 characters"}), 400

    invalid = (jsonify({"status": "error", "message": "The code is wrong or has expired"}), 400)

    user = _find_user_by_email(email)
    if not user:
        return invalid

    record = (PasswordResetCode.query.filter_by(user_id=user.id, used=False)
              .order_by(PasswordResetCode.id.desc()).first())
    if not record or record.expires_at < datetime.utcnow():
        return invalid

    if record.attempts >= RESET_MAX_ATTEMPTS:
        record.used = True
        db.session.commit()
        return invalid

    if not check_password_hash(record.code_hash, code):
        record.attempts += 1
        db.session.commit()
        return invalid

    user.password_hash = generate_password_hash(new_password)
    record.used = True
    db.session.commit()

    return jsonify({"status": "success", "message": "Password updated. You can log in now."}), 200


@auth_bp.route("/api/auth/google", methods=["POST"])
def auth_google():
    # Requires a real Google OAuth client ID/secret from Google Cloud Console,
    # plus the google-auth library to verify the id_token sent from Flutter.
    # Not usable until those credentials are added.
    return jsonify({
        "status": "error",
        "message": "Google sign-in requires a Google Cloud OAuth client ID to be configured."
    }), 501


@auth_bp.route("/api/auth/abha", methods=["POST"])
def auth_abha():
    # ABHA (Ayushman Bharat Health Account) is India's national health ID system.
    # Integration requires registering as a partner with the National Health Authority
    # and their sandbox/production API credentials. Not usable until that's set up.
    return jsonify({
        "status": "error",
        "message": "ABHA sign-in requires National Health Authority partner API credentials."
    }), 501

## Add this route inside app/routes/auth.py, alongside your other auth routes
## (needs: from flask_jwt_extended import jwt_required, get_jwt_identity
##         from app.models import UserProfile   -- adjust import to match your actual models path)

@auth_bp.route("/api/auth/me", methods=["GET"])
@jwt_required()
def get_current_user():
    user_id = get_jwt_identity()
    user = UserProfile.query.get(user_id)
    if not user:
        return jsonify({"status": "error", "message": "User not found"}), 404
    return jsonify({"status": "success", "user": user.to_dict()}), 200

@auth_bp.route("/api/auth/me", methods=["DELETE"])
@jwt_required()
@limiter.limit("5 per hour")
def delete_account():
    # Deletes the account and everything saved for it. The password must be sent again.
    from app.routes.records import _upload_folder
    from app.models import (
        MedicalRecord, Reminder, VitalsLog, HydrationLog, Prescription,
        Notification, Appointment, EmergencyContact, ChatSession,
    )
    from app.models.settings import UserSettings

    user_id = int(get_jwt_identity())
    user = UserProfile.query.get(user_id)
    if not user:
        return jsonify({"status": "error", "message": "User not found"}), 404

    data = request.get_json(silent=True) or {}
    if not check_password_hash(user.password_hash, str(data.get("password") or "")):
        return jsonify({"status": "error", "message": "Password is incorrect"}), 403

    # Remember the uploaded files, because the rows that name them are about to go.
    stored_files = [
        r.stored_name
        for r in MedicalRecord.query.filter_by(user_id=user_id).all()
        if r.stored_name
    ]

    for model in (
        MedicalRecord, Reminder, VitalsLog, HydrationLog, Prescription,
        Notification, Appointment, EmergencyContact, ChatSession,
        PasswordResetCode, UserSettings,
    ):
        model.query.filter_by(user_id=user_id).delete(synchronize_session=False)
    db.session.delete(user)
    db.session.commit()

    folder = _upload_folder()
    for name in stored_files:
        try:
            path = os.path.join(folder, os.path.basename(name))
            if os.path.isfile(path):
                os.remove(path)
        except OSError as e:
            print(f"[delete-account] could not remove a file: {e}")

    return jsonify({"status": "success", "message": "Your account and data were deleted."}), 200