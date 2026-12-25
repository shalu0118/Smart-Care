from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required
from app.services.emergency_detector import is_emergency
from app.services.symptom_classifier import predict_disease

symptom_bp = Blueprint("symptom", __name__)


@symptom_bp.route("/api/symptom", methods=["POST"])
@jwt_required()
def check_symptom():
    data = request.get_json(silent=True) or {}
    symptom_text = data.get("symptom_text")

    if not symptom_text:
        return jsonify({"status": "error", "message": "symptom_text is required"}), 400

    predicted_disease = predict_disease(symptom_text)

    return jsonify({
        "status": "success",
        "symptom_text": symptom_text,
        "predicted_disease": predicted_disease,
        "emergency": is_emergency(symptom_text),
    }), 200
