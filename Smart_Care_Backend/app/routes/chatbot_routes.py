import json
import re
import os
import tempfile

from app.routes.notifications import add_notification
from app.routes.prescription_routes import reader
from app.services.prescription_structurer import structure_prescription_text
from app.services.symptom_classifier import predict_disease
from datetime import datetime
from functools import lru_cache

from flask import Blueprint, request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity
from app.services.emergency_detector import is_emergency
from app.extensions import db
from app.models import ChatSession, Prescription, UserProfile
from app.services.chatbot_classifier import get_reply
from app.services.translator import translate_text, SUPPORTED

chatbot_bp = Blueprint("chatbot", __name__)


@lru_cache(maxsize=200)
def _local_name(name, language):
    # Translate a medicine name once, then reuse it (saves free API calls)
    return translate_text(name, target=language)


def translate_reply(reply, language, medicines):
    """Translate the reply, showing each medicine as: local word (english name)."""
    if language == "en":
        return reply

    text = reply
    tokens = {}
    for i, name in enumerate(medicines):
        token = "MED" + chr(65 + i)  # MEDA, MEDB, MEDC
        text, count = re.subn(re.escape(name), token, text, flags=re.IGNORECASE)
        if count:
            tokens[token] = name

    translated = translate_text(text, target=language)

    for token, name in tokens.items():
        local = _local_name(name, language)
        if local.strip().lower() == name.lower():
            label = name
        else:
            label = f"{local} ({name})"
        translated = re.sub(token, lambda m: label, translated, flags=re.IGNORECASE)

    return translated


@chatbot_bp.route("/api/chatbot/message", methods=["POST"])
@jwt_required()
def chatbot_message():
    user_id = get_jwt_identity()
    data = request.get_json(silent=True) or {}
    message = data.get("message")
    language = data.get("language", "en")

    if not message:
        return jsonify({"status": "error", "message": "message is required"}), 400

    if language not in SUPPORTED:
        language = "en"

    # Translate the user's message to English before the chatbot reads it
    english_message = message
    if language != "en":
        english_message = translate_text(message, target="en")
        print("[chatbot] english:", english_message)

    try:
        profile = UserProfile.query.get(int(user_id))
    except Exception:
        profile = None

    result = get_reply(user_id, english_message, profile, language, message)

    if result.get("translated"):
        # Gemini already answered in the user's language
        reply = result["reply"]
    else:
        # Translate the reply back, keeping medicine names in English brackets
        medicines = (result.get("entities") or {}).get("medicines", [])
        reply = translate_reply(result["reply"], language, medicines)

    return jsonify({
        "status": "success",
        "intent": result["intent"],
        "reply": reply,
        "emergency": is_emergency(english_message),
    }), 200


# ---------- saved chats (the 10 most recent are kept) ----------

MAX_SESSIONS = 10
MAX_STORED_MESSAGES = 200


def _clean_messages(raw):
    """Keeps only text, is_user and time from what the app sends. None if invalid."""
    if not isinstance(raw, list):
        return None
    cleaned = []
    for m in raw[-MAX_STORED_MESSAGES:]:
        if not isinstance(m, dict):
            continue
        text = str(m.get("text") or "")[:4000]
        if not text:
            continue
        cleaned.append({
            "text": text,
            "is_user": bool(m.get("is_user")),
            "time": str(m.get("time") or "")[:40],
        })
    return cleaned


def _own_session(session_id, user_id):
    return ChatSession.query.filter_by(id=session_id, user_id=user_id).first()


@chatbot_bp.route("/api/chatbot/sessions", methods=["GET"])
@jwt_required()
def list_sessions():
    user_id = int(get_jwt_identity())
    sessions = (
        ChatSession.query.filter_by(user_id=user_id)
        .order_by(ChatSession.updated_at.desc())
        .limit(MAX_SESSIONS)
        .all()
    )
    return jsonify({
        "status": "success",
        "sessions": [s.to_summary() for s in sessions],
    }), 200


