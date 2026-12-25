import re
from datetime import datetime

from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import Reminder
from app.routes.notifications import add_notification

reminders_bp = Blueprint("reminders", __name__)

KINDS = ("tablet", "refill", "appointment", "other")
SLOTS = ("morning", "afternoon", "night")
TIME_PATTERN = r"([01]\d|2[0-3]):[0-5]\d"
LABELS = {
    "tablet": "Tablet reminder",
    "refill": "Refill reminder",
    "appointment": "Doctor appointment",
    "other": "Reminder",
}


def _error(message):
    return jsonify({"status": "error", "message": message}), 400


@reminders_bp.route("/api/reminders", methods=["GET"])
@jwt_required()
def list_reminders():
    user_id = get_jwt_identity()
    reminders = Reminder.query.filter_by(user_id=user_id).all()

    # A reminder without a date repeats every day, so a dose marked taken on an
    # earlier day is open again. Dated reminders stay done.
    today = datetime.utcnow().date()
    changed = False
    for r in reminders:
        if not r.dose_date and r.taken and r.taken_at and r.taken_at.date() < today:
            r.taken = False
            r.taken_at = None
            changed = True
    if changed:
        db.session.commit()

    # Daily ones first, then dated ones by date. Times are "HH:mm", so text order works.
    reminders.sort(key=lambda r: (r.dose_date or "", r.dose_time or "99:99"))
    return jsonify({"status": "success", "reminders": [r.to_dict() for r in reminders]}), 200


@reminders_bp.route("/api/reminders", methods=["POST"])
@jwt_required()
def create_reminder():
    user_id = get_jwt_identity()
    data = request.get_json() or {}

    title = (data.get("medicine_name") or "").strip()
    if not title:
        return _error("medicine_name is required")

    kind = data.get("kind") or "tablet"
    if kind not in KINDS:
        return _error("kind must be one of: " + ", ".join(KINDS))

    dose_date = data.get("dose_date") or None
    if dose_date:
        try:
            datetime.strptime(dose_date, "%Y-%m-%d")
        except ValueError:
            return _error("dose_date must look like 2026-11-20")
    elif kind != "tablet":
        return _error("A date is required for this kind of reminder")

    note = (data.get("note") or "").strip() or None

    # Tablets can come with several doses a day, each with its own time:
    # "doses": [{"slot": "morning", "dose_time": "08:00"}, ...]
    doses = data.get("doses")
    if doses is not None:
        if kind != "tablet":
            return _error("doses can only be used for tablets")
        if not isinstance(doses, list) or not doses:
            return _error("doses must be a list with at least one dose")
        seen = set()
        for d in doses:
            slot, t = d.get("slot"), d.get("dose_time")
            if slot not in SLOTS or slot in seen:
                return _error("each dose needs a different slot: " + ", ".join(SLOTS))
            if not t or not re.fullmatch(TIME_PATTERN, t):
                return _error("each dose needs a dose_time like 08:30")
            seen.add(slot)

        created = []
        for d in sorted(doses, key=lambda d: d["dose_time"]):
            r = Reminder(
                user_id=user_id, medicine_name=title, kind="tablet",
                dose_time=d["dose_time"], dose_date=dose_date, note=note,
                slot=d["slot"],
            )
            db.session.add(r)
            created.append(r)

        parts = ", ".join(f"{r.slot} {r.dose_time}" for r in created)
        when = dose_date or "every day"
        add_notification(
            user_id, "medication", f"{LABELS['tablet']} set",
            f"{title}: {parts}, {when}.",
        )
        db.session.commit()
        return jsonify({
            "status": "success",
            "reminders": [r.to_dict() for r in created],
        }), 201

    dose_time = data.get("dose_time")
    if dose_time and not re.fullmatch(TIME_PATTERN, dose_time):
        return _error("dose_time must look like 08:30")

    reminder = Reminder(
        user_id=user_id,
        medicine_name=title,
        kind=kind,
        dose_time=dose_time,
        dose_date=dose_date,
        note=note,
    )
    db.session.add(reminder)

    when = f"{dose_date or 'every day'}" + (f" at {dose_time}" if dose_time else "")
    add_notification(
        user_id, "medication", f"{LABELS[kind]} set",
        f"{title}: {when}.",
    )
    db.session.commit()
    return jsonify({"status": "success", "reminder": reminder.to_dict()}), 201


@reminders_bp.route("/api/reminders/mark-taken", methods=["POST"])
@jwt_required()
def mark_taken():
    user_id = get_jwt_identity()
    data = request.get_json() or {}
    reminder_id = data.get("reminder_id")

    reminder = Reminder.query.filter_by(id=reminder_id, user_id=user_id).first()
    if not reminder:
        return jsonify({"status": "error", "message": "Reminder not found"}), 404

    reminder.taken = not reminder.taken
    reminder.taken_at = datetime.utcnow() if reminder.taken else None
    db.session.commit()

    return jsonify({"status": "success", "reminder": reminder.to_dict()}), 200


@reminders_bp.route("/api/reminders/<int:reminder_id>", methods=["PUT"])
@jwt_required()
def update_reminder(reminder_id):
    """Edit one reminder (one dose of a tablet). Only the fields sent are changed."""
    user_id = get_jwt_identity()
    reminder = Reminder.query.filter_by(id=reminder_id, user_id=user_id).first()
    if not reminder:
        return jsonify({"status": "error", "message": "Reminder not found"}), 404

    data = request.get_json() or {}
    changes = {}

    # Check everything first, so a bad value never leaves a half-changed reminder.
    if "medicine_name" in data:
        title = (data.get("medicine_name") or "").strip()
        if not title:
            return _error("medicine_name cannot be empty")
        changes["medicine_name"] = title

    if "dose_time" in data:
        t = data.get("dose_time")
        if not t or not re.fullmatch(TIME_PATTERN, t):
            return _error("dose_time must look like 08:30")
        changes["dose_time"] = t

    if "slot" in data:
        if reminder.kind != "tablet":
            return _error("slot can only be used for tablets")
        if data.get("slot") not in SLOTS:
            return _error("slot must be one of: " + ", ".join(SLOTS))
        changes["slot"] = data["slot"]

    if "dose_date" in data:
        dose_date = data.get("dose_date") or None
        if dose_date:
            try:
                datetime.strptime(dose_date, "%Y-%m-%d")
            except ValueError:
                return _error("dose_date must look like 2026-11-20")
        elif reminder.kind != "tablet":
            return _error("A date is required for this kind of reminder")
        changes["dose_date"] = dose_date

    if "note" in data:
        changes["note"] = (data.get("note") or "").strip() or None

    for field, value in changes.items():
        setattr(reminder, field, value)
    db.session.commit()

    return jsonify({"status": "success", "reminder": reminder.to_dict()}), 200


@reminders_bp.route("/api/reminders/<int:reminder_id>", methods=["DELETE"])
@jwt_required()
def delete_reminder(reminder_id):
    user_id = get_jwt_identity()
    reminder = Reminder.query.filter_by(id=reminder_id, user_id=user_id).first()
    if not reminder:
        return jsonify({"status": "error", "message": "Reminder not found"}), 404

    db.session.delete(reminder)
    db.session.commit()
    return jsonify({"status": "success"}), 200