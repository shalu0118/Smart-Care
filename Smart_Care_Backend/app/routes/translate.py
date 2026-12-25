from flask import Blueprint, request, jsonify
from flask_jwt_extended import jwt_required
from app.services.translator import translate_text, SUPPORTED

translate_bp = Blueprint("translate", __name__)

MAX_TEXT_CHARS = 5000


@translate_bp.route("/api/translate", methods=["POST"])
@jwt_required()
def translate():
    data = request.get_json(silent=True) or {}
    text = data.get("text", "")
    target = data.get("target", "en")

    if not isinstance(text, str) or not text.strip():
        return jsonify({"error": "text is required"}), 400
    if len(text) > MAX_TEXT_CHARS:
        return jsonify({"error": "text is too long"}), 400
    if target not in SUPPORTED:
        return jsonify({"error": "target must be one of: en, ta, kn, hi, te"}), 400

    translated = translate_text(text, target=target)
    return jsonify({"translated": translated, "target": target}), 200


@translate_bp.route("/api/translate/languages", methods=["GET"])
def languages():
    return jsonify({"languages": SUPPORTED}), 200