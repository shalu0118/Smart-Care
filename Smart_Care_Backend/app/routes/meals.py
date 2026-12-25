from flask import Blueprint, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.models import UserProfile
from app.services.meal_recommender import get_recommendations

meals_bp = Blueprint("meals", __name__)


@meals_bp.route("/api/meals/recommendations", methods=["GET"])
@jwt_required()
def meal_recommendations():
    profile = UserProfile.query.get(int(get_jwt_identity()))
    if not profile:
        return jsonify({"status": "error", "message": "Profile not found"}), 404

    return jsonify({
        "status": "success",
        "recommendations": get_recommendations(profile),
    }), 200