@chatbot_bp.route("/api/chatbot/sessions", methods=["POST"])
@jwt_required()
def create_session():
    user_id = int(get_jwt_identity())
    data = request.get_json(silent=True) or {}
    messages = _clean_messages(data.get("messages"))
    if not messages or not any(m["is_user"] for m in messages):
        return jsonify({"status": "error", "message": "messages are required"}), 400

    title = next(m["text"] for m in messages if m["is_user"])[:40]
    now = datetime.utcnow()
    session = ChatSession(
        user_id=user_id,
        title=title,
        messages_json=json.dumps(messages),
        created_at=now,
        updated_at=now,
    )
    db.session.add(session)
    db.session.commit()

    # keep only the 10 most recent chats
    keep = [
        s.id
        for s in ChatSession.query.filter_by(user_id=user_id)
        .order_by(ChatSession.updated_at.desc(), ChatSession.id.desc())
        .limit(MAX_SESSIONS)
        .all()
    ]
    ChatSession.query.filter(
        ChatSession.user_id == user_id, ~ChatSession.id.in_(keep)
    ).delete(synchronize_session=False)
    db.session.commit()

    return jsonify({"status": "success", "session": session.to_summary()}), 201


@chatbot_bp.route("/api/chatbot/sessions/<int:session_id>", methods=["GET"])
@jwt_required()
def get_session(session_id):
    user_id = int(get_jwt_identity())
    session = _own_session(session_id, user_id)
    if not session:
        return jsonify({"status": "error", "message": "Chat not found"}), 404
    return jsonify({"status": "success", "session": session.to_dict()}), 200


@chatbot_bp.route("/api/chatbot/sessions/<int:session_id>", methods=["PUT"])
@jwt_required()
def update_session(session_id):
    user_id = int(get_jwt_identity())
    session = _own_session(session_id, user_id)
    if not session:
        return jsonify({"status": "error", "message": "Chat not found"}), 404

    data = request.get_json(silent=True) or {}
    messages = _clean_messages(data.get("messages"))
    if not messages:
        return jsonify({"status": "error", "message": "messages are required"}), 400

    session.messages_json = json.dumps(messages)
    session.updated_at = datetime.utcnow()
    db.session.commit()
    return jsonify({"status": "success", "session": session.to_summary()}), 200
# ===== PASTE THIS AT THE VERY END of backend/app/routes/chatbot_routes.py =====
# It needs the imports listed in the instructions at the top of that file.

# ---------- File upload in the chat: image, PDF or Word (.docx) ----------
MAX_UPLOAD_MB = 10
IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def _ocr_lines(image_path):
    results = reader.readtext(image_path, detail=1)
    lines = [text for (_, text, _) in results]
    conf = {text: round(c * 100, 1) for (_, text, c) in results}
    return lines, conf


def _read_upload(path, ext):
    """Return (lines, confidence_map) for an image, a PDF or a .docx file."""
    if ext in IMAGE_EXT:
        return _ocr_lines(path)

    if ext == ".pdf":
        try:
            import pymupdf as fitz  # PyMuPDF
        except ImportError:
            import fitz  # older PyMuPDF versions

        lines, conf = [], {}
        with fitz.open(path) as doc:
            for page in list(doc)[:3]:  # first 3 pages only
                text = page.get_text().strip()
                if text:
                    lines += [l.strip() for l in text.splitlines() if l.strip()]
                else:
                    # scanned page with no text: read it like a photo
                    png = f"{path}.p{page.number}.png"
                    page.get_pixmap(dpi=150).save(png)
                    try:
                        page_lines, page_conf = _ocr_lines(png)
                    finally:
                        os.remove(png)
                    lines += page_lines
                    conf.update(page_conf)
        return lines, conf

    if ext == ".docx":
        from docx import Document

        document = Document(path)
        lines = [p.text.strip() for p in document.paragraphs if p.text.strip()]
        for table in document.tables:
            for row in table.rows:
                cells = [cell.text.strip() for cell in row.cells if cell.text.strip()]
                if cells:
                    lines.append(" ".join(cells))
        return lines, {}

    raise ValueError("unsupported file type")


