import json
from datetime import datetime, date

from app.extensions import db


class UserProfile(db.Model):
    __tablename__ = "user_profiles"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(100), nullable=False)
    email = db.Column(db.String(120), unique=True, nullable=False)
    password_hash = db.Column(db.String(200), nullable=False)
    age = db.Column(db.Integer, nullable=False)
    height = db.Column(db.Float, nullable=True)
    weight = db.Column(db.Float, nullable=True)
    allergies = db.Column(db.Text, nullable=True)
    existing_conditions = db.Column(db.Text, nullable=True)
    current_medications = db.Column(db.Text, nullable=True)

    def to_dict(self):
        return {
            "id": self.id, "name": self.name, "email": self.email,
            "age": self.age, "height": self.height, "weight": self.weight,
            "allergies": self.allergies,
            "existing_conditions": self.existing_conditions,
            "current_medications": self.current_medications,
        }


class VitalsLog(db.Model):
    __tablename__ = "vitals_logs"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    heart_rate = db.Column(db.Integer, nullable=True)
    spo2 = db.Column(db.Integer, nullable=True)
    blood_sugar = db.Column(db.Integer, nullable=True)
    source = db.Column(db.String(50), default="manual")
    recorded_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            "id": self.id, "heart_rate": self.heart_rate, "spo2": self.spo2,
            "blood_sugar": self.blood_sugar, "source": self.source,
            "recorded_at": self.recorded_at.isoformat(),
        }


class Reminder(db.Model):
    __tablename__ = "reminders"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    medicine_name = db.Column(db.String(120), nullable=False)
    dose_time = db.Column(db.String(50), nullable=True)  # "HH:mm"
    kind = db.Column(db.String(20), default="tablet")  # tablet, refill, appointment, other
    dose_date = db.Column(db.String(10), nullable=True)  # "YYYY-MM-DD", empty means every day
    note = db.Column(db.Text, nullable=True)
    slot = db.Column(db.String(10), nullable=True)  # morning, afternoon, night (tablets)
    taken = db.Column(db.Boolean, default=False)
    taken_at = db.Column(db.DateTime, nullable=True)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            "id": self.id, "medicine_name": self.medicine_name,
            "dose_time": self.dose_time, "taken": self.taken,
            "kind": self.kind or "tablet", "dose_date": self.dose_date,
            "note": self.note, "slot": self.slot,
            "taken_at": self.taken_at.isoformat() if self.taken_at else None,
        }


class HydrationLog(db.Model):
    __tablename__ = "hydration_logs"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    log_date = db.Column(db.Date, default=date.today)
    liters = db.Column(db.Float, default=0.0)
    goal_liters = db.Column(db.Float, default=2.5)
    star_points = db.Column(db.Integer, default=0)

    def to_dict(self):
        return {
            "id": self.id, "log_date": self.log_date.isoformat(),
            "liters": self.liters, "goal_liters": self.goal_liters,
            "star_points": self.star_points,
            "percent": round((self.liters / self.goal_liters) * 100) if self.goal_liters else 0,
        }


class MedicalRecord(db.Model):
    __tablename__ = "medical_records"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    title = db.Column(db.String(150), nullable=False)
    record_type = db.Column(db.String(50), default="report")
    filename = db.Column(db.String(200), nullable=True)  # original file name, shown to the user
    share_token = db.Column(db.String(64), nullable=True)
    uploaded_at = db.Column(db.DateTime, default=datetime.utcnow)
    stored_name = db.Column(db.String(100), nullable=True)  # name of the file on the server disk
    mime_type = db.Column(db.String(100), nullable=True)
    file_size = db.Column(db.Integer, nullable=True)  # bytes
    is_favorite = db.Column(db.Boolean, default=False)
    is_highlighted = db.Column(db.Boolean, default=False)
    view_count = db.Column(db.Integer, default=0)
    last_viewed_at = db.Column(db.DateTime, nullable=True)

    def to_dict(self):
        return {
            "id": self.id, "title": self.title, "record_type": self.record_type,
            "filename": self.filename, "share_token": self.share_token,
            "uploaded_at": self.uploaded_at.isoformat(),
            "has_file": bool(self.stored_name),
            "mime_type": self.mime_type, "file_size": self.file_size,
            "is_favorite": bool(self.is_favorite),
            "is_highlighted": bool(self.is_highlighted),
            "view_count": self.view_count or 0,
            "last_viewed_at": self.last_viewed_at.isoformat() if self.last_viewed_at else None,
        }


