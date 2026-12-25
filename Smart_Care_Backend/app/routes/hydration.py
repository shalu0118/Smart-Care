from datetime import date, timedelta

from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import HydrationLog

hydration_bp = Blueprint("hydration", __name__)


def _get_or_create_today_log(user_id):
    today_log = HydrationLog.query.filter_by(user_id=user_id, log_date=date.today()).first()
    if not today_log:
        today_log = HydrationLog(user_id=user_id, log_date=date.today(), liters=0.0)
        db.session.add(today_log)
        db.session.commit()
    return today_log


def _current_streak(user_id):
    logs = (
        HydrationLog.query.filter_by(user_id=user_id)
        .filter(HydrationLog.liters >= HydrationLog.goal_liters)
        .order_by(HydrationLog.log_date.desc())
        .all()
    )
    streak = 0
    expected_day = date.today()
    for log in logs:
        if log.log_date == expected_day:
            streak += 1
            expected_day = expected_day - timedelta(days=1)
        else:
            break
    return streak


@hydration_bp.route("/api/hydration/today", methods=["GET"])
@jwt_required()
def hydration_today():
    user_id = get_jwt_identity()
    today_log = _get_or_create_today_log(user_id)
    result = today_log.to_dict()
    result["streak_days"] = _current_streak(user_id)
    return jsonify({"status": "success", "hydration": result}), 200


@hydration_bp.route("/api/hydration/add-water", methods=["POST"])
@jwt_required()
def add_water():
    user_id = get_jwt_identity()
    data = request.get_json() or {}
    amount = data.get("amount_liters", 0.25)

    today_log = _get_or_create_today_log(user_id)
    today_log.liters = min(today_log.liters + amount, today_log.goal_liters)

    if today_log.liters >= today_log.goal_liters and today_log.star_points == 0:
        today_log.star_points = 50

    db.session.commit()

    result = today_log.to_dict()
    result["streak_days"] = _current_streak(user_id)
    return jsonify({"status": "success", "hydration": result}), 200