def _prescription_reply(entries):
    rows = []
    for e in entries[:6]:
        d = e.get("dosage") or {}
        m, a, n = (d.get(k) or 0 for k in ("morning", "afternoon", "night"))
        dose = f"{m}-{a}-{n}" if (m or a or n) else "dose not clear"
        timing = e.get("timing")
        rows.append(f"- {e['medicine_name']} ({dose}{', ' + timing if timing else ''})")
    more = len(entries) - 6
    extra = f"\nand {more} more." if more > 0 else ""
    return (
        f"I found {len(entries)} medicine(s) in your file and saved them to your prescriptions:\n"
        + "\n".join(rows)
        + extra
        + "\nDoses are read automatically and may be wrong, so please check them. "
        "To check a medicine's safety, type its name here."
    )


@chatbot_bp.route("/api/chatbot/upload", methods=["POST"])
@jwt_required()
def chatbot_upload():
    user_id = get_jwt_identity()
    language = request.form.get("language", "en")
    if language not in SUPPORTED:
        language = "en"

    f = request.files.get("file")
    if not f or not f.filename:
        return jsonify({"status": "error", "message": "No file uploaded"}), 400

    ext = os.path.splitext(f.filename)[1].lower()
    if ext not in IMAGE_EXT | {".pdf", ".docx"}:
        return jsonify({
            "status": "error",
            "message": "Please upload an image, a PDF or a .docx Word file.",
        }), 400

    fd, path = tempfile.mkstemp(suffix=ext)
    os.close(fd)
    try:
        f.save(path)
        if os.path.getsize(path) > MAX_UPLOAD_MB * 1024 * 1024:
            return jsonify({
                "status": "error",
                "message": "That file is too large. The limit is 10 MB.",
            }), 400
        lines, conf = _read_upload(path, ext)
    except Exception as e:
        print("[chatbot upload] failed:", e)
        return jsonify({
            "status": "error",
            "message": "I couldn't read that file. Please try another one.",
        }), 400
    finally:
        if os.path.exists(path):
            os.remove(path)

    # Text taken straight from a PDF or Word file is exact
    for line in lines:
        conf.setdefault(line, 100.0)

    medicines = []
    intent = "file_upload"

    if not lines:
        reply = "I couldn't read any text in that file. Please try a clearer photo or a different file."
    else:
        entries = structure_prescription_text(lines, conf)

        if entries:
            # Looks like a prescription: same pipeline as the prescription scanner
            for entry in entries:
                dosage = entry.get("dosage") or {}
                db.session.add(Prescription(
                    user_id=user_id,
                    medicine_name=entry["medicine_name"],
                    raw_line=entry["raw_line"],
                    morning=dosage.get("morning", 0),
                    afternoon=dosage.get("afternoon", 0),
                    night=dosage.get("night", 0),
                    timing=entry["timing"],
                    confidence=entry.get("confidence"),
                ))
            names = ", ".join(e["medicine_name"] for e in entries[:5])
            count = len(entries)
            add_notification(
                user_id, "medication", "Prescription scanned",
                f"{count} medicine{'s' if count != 1 else ''} detected: {names}.",
            )
            db.session.commit()
            medicines = [e["medicine_name"] for e in entries[:5]]
            reply = _prescription_reply(entries)
            intent = "prescription_scan"

        elif ext in IMAGE_EXT:
            reply = "I couldn't find any medicines in that photo. Please try a clearer, well-lit photo of the prescription."

        else:
            # A document with no medicines: use it as a symptom description
            text = " ".join(lines)[:1500]
            disease = predict_disease(text)
            reply = (
                "This file doesn't look like a prescription. Based on the symptoms it describes, "
                f"this could be related to: {disease}. This is an educational estimate, not a diagnosis, "
                "so please see a doctor. If the file is not about symptoms, please ignore this."
            )
            intent = "symptom_check"

    reply = translate_reply(reply, language, medicines)
    return jsonify({"status": "success", "intent": intent, "reply": reply}), 200