class Prescription(db.Model):
    __tablename__ = "prescriptions"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    medicine_name = db.Column(db.String(120), nullable=False)
    raw_line = db.Column(db.Text, nullable=True)
    morning = db.Column(db.Integer, default=0)
    afternoon = db.Column(db.Integer, default=0)
    night = db.Column(db.Integer, default=0)
    timing = db.Column(db.String(50), nullable=True)
    confidence = db.Column(db.Float, nullable=True)
    scanned_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            "id": self.id, "medicine_name": self.medicine_name,
            "raw_line": self.raw_line,
            "morning": self.morning, "afternoon": self.afternoon, "night": self.night,
            "timing": self.timing,
            "confidence": self.confidence,
            "scanned_at": self.scanned_at.isoformat(),
        }


class Notification(db.Model):
    __tablename__ = "notifications"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    category = db.Column(db.String(20), default="system")  # medication, clinical, system
    level = db.Column(db.String(20), default="info")  # info, warning, urgent
    title = db.Column(db.String(150), nullable=False)
    message = db.Column(db.Text, nullable=False)
    is_read = db.Column(db.Boolean, default=False)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            "id": self.id, "category": self.category, "level": self.level,
            "title": self.title, "message": self.message,
            "is_read": self.is_read,
            "created_at": self.created_at.isoformat(),
        }


class Doctor(db.Model):
    __tablename__ = "doctors"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(120), nullable=False)
    specialty = db.Column(db.String(80), nullable=False)
    hospital = db.Column(db.String(150), nullable=True)
    city = db.Column(db.String(80), nullable=True)
    phone = db.Column(db.String(20), nullable=True)
    experience_years = db.Column(db.Integer, nullable=True)
    languages = db.Column(db.String(120), nullable=True)  # "English, Tamil"
    fee = db.Column(db.Integer, nullable=True)
    slot_times = db.Column(db.String(200), default="10:00,11:00,14:00,16:00")

    def to_dict(self):
        return {
            "id": self.id, "name": self.name, "specialty": self.specialty,
            "hospital": self.hospital, "city": self.city, "phone": self.phone,
            "experience_years": self.experience_years,
            "languages": self.languages, "fee": self.fee,
            "slot_times": (self.slot_times or "").split(","),
        }


class Appointment(db.Model):
    __tablename__ = "appointments"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    doctor_id = db.Column(db.Integer, db.ForeignKey("doctors.id"), nullable=False)
    appointment_date = db.Column(db.String(10), nullable=False)  # "YYYY-MM-DD"
    slot_time = db.Column(db.String(5), nullable=False)  # "HH:mm"
    reason = db.Column(db.Text, nullable=True)
    status = db.Column(db.String(20), default="booked")  # booked, cancelled
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    doctor = db.relationship("Doctor")

    def to_dict(self):
        return {
            "id": self.id, "appointment_date": self.appointment_date,
            "slot_time": self.slot_time, "reason": self.reason,
            "status": self.status,
            "doctor": self.doctor.to_dict() if self.doctor else None,
            "created_at": self.created_at.isoformat(),
        }


class EmergencyContact(db.Model):
    __tablename__ = "emergency_contacts"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    name = db.Column(db.String(100), nullable=False)
    relationship = db.Column(db.String(50), nullable=True)
    phone = db.Column(db.String(20), nullable=False)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)

    def to_dict(self):
        return {
            "id": self.id, "name": self.name,
            "relationship": self.relationship, "phone": self.phone,
        }


class ChatSession(db.Model):
    __tablename__ = "chat_sessions"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    title = db.Column(db.String(80), nullable=False, default="New chat")
    messages_json = db.Column(db.Text, nullable=False, default="[]")
    created_at = db.Column(db.DateTime, default=datetime.utcnow)
    updated_at = db.Column(db.DateTime, default=datetime.utcnow)

    def messages(self):
        try:
            return json.loads(self.messages_json or "[]")
        except ValueError:
            return []

    def to_summary(self):
        return {
            "id": self.id, "title": self.title,
            "updated_at": self.updated_at.isoformat(),
            "message_count": len(self.messages()),
        }

    def to_dict(self):
        data = self.to_summary()
        data["messages"] = self.messages()
        return data


from app.models.settings import UserSettings  # noqa: E402,F401



class PasswordResetCode(db.Model):
    __tablename__ = "password_reset_codes"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(db.Integer, db.ForeignKey("user_profiles.id"), nullable=False)
    # Only a hash of the 6-digit code is stored, never the code itself.
    code_hash = db.Column(db.String(200), nullable=False)
    expires_at = db.Column(db.DateTime, nullable=False)
    attempts = db.Column(db.Integer, default=0)
    used = db.Column(db.Boolean, default=False)
    created_at = db.Column(db.DateTime, default=datetime.utcnow)