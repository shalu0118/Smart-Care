from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import VitalsLog

vitals_bp = Blueprint("vitals", __name__)


@vitals_bp.route("/api/vitals/sync", methods=["POST"])
@jwt_required()
def sync_vitals():
    user_id = get_jwt_identity()
    data = request.get_json() or {}

    entry = VitalsLog(
        user_id=user_id,
        heart_rate=data.get("heart_rate"),
        spo2=data.get("spo2"),
        blood_sugar=data.get("blood_sugar"),
        source=data.get("source", "manual"),
    )
    db.session.add(entry)
    db.session.commit()

    return jsonify({"status": "success", "vitals": entry.to_dict()}), 201


@vitals_bp.route("/api/vitals/latest", methods=["GET"])
@jwt_required()
def latest_vitals():
    user_id = get_jwt_identity()
    entry = VitalsLog.query.filter_by(user_id=user_id).order_by(VitalsLog.recorded_at.desc()).first()
    if not entry:
        return jsonify({"status": "success", "vitals": None}), 200
    return jsonify({"status": "success", "vitals": entry.to_dict()}), 200
