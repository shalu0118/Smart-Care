from flask import Blueprint, request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import UserProfile
from app.routes.notifications import add_notification
from app.services.drug_safety_checker import check_drug_safety
from app.services.medicine_info import lookup_medicine
from app.services.translator import translate_text, SUPPORTED

drug_safety_bp = Blueprint("drug_safety", __name__)


@drug_safety_bp.route("/api/prescription/medicine-info", methods=["POST"])
@jwt_required()
def medicine_info():
    """Why each medicine is used, in simple words, in the user's language."""
    data = request.get_json() or {}
    medicine_names = data.get("medicine_names")

    if not medicine_names or not isinstance(medicine_names, list):
        return jsonify({"status": "error", "message": "medicine_names (list) is required"}), 400

    language = data.get("language") or "en"
    if language not in SUPPORTED:
        language = "en"

    translated = {}  # the same purpose is translated only once
    results = []
    for name in medicine_names:
        info = lookup_medicine(str(name))
        purpose = info["purpose"]
        if purpose and language != "en":
            if purpose not in translated:
                translated[purpose] = translate_text(purpose, target=language, source="en")
            purpose = translated[purpose]
        results.append({
            "medicine_name": name,
            "found": info["found"],
            "generic": info["generic"],
            "purpose": purpose,
            "approximate": info["approximate"],
        })

    return jsonify({"status": "success", "medicine_info": results}), 200


@drug_safety_bp.route("/api/prescription/safety-check", methods=["POST"])
@jwt_required()
def safety_check():
    data = request.get_json(silent=True) or {}
    medicine_names = data.get("medicine_names")

    if not medicine_names or not isinstance(medicine_names, list):
        return jsonify({"status": "error", "message": "medicine_names (list) is required"}), 400

    user_id = get_jwt_identity()
    user_profile = UserProfile.query.get(user_id)

    if not user_profile:
        return jsonify({"status": "error", "message": "User profile not found"}), 404

    results = [check_drug_safety(name, user_profile) for name in medicine_names]

    for r in results:
        if r["status"] == "warning":
            add_notification(
                user_id, "clinical", f"Safety warning: {r['medicine_name']}",
                " ".join(f"{f}." for f in r["flags"]), level="warning",
            )
    db.session.commit()

    return jsonify({
        "status": "success",
        "safety_results": results
    }), 200