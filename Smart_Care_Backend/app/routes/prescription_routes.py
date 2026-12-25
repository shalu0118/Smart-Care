from flask import Blueprint, request, jsonify
from flask_jwt_extended import jwt_required, get_jwt_identity
import easyocr
import os
import uuid
import pymupdf

from app.extensions import db
from app.models import Prescription
from app.routes.notifications import add_notification
from app.services.prescription_structurer import structure_prescription_text, group_into_rows

prescription_bp = Blueprint("prescription", __name__)
reader = easyocr.Reader(['en'])

MAX_FILE_BYTES = 10 * 1024 * 1024  # same 10 MB limit as Records
MAX_PDF_PAGES = 3  # a scanned page takes several seconds to read, so only the first pages are read
PDF_RENDER_DPI = 200
MIN_TEXT_CHARS = 20  # a PDF page with at least this much text is read as text, not as a picture


class PdfError(Exception):
    """A PDF that cannot be read. The message is safe to show to the user."""


def _text_boxes(words):
    """Turn the words of a PDF page into one box per line of text, like OCR gives."""
    lines = {}
    for w in words:  # (x0, y0, x1, y1, word, block_no, line_no, word_no)
        lines.setdefault((w[5], w[6]), []).append(w)
    boxes = []
    for parts in lines.values():
        parts.sort(key=lambda w: w[0])
        x0, y0 = min(w[0] for w in parts), min(w[1] for w in parts)
        x1, y1 = max(w[2] for w in parts), max(w[3] for w in parts)
        text = " ".join(w[4] for w in parts)
        boxes.append(([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], text, 1.0))
    return boxes


def _read_pdf(data):
    """Read the first pages of a PDF.

    Returns (pages, pages_read, total_pages). pages holds one list per page, in the
    same shape EasyOCR gives: (box, text, confidence). That way PDFs and photos go
    through the same row grouping and the same medicine and dose detection.
    """
    try:
        doc = pymupdf.open(stream=data, filetype="pdf")
    except Exception:
        raise PdfError("Could not read this PDF. Try a photo of the prescription instead.")

    try:
        if doc.needs_pass:
            raise PdfError("This PDF is password protected. Remove the password and try again.")
        total_pages = doc.page_count
        if total_pages == 0:
            raise PdfError("This PDF has no pages.")

        pages_read = min(total_pages, MAX_PDF_PAGES)
        pages = []
        for number in range(pages_read):
            page = doc[number]
            words = page.get_text("words")  # (x0, y0, x1, y1, word, ...)
            if sum(len(w[4]) for w in words) >= MIN_TEXT_CHARS:
                # A PDF made on a computer already holds its text, so no OCR is needed.
                pages.append(_text_boxes(words))
            else:
                # A scanned PDF is only a picture: draw the page and read it like a photo.
                png = page.get_pixmap(dpi=PDF_RENDER_DPI).tobytes("png")
                pages.append(reader.readtext(png, detail=1))
        return pages, pages_read, total_pages
    except PdfError:
        raise
    except Exception:
        raise PdfError("Could not read this PDF. Try a photo of the prescription instead.")
    finally:
        doc.close()


@prescription_bp.route("/api/prescription/scan", methods=["POST"])
@jwt_required()
def scan_prescription():
    if 'image' not in request.files:
        return jsonify({"status": "error", "message": "No image uploaded"}), 400

    user_id = get_jwt_identity()

    data = request.files['image'].read()
    if not data:
        return jsonify({"status": "error", "message": "The file is empty"}), 400
    if len(data) > MAX_FILE_BYTES:
        return jsonify({"status": "error", "message": "The file is too large. The limit is 10 MB."}), 400

    pages_read = 1
    total_pages = 1

    # The app sends every file as "prescription.jpg", so a PDF is recognised by its content.
    if data[:5] == b"%PDF-":
        try:
            pages, pages_read, total_pages = _read_pdf(data)
        except PdfError as e:
            return jsonify({"status": "error", "message": str(e)}), 400
        rows = []
        for page_results in pages:
            rows.extend(group_into_rows(page_results))
    else:
        os.makedirs('temp_uploads', exist_ok=True)
        temp_path = os.path.join('temp_uploads', f"{uuid.uuid4().hex}.jpg")
        with open(temp_path, 'wb') as f:
            f.write(data)
        try:
            raw_results = reader.readtext(temp_path, detail=1)
        finally:
            os.remove(temp_path)
        rows = group_into_rows(raw_results)

    raw_lines = [text for (text, _) in rows]
    confidence_map = {text: conf for (text, conf) in rows}

    structured_data = structure_prescription_text(raw_lines, confidence_map)

    saved_entries = []
    for entry in structured_data:
        dosage = entry.get("dosage") or {}
        record = Prescription(
        user_id=user_id,
        medicine_name=entry["medicine_name"],
        raw_line=entry["raw_line"],
        morning=dosage.get("morning", 0),
        afternoon=dosage.get("afternoon", 0),
        night=dosage.get("night", 0),
        timing=entry["timing"],
        confidence=entry.get("confidence"),
    )
        db.session.add(record)
        saved_entries.append(record)

    if saved_entries:
        names = ", ".join(e.medicine_name for e in saved_entries[:5])
        more = len(saved_entries) - 5
        if more > 0:
            names += f" and {more} more"
        count = len(saved_entries)
        add_notification(
            user_id, "medication", "Prescription scanned",
            f"{count} medicine{'s' if count != 1 else ''} detected: {names}.",
        )

    db.session.commit()

    return jsonify({
        "status": "success",
        "raw_text": raw_lines,
        "pages_read": pages_read,
        "total_pages": total_pages,
        "saved_prescriptions": [r.to_dict() for r in saved_entries]
    }), 200