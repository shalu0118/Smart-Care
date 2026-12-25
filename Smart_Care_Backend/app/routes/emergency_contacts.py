import re

from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import EmergencyContact

emergency_bp = Blueprint("emergency", __name__)

MAX_CONTACTS = 5
RECOMMENDED_MIN = 3


def _clean_phone(raw):
    """Remove spaces, dashes and brackets. Returns None if it is not a valid number."""
    phone = re.sub(r"[\s\-()]", "", raw or "")
    if re.fullmatch(r"\+?\d{7,15}", phone):
        return phone
    return None


def _read_fields(data):
    """Returns (fields, error_message). One of the two is None."""
    name = (data.get("name") or "").strip()
    relationship = (data.get("relationship") or "").strip()
    phone = _clean_phone(data.get("phone"))

    if not name:
        return None, "name is required"
    if len(name) > 100:
        return None, "name is too long"
    if len(relationship) > 50:
        return None, "relationship is too long"
    if phone is None:
        return None, "enter a valid phone number"

    return {"name": name, "relationship": relationship, "phone": phone}, None


def _own_contact(contact_id, user_id):
    return EmergencyContact.query.filter_by(id=contact_id, user_id=user_id).first()


@emergency_bp.route("/api/emergency/contacts", methods=["GET"])
@jwt_required()
def list_contacts():
    user_id = int(get_jwt_identity())
    contacts = (
        EmergencyContact.query.filter_by(user_id=user_id)
        .order_by(EmergencyContact.id)
        .all()
    )
    return jsonify({
        "status": "success",
        "contacts": [c.to_dict() for c in contacts],
        "max_contacts": MAX_CONTACTS,
        "recommended_min": RECOMMENDED_MIN,
    }), 200


@emergency_bp.route("/api/emergency/contacts", methods=["POST"])
@jwt_required()
def add_contact():
    user_id = int(get_jwt_identity())
    fields, error = _read_fields(request.get_json(silent=True) or {})
    if error:
        return jsonify({"status": "error", "message": error}), 400

    existing = EmergencyContact.query.filter_by(user_id=user_id).all()
    if len(existing) >= MAX_CONTACTS:
        return jsonify({
            "status": "error",
            "message": f"You can add up to {MAX_CONTACTS} emergency contacts",
        }), 400
    if any(c.phone == fields["phone"] for c in existing):
        return jsonify({
            "status": "error",
            "message": "This number is already in your emergency contacts",
        }), 409

    contact = EmergencyContact(user_id=user_id, **fields)
    db.session.add(contact)
    db.session.commit()
    return jsonify({"status": "success", "contact": contact.to_dict()}), 201


@emergency_bp.route("/api/emergency/contacts/<int:contact_id>", methods=["PUT"])
@jwt_required()
def update_contact(contact_id):
    user_id = int(get_jwt_identity())
    contact = _own_contact(contact_id, user_id)
    if contact is None:
        return jsonify({"status": "error", "message": "Contact not found"}), 404

    fields, error = _read_fields(request.get_json(silent=True) or {})
    if error:
        return jsonify({"status": "error", "message": error}), 400

    clash = EmergencyContact.query.filter(
        EmergencyContact.user_id == user_id,
        EmergencyContact.phone == fields["phone"],
        EmergencyContact.id != contact_id,
    ).first()
    if clash:
        return jsonify({
            "status": "error",
            "message": "This number is already in your emergency contacts",
        }), 409

    contact.name = fields["name"]
    contact.relationship = fields["relationship"]
    contact.phone = fields["phone"]
    db.session.commit()
    return jsonify({"status": "success", "contact": contact.to_dict()}), 200


@emergency_bp.route("/api/emergency/contacts/<int:contact_id>", methods=["DELETE"])
@jwt_required()
def delete_contact(contact_id):
    user_id = int(get_jwt_identity())
    contact = _own_contact(contact_id, user_id)
    if contact is None:
        return jsonify({"status": "error", "message": "Contact not found"}), 404

    db.session.delete(contact)
    db.session.commit()
    return jsonify({"status": "success"}), 200