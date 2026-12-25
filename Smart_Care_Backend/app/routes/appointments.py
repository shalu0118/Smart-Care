from datetime import datetime, date

from flask import Blueprint, jsonify, request
from flask_jwt_extended import jwt_required, get_jwt_identity

from app.extensions import db
from app.models import Doctor, Appointment

appointments_bp = Blueprint("appointments", __name__)

# Sample doctors so the screen has data. Replace names, hospitals, city and
# phone numbers with real ones before you show the app.
SAMPLE_DOCTORS = [
    {"name": "Dr. Ananya Rao", "specialty": "General Physician",
     "hospital": "Partner Clinic", "city": "Bengaluru", "phone": None,
     "experience_years": 12, "languages": "English, Kannada, Hindi", "fee": 400},
    {"name": "Dr. Karthik Subramanian", "specialty": "General Physician",
     "hospital": "Partner Clinic", "city": "Bengaluru", "phone": None,
     "experience_years": 8, "languages": "English, Tamil", "fee": 350},
    {"name": "Dr. Meera Nair", "specialty": "Dermatologist",
     "hospital": "Partner Skin Clinic", "city": "Bengaluru", "phone": None,
     "experience_years": 10, "languages": "English, Kannada, Tamil", "fee": 600},
    {"name": "Dr. Rohit Sharma", "specialty": "Pulmonologist",
     "hospital": "Partner Hospital", "city": "Bengaluru", "phone": None,
     "experience_years": 15, "languages": "English, Hindi", "fee": 700},
    {"name": "Dr. Lakshmi Iyer", "specialty": "Gastroenterologist",
     "hospital": "Partner Hospital", "city": "Bengaluru", "phone": None,
     "experience_years": 11, "languages": "English, Tamil, Kannada", "fee": 650},
    {"name": "Dr. Imran Khan", "specialty": "Cardiologist",
     "hospital": "Partner Heart Centre", "city": "Bengaluru", "phone": None,
     "experience_years": 18, "languages": "English, Hindi, Kannada", "fee": 900},
]


def _seed_doctors():
    if Doctor.query.count() == 0:
        for d in SAMPLE_DOCTORS:
            db.session.add(Doctor(**d))
        db.session.commit()


@appointments_bp.route("/api/doctors", methods=["GET"])
@jwt_required()
def list_doctors():
    _seed_doctors()
    query = Doctor.query
    specialty = request.args.get("specialty")
    city = request.args.get("city")
    if specialty:
        query = query.filter(Doctor.specialty.ilike(f"%{specialty}%"))
    if city:
        query = query.filter(Doctor.city.ilike(f"%{city}%"))
    doctors = [d.to_dict() for d in query.order_by(Doctor.name).all()]
    return jsonify({"status": "success", "doctors": doctors}), 200


@appointments_bp.route("/api/doctors/<int:doctor_id>/slots", methods=["GET"])
@jwt_required()
def doctor_slots(doctor_id):
    doctor = Doctor.query.get_or_404(doctor_id)
    day = request.args.get("date", "")
    taken = {
        a.slot_time
        for a in Appointment.query.filter_by(
            doctor_id=doctor_id, appointment_date=day, status="booked"
        )
    }
    slots = [s for s in doctor.to_dict()["slot_times"] if s not in taken]
    return jsonify({"status": "success", "date": day, "slots": slots}), 200


@appointments_bp.route("/api/appointments", methods=["POST"])
@jwt_required()
def book_appointment():
    user_id = int(get_jwt_identity())
    data = request.get_json() or {}
    doctor_id = data.get("doctor_id")
    day = data.get("appointment_date")
    slot = data.get("slot_time")
    reason = data.get("reason")

    if not doctor_id or not day or not slot:
        return jsonify({"status": "error",
                        "message": "doctor_id, appointment_date and slot_time are required"}), 400

    try:
        chosen = datetime.strptime(day, "%Y-%m-%d").date()
    except ValueError:
        return jsonify({"status": "error", "message": "Date must be YYYY-MM-DD"}), 400
    if chosen < date.today():
        return jsonify({"status": "error", "message": "Choose today or a later date"}), 400

    doctor = Doctor.query.get(doctor_id)
    if not doctor:
        return jsonify({"status": "error", "message": "Doctor not found"}), 404
    if slot not in doctor.to_dict()["slot_times"]:
        return jsonify({"status": "error", "message": "Invalid time slot"}), 400

    clash = Appointment.query.filter_by(
        doctor_id=doctor_id, appointment_date=day, slot_time=slot, status="booked"
    ).first()
    if clash:
        return jsonify({"status": "error", "message": "That slot is already booked"}), 409

    appt = Appointment(user_id=user_id, doctor_id=doctor_id,
                       appointment_date=day, slot_time=slot, reason=reason)
    db.session.add(appt)
    db.session.commit()
    return jsonify({"status": "success", "appointment": appt.to_dict()}), 201


@appointments_bp.route("/api/appointments", methods=["GET"])
@jwt_required()
def my_appointments():
    user_id = int(get_jwt_identity())
    appts = (Appointment.query.filter_by(user_id=user_id)
             .order_by(Appointment.appointment_date.desc(),
                       Appointment.slot_time.desc()).all())
    return jsonify({"status": "success",
                    "appointments": [a.to_dict() for a in appts]}), 200


@appointments_bp.route("/api/appointments/<int:appt_id>/cancel", methods=["POST"])
@jwt_required()
def cancel_appointment(appt_id):
    user_id = int(get_jwt_identity())
    appt = Appointment.query.filter_by(id=appt_id, user_id=user_id).first()
    if not appt:
        return jsonify({"status": "error", "message": "Appointment not found"}), 404
    appt.status = "cancelled"
    db.session.commit()
    return jsonify({"status": "success", "appointment": appt.to_dict()}), 200