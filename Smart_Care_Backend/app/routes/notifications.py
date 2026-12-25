from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import Notification

notifications_bp = Blueprint("notifications", __name__)


def add_notification(user_id, category, title, message, level="info"):
    """Adds a notification to the session. The caller commits.

    category: medication, clinical or system. level: info, warning or urgent.
    An identical unread notification is not added twice.
    """
    same = Notification.query.filter_by(
        user_id=user_id, title=title, message=message, is_read=False
    ).first()
    if same:
        return same
    n = Notification(
        user_id=user_id, category=category, level=level,
        title=title, message=message,
    )
    db.session.add(n)
    return n


def _mine(user_id, data):
    """The user's notifications picked by "ids", or all of them if "all" is true."""
    q = Notification.query.filter_by(user_id=user_id)
    if data.get("all"):
        return q
    ids = data.get("ids") or []
    return q.filter(Notification.id.in_(ids))


@notifications_bp.route("/api/notifications", methods=["GET"])
@jwt_required()
def list_notifications():
    user_id = get_jwt_identity()
    items = (
        Notification.query.filter_by(user_id=user_id)
        .order_by(Notification.created_at.desc())
        .limit(100)
        .all()
    )
    return jsonify({
        "status": "success",
        "notifications": [n.to_dict() for n in items],
    }), 200


@notifications_bp.route("/api/notifications/read", methods=["POST"])
@jwt_required()
def mark_read():
    user_id = get_jwt_identity()
    data = request.get_json() or {}
    _mine(user_id, data).update({"is_read": True}, synchronize_session=False)
    db.session.commit()
    return jsonify({"status": "success"}), 200


@notifications_bp.route("/api/notifications/delete", methods=["POST"])
@jwt_required()
def delete_notifications():
    user_id = get_jwt_identity()
    data = request.get_json() or {}
    _mine(user_id, data).delete(synchronize_session=False)
    db.session.commit()
    return jsonify({"status": "success"}), 200