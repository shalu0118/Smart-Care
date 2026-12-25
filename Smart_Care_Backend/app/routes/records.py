import os
import secrets
import uuid
from datetime import datetime

from flask import Blueprint, current_app, jsonify, request, send_from_directory
from flask_jwt_extended import jwt_required, get_jwt_identity
from werkzeug.utils import secure_filename

from app.extensions import db
from app.models import MedicalRecord

records_bp = Blueprint("records", __name__)

ALLOWED_TYPES = {
    "pdf": "application/pdf",
    "jpg": "image/jpeg",
    "jpeg": "image/jpeg",
    "png": "image/png",
}
MAX_FILE_BYTES = 10 * 1024 * 1024  # 10 MB
RECENT_LIMIT = 10
MOST_VIEWED_LIMIT = 10


def _upload_folder():
    folder = current_app.config.get("UPLOAD_FOLDER") or os.path.join(
        os.path.dirname(current_app.root_path), "uploads", "records"
    )
    os.makedirs(folder, exist_ok=True)
    return folder


def _own_record(record_id, user_id):
    return MedicalRecord.query.filter_by(id=record_id, user_id=user_id).first()


def _not_found():
    return jsonify({"status": "error", "message": "Record not found"}), 404


@records_bp.route("/api/records", methods=["GET"])
@jwt_required()
def list_records():
    """view = all (default), favorites, recent or most_viewed."""
    user_id = int(get_jwt_identity())
    view = request.args.get("view", "all")
    query = MedicalRecord.query.filter_by(user_id=user_id)

    if view == "favorites":
        query = query.filter(MedicalRecord.is_favorite.is_(True)).order_by(
            MedicalRecord.is_highlighted.desc(), MedicalRecord.uploaded_at.desc()
        )
    elif view == "recent":
        query = (
            query.filter(MedicalRecord.last_viewed_at.isnot(None))
            .order_by(MedicalRecord.last_viewed_at.desc())
            .limit(RECENT_LIMIT)
        )
    elif view == "most_viewed":
        query = (
            query.filter(MedicalRecord.view_count > 0)
            .order_by(MedicalRecord.view_count.desc(), MedicalRecord.last_viewed_at.desc())
            .limit(MOST_VIEWED_LIMIT)
        )
    else:
        # highlighted records stay at the top of the full list
        query = query.order_by(
            MedicalRecord.is_highlighted.desc(), MedicalRecord.uploaded_at.desc()
        )

    return jsonify({
        "status": "success",
        "records": [r.to_dict() for r in query.all()],
    }), 200


@records_bp.route("/api/records/upload", methods=["POST"])
@jwt_required()
def upload_record():
    user_id = int(get_jwt_identity())
    upload = request.files.get("file")

    # No file in the request: keep the old behaviour and save the details only.
    if upload is None:
        data = request.get_json(silent=True) or {}
        title = (data.get("title") or "").strip()
        if not title:
            return jsonify({"status": "error", "message": "title is required"}), 400
        record = MedicalRecord(
            user_id=user_id,
            title=title[:150],
            record_type=(data.get("record_type") or "report")[:50],
            filename=data.get("filename"),
        )
        db.session.add(record)
        db.session.commit()
        return jsonify({"status": "success", "record": record.to_dict()}), 201

    original = secure_filename(upload.filename or "") or "record"
    extension = original.rsplit(".", 1)[-1].lower() if "." in original else ""
    if extension not in ALLOWED_TYPES:
        return jsonify({
            "status": "error",
            "message": "Only PDF, JPG or PNG files are allowed",
        }), 400

    upload.stream.seek(0, os.SEEK_END)
    size = upload.stream.tell()
    upload.stream.seek(0)
    if size == 0:
        return jsonify({"status": "error", "message": "The file is empty"}), 400
    if size > MAX_FILE_BYTES:
        return jsonify({
            "status": "error",
            "message": "The file is too large. The limit is 10 MB",
        }), 400

    title = (request.form.get("title") or "").strip()
    if not title:
        title = original.rsplit(".", 1)[0]
    record_type = (request.form.get("record_type") or "report").strip() or "report"

    stored_name = f"{uuid.uuid4().hex}.{extension}"
    upload.save(os.path.join(_upload_folder(), stored_name))

    record = MedicalRecord(
        user_id=user_id,
        title=title[:150],
        record_type=record_type[:50],
        filename=original[:200],
        stored_name=stored_name,
        mime_type=ALLOWED_TYPES[extension],
        file_size=size,
    )
    db.session.add(record)
    db.session.commit()
    return jsonify({"status": "success", "record": record.to_dict()}), 201


@records_bp.route("/api/records/<int:record_id>/file", methods=["GET"])
@jwt_required()
def open_record_file(record_id):
    """Sends the file. Each call counts as one view, unless ?count=0 is given
    (the app uses that when it only downloads the file to share it)."""
    user_id = int(get_jwt_identity())
    record = _own_record(record_id, user_id)
    if not record:
        return _not_found()
    if not record.stored_name:
        return jsonify({
            "status": "error",
            "message": "This record has no file attached",
        }), 404

    folder = _upload_folder()
    if not os.path.isfile(os.path.join(folder, record.stored_name)):
        return jsonify({
            "status": "error",
            "message": "The file is missing on the server",
        }), 404

    if request.args.get("count") != "0":
        record.view_count = (record.view_count or 0) + 1
        record.last_viewed_at = datetime.utcnow()
        db.session.commit()

    return send_from_directory(
        folder,
        record.stored_name,
        mimetype=record.mime_type,
        as_attachment=False,
        download_name=record.filename or record.stored_name,
    )


def _set_flag(record_id, field):
    """Sets a true/false field from {"value": true}. With no value it flips the field."""
    user_id = int(get_jwt_identity())
    record = _own_record(record_id, user_id)
    if not record:
        return _not_found()

    data = request.get_json(silent=True) or {}
    value = data.get("value")
    if not isinstance(value, bool):
        value = not bool(getattr(record, field))
    setattr(record, field, value)
    db.session.commit()
    return jsonify({"status": "success", "record": record.to_dict()}), 200


@records_bp.route("/api/records/<int:record_id>/favorite", methods=["PUT"])
@jwt_required()
def set_favorite(record_id):
    return _set_flag(record_id, "is_favorite")


@records_bp.route("/api/records/<int:record_id>/highlight", methods=["PUT"])
@jwt_required()
def set_highlight(record_id):
    return _set_flag(record_id, "is_highlighted")


@records_bp.route("/api/records/<int:record_id>/share", methods=["POST"])
@jwt_required()
def share_record(record_id):
    user_id = get_jwt_identity()
    record = MedicalRecord.query.filter_by(id=record_id, user_id=user_id).first()
    if not record:
        return jsonify({"status": "error", "message": "Record not found"}), 404

    record.share_token = secrets.token_urlsafe(16)
    db.session.commit()

    return jsonify({
        "status": "success",
        "share_url": f"/api/records/shared/{record.share_token}",
    }), 200


@records_bp.route("/api/records/scan", methods=["POST"])
@jwt_required()
def scan_record():
    # OCR (prescription/lab scanning) is Module 3 on the project roadmap and
    # isn't built yet. This is a placeholder response so the frontend has
    # something to call until that module is implemented.
    return jsonify({
        "status": "error",
        "message": "OCR scanning is part of Module 3 (Prescription Scanner), not yet implemented."
    }), 501