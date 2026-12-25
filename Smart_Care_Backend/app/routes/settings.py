import io
import json
import uuid
import re

from datetime import date, datetime, timezone
from flask import Blueprint, jsonify, request, send_file
from flask_jwt_extended import get_jwt_identity, jwt_required

try:
    import pyzipper  # pip install pyzipper (AES-256 encrypted zip files)
except ImportError:
    pyzipper = None

from app.extensions import db
from app.models import UserProfile
from app.models.settings import UserSettings

settings_bp = Blueprint("settings", __name__)

# Default value of every setting. To add a section later, add it here and in RULES.
DEFAULTS = {
    "accessibility": {
        "text_scale": 1.0,            # slider 1.0 to 2.0 (100% to 200%)
        "high_contrast": False,
        "voice_guidance": False,
        "audio_readout": False,
        "tts_speed": 1.0,             # 0.5, 1.0, 1.5 or 2.0
        "screen_flash_alerts": False,
        "haptic_intensity": "medium", # low, medium, strong, continuous
    },
    "notifications": {
        "high_priority_alerts": True,
        "heart_rate_max": 120,        # alert above this many bpm (100 to 180)
        "critical_alarms": True,
        "pill_reminders": True,
        "reminder_interval": 10,      # 5, 10, 15 minutes or "custom"
        "custom_interval_min": 30,    # used when reminder_interval is "custom"
        "refill_reminder": True,
        "refill_days_left": 3,        # 3, 5 or 7 days
        "appointment_reminders": ["1h"],  # any of "24h", "1h", "15m"
        "caregiver_alerts": False,
        "alarm_tone": "gentle_chime",
        "vibration_pattern": "standard",
    },
    "privacy": {
        "app_lock_timer": "never",    # immediate, 1min, 5min or never
        "doctor_access": False,       # True = granted, False = revoked
        "emergency_sharing": False,   # send heart rate and SpO2 to responders on SOS
        "caregiver_access": False,    # True = the family contacts below are switched on
        "caregivers": [],             # family contacts: {"name": ..., "phone": ...}
        "research_sharing": False,    # anonymized data for improving the diagnostic AI
    },
    "sensors": {
        "sync_heart_rate": True,      # smartwatch streaming metrics
        "sync_spo2": True,
        "sync_sleep": True,
        "auto_sync": True,            # background Bluetooth Low Energy polling
        "low_battery_warning": True,  # notify when a sensor battery drops below 15%
    },
    "language": {
        "interface_language": "en",   # en, kn (Kannada), hi (Hindi), ta (Tamil), te (Telugu)
        "clinical_terms": "standard", # standard (ER, pharmacy) or local (casualty, chemist)
        "translation_assist": False,  # translate doctor notes, prescriptions, discharge slips
        "voice_translation": "off",   # off, or to_english for voice triage input
    },
    "storage": {
        "offline_sync": True,         # keep records and recent readings on the phone
        "offline_last_updated": None, # set by the offline sync code, shown in the app
        "retention_days": 30,         # how long raw telemetry stays on the phone
    },
}

# How each setting is checked before saving.
RULES = {
    "accessibility": {
        "text_scale": ("range", 1.0, 2.0),
        "high_contrast": ("bool",),
        "voice_guidance": ("bool",),
        "audio_readout": ("bool",),
        "tts_speed": ("choice", [0.5, 1.0, 1.5, 2.0]),
        "screen_flash_alerts": ("bool",),
        "haptic_intensity": ("choice", ["low", "medium", "strong", "continuous"]),
    },
    "notifications": {
        "high_priority_alerts": ("bool",),
        "heart_rate_max": ("int_range", 100, 180),
        "critical_alarms": ("bool",),
        "pill_reminders": ("bool",),
        "reminder_interval": ("choice", [5, 10, 15, "custom"]),
        "custom_interval_min": ("int_range", 1, 120),
        "refill_reminder": ("bool",),
        "refill_days_left": ("choice", [3, 5, 7]),
        "appointment_reminders": ("multichoice", ["24h", "1h", "15m"]),
        "caregiver_alerts": ("bool",),
        "alarm_tone": (
            "choice",
            ["gentle_chime", "urgent_beep", "clinical_siren", "voice_announcement"],
        ),
        "vibration_pattern": ("choice", ["standard", "heartbeat", "continuous_pulse"]),
    },
    "privacy": {
        "app_lock_timer": ("choice", ["immediate", "1min", "5min", "never"]),
        "doctor_access": ("bool",),
        "emergency_sharing": ("bool",),
        "caregiver_access": ("bool",),
        "caregivers": ("contactlist", 10, 60),   # up to 10 contacts, name up to 60 charactersh
        "research_sharing": ("bool",),
    },
    "sensors": {
        "sync_heart_rate": ("bool",),
        "sync_spo2": ("bool",),
        "sync_sleep": ("bool",),
        "auto_sync": ("bool",),
        "low_battery_warning": ("bool",),
    },
    "language": {
        "interface_language": ("choice", ["en", "kn", "hi", "ta", "te"]),
        "clinical_terms": ("choice", ["standard", "local"]),
        "translation_assist": ("bool",),
        "voice_translation": ("choice", ["off", "to_english"]),
    },
    "storage": {
        "offline_sync": ("bool",),
        "offline_last_updated": ("datetime_or_null",),
        "retention_days": ("choice", [7, 14, 30, 90]),
    },
}


def _check(section, key, value):
    """Returns an error message, or None if the value is valid."""
    rule = RULES[section][key]
    kind = rule[0]
    if kind == "bool":
        return None if isinstance(value, bool) else f"{key} must be true or false"
    if kind == "range":
        ok = isinstance(value, (int, float)) and not isinstance(value, bool)
        if ok and rule[1] <= value <= rule[2]:
            return None
        return f"{key} must be a number from {rule[1]} to {rule[2]}"
    if kind == "int_range":
        ok = isinstance(value, int) and not isinstance(value, bool)
        if ok and rule[1] <= value <= rule[2]:
            return None
        return f"{key} must be a whole number from {rule[1]} to {rule[2]}"
    if kind == "choice":
        if isinstance(value, bool) or value not in rule[1]:
            return f"{key} must be one of {rule[1]}"
        return None
    if kind == "multichoice":
        ok = isinstance(value, list) and all(
            isinstance(v, str) and v in rule[1] for v in value
        )
        if ok and len(set(value)) == len(value):
            return None
        return f"{key} must be a list with any of {rule[1]}, no repeats"
    if kind == "datetime_or_null":
        if value is None:
            return None
        try:
            datetime.fromisoformat(value)
            return None
        except (TypeError, ValueError):
            return f"{key} must be null or a date and time like 2026-10-25T10:15:00+00:00"
    if kind == "contactlist":
        def _contact_ok(item):
            return (
                isinstance(item, dict)
                and set(item) == {"name", "phone"}
                and isinstance(item["name"], str)
                and 0 < len(item["name"].strip()) <= rule[2]
                and isinstance(item["phone"], str)
                and re.fullmatch(r"\+?\d{7,15}", item["phone"].strip()) is not None
            )

        ok = (
            isinstance(value, list)
            and len(value) <= rule[1]
            and all(_contact_ok(v) for v in value)
        )
        if ok and len({v["name"].strip().lower() for v in value}) == len(value):
            return None
        return (
            f"{key} must be a list of up to {rule[1]} different contacts, each with "
            f"a name (1 to {rule[2]} characters) and a phone number of 7 to 15 digits"
        )
    if kind == "textlist":
        ok = (
            isinstance(value, list)
            and len(value) <= rule[1]
            and all(isinstance(v, str) and 0 < len(v.strip()) <= rule[2] for v in value)
        )
        if ok and len({v.strip().lower() for v in value}) == len(value):
            return None
        return (
            f"{key} must be a list of up to {rule[1]} different names, "
            f"each 1 to {rule[2]} characters"
        )

def _user_or_404(user_id):
    return db.session.get(UserProfile, user_id)


@settings_bp.route("/api/settings/<section>", methods=["GET"])
@jwt_required()
def get_settings(section):
    user_id = int(get_jwt_identity())  # the logged in user, taken from the token
    if section not in DEFAULTS:
        return jsonify({"error": f"Unknown section: {section}"}), 404
    if not _user_or_404(user_id):
        return jsonify({"error": "User not found"}), 404

    row = UserSettings.query.filter_by(user_id=user_id).first()
    saved = row.get_section(section) if row else {}
    return jsonify({"settings": {**DEFAULTS[section], **saved}}), 200


@settings_bp.route("/api/settings/<section>", methods=["PUT"])
@jwt_required()
def update_settings(section):
    user_id = int(get_jwt_identity())
    if section not in DEFAULTS:
        return jsonify({"error": f"Unknown section: {section}"}), 404
    if not _user_or_404(user_id):
        return jsonify({"error": "User not found"}), 404

    payload = request.get_json(silent=True)
    if not isinstance(payload, dict) or not payload:
        return jsonify({"error": "Send a JSON object with the settings to change"}), 400

    for key, value in payload.items():
        if key not in DEFAULTS[section]:
            return jsonify({"error": f"Unknown setting: {key}"}), 400
        error = _check(section, key, value)
        if error:
            return jsonify({"error": error}), 400

    row = UserSettings.query.filter_by(user_id=user_id).first()
    if not row:
        row = UserSettings(user_id=user_id, data="{}")
        db.session.add(row)

    merged = {**DEFAULTS[section], **row.get_section(section), **payload}
    row.set_section(section, merged)
    db.session.commit()
    return jsonify({"settings": merged}), 200


# ---------- access audit log (privacy, HIPAA style) ----------
# Only the server writes this. The app can read it but never change it,
# because "audit_log" is not a settings section.
AUDIT_LIMIT = 200


def record_access(user_id, actor, action, item):
    """Call this whenever a clinic or doctor views or downloads a record, e.g.
    record_access(user.id, "Dr. Smith", "viewed", "ECG PDF")."""
    row = UserSettings.query.filter_by(user_id=user_id).first()
    if not row:
        row = UserSettings(user_id=user_id, data="{}")
        db.session.add(row)
    entries = row.get_section("audit_log") or []
    entries.append(
        {
            "actor": actor,
            "action": action,
            "item": item,
            "at": datetime.now(timezone.utc).isoformat(),
        }
    )
    row.set_section("audit_log", entries[-AUDIT_LIMIT:])
    db.session.commit()


@settings_bp.route("/api/audit-log", methods=["GET"])
@jwt_required()
def get_audit_log():
    user_id = int(get_jwt_identity())
    row = UserSettings.query.filter_by(user_id=user_id).first()
    entries = (row.get_section("audit_log") or []) if row else []
    return jsonify({"entries": list(reversed(entries))[:100]}), 200


# ---------- connected devices (smartwatch, CGM, BP monitor) ----------
# Devices are written only through the routes below, never through
# /api/settings, so every device record always has the same shape.
# Fields such as battery, signal and reading start empty. The phone's
# Bluetooth code (or Postman while testing) fills them with PUT /api/devices/<id>.
DEVICE_TYPES = ["watch", "cgm", "bp"]
MAX_DEVICES = 10


def _is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _devices_row(user_id, create=False):
    row = UserSettings.query.filter_by(user_id=user_id).first()
    if not row and create:
        row = UserSettings(user_id=user_id, data="{}")
        db.session.add(row)
    return row


def _devices_of(row):
    return (row.get_section("devices") or []) if row else []


def _find_device(devices, device_id):
    return next((d for d in devices if d["id"] == device_id), None)


def _valid_name(name):
    return isinstance(name, str) and 0 < len(name.strip()) <= 40


def _check_device_fields(device, payload):
    """Returns an error message, or None if the new values are valid."""
    for key, value in payload.items():
        if key == "name":
            if not _valid_name(value):
                return "name must be 1 to 40 characters"
        elif key == "status":
            if value not in ("connected", "offline"):
                return "status must be connected or offline"
        elif key == "battery":
            if not (_is_int(value) and 0 <= value <= 100):
                return "battery must be a whole number from 0 to 100"
        elif key == "signal":
            if value not in ("weak", "fair", "good", "strong"):
                return "signal must be weak, fair, good or strong"
        elif key == "expires_at":
            try:
                date.fromisoformat(value)
            except (TypeError, ValueError):
                return "expires_at must be a date like 2026-11-05"
        elif key == "reading":
            if device["type"] == "cgm":
                if not (_is_int(value) and 20 <= value <= 600):
                    return "reading must be a whole number from 20 to 600 mg/dL"
            elif device["type"] == "bp":
                ok = (
                    isinstance(value, dict)
                    and set(value) == {"systolic", "diastolic"}
                    and _is_int(value["systolic"])
                    and _is_int(value["diastolic"])
                    and 60 <= value["systolic"] <= 260
                    and 30 <= value["diastolic"] <= 160
                )
                if not ok:
                    return "reading needs systolic 60 to 260 and diastolic 30 to 160"
            else:
                return "this device type has no reading"
        else:
            return f"Unknown field: {key}"
    return None


@settings_bp.route("/api/devices", methods=["GET"])
@jwt_required()
def list_devices():
    row = _devices_row(int(get_jwt_identity()))
    return jsonify({"devices": _devices_of(row)}), 200


@settings_bp.route("/api/devices", methods=["POST"])
@jwt_required()
def pair_device():
    user_id = int(get_jwt_identity())
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        payload = {}
    device_type, name = payload.get("type"), payload.get("name")
    if device_type not in DEVICE_TYPES:
        return jsonify({"error": f"type must be one of {DEVICE_TYPES}"}), 400
    if not _valid_name(name):
        return jsonify({"error": "name must be 1 to 40 characters"}), 400

    row = _devices_row(user_id, create=True)
    devices = _devices_of(row)
    if len(devices) >= MAX_DEVICES:
        return jsonify({"error": f"You can pair up to {MAX_DEVICES} devices"}), 400

    device = {
        "id": uuid.uuid4().hex[:8],
        "type": device_type,
        "name": name.strip(),
        "status": "offline",
        "battery": None,
        "signal": None,
        "expires_at": None,
        "reading": None,
        "last_sync": None,
        "last_calibration": None,
    }
    devices.append(device)
    row.set_section("devices", devices)
    db.session.commit()
    return jsonify({"device": device}), 201


@settings_bp.route("/api/devices/<device_id>", methods=["PUT"])
@jwt_required()
def update_device(device_id):
    row = _devices_row(int(get_jwt_identity()))
    devices = _devices_of(row)
    device = _find_device(devices, device_id)
    if not device:
        return jsonify({"error": "Device not found"}), 404

    payload = request.get_json(silent=True)
    if not isinstance(payload, dict) or not payload:
        return jsonify({"error": "Send a JSON object with the fields to change"}), 400
    error = _check_device_fields(device, payload)
    if error:
        return jsonify({"error": error}), 400

    device.update(payload)
    device["name"] = device["name"].strip()
    if set(payload) - {"name"}:  # anything except a rename counts as a sync
        device["last_sync"] = datetime.now(timezone.utc).isoformat()
    row.set_section("devices", devices)
    db.session.commit()
    return jsonify({"device": device}), 200


@settings_bp.route("/api/devices/<device_id>", methods=["DELETE"])
@jwt_required()
def remove_device(device_id):
    row = _devices_row(int(get_jwt_identity()))
    devices = _devices_of(row)
    if not _find_device(devices, device_id):
        return jsonify({"error": "Device not found"}), 404
    row.set_section("devices", [d for d in devices if d["id"] != device_id])
    db.session.commit()
    return jsonify({"removed": device_id}), 200


@settings_bp.route("/api/devices/<device_id>/calibrate", methods=["POST"])
@jwt_required()
def calibrate_device(device_id):
    row = _devices_row(int(get_jwt_identity()))
    devices = _devices_of(row)
    device = _find_device(devices, device_id)
    if not device:
        return jsonify({"error": "Device not found"}), 404
    if device["type"] != "cgm":
        return jsonify({"error": "Only a CGM can be calibrated"}), 400

    payload = request.get_json(silent=True)
    value = payload.get("glucose_mg_dl") if isinstance(payload, dict) else None
    if not (_is_int(value) and 40 <= value <= 400):
        return jsonify(
            {"error": "glucose_mg_dl must be a whole number from 40 to 400"}
        ), 400

    device["last_calibration"] = {
        "glucose_mg_dl": value,
        "at": datetime.now(timezone.utc).isoformat(),
    }
    row.set_section("devices", devices)
    db.session.commit()
    return jsonify({"device": device}), 200


# ---------- export an encrypted records bundle ----------
@settings_bp.route("/api/export-bundle", methods=["POST"])
@jwt_required()
def export_bundle():
    """Returns an AES-256 encrypted zip with the user's data as one JSON file.
    Today it holds the profile, settings, paired devices and access log.
    Add prescriptions, vitals, reminders and records to `bundle` below."""
    if pyzipper is None:
        return jsonify({"error": "The server needs: pip install pyzipper"}), 500

    user_id = int(get_jwt_identity())
    payload = request.get_json(silent=True)
    password = payload.get("password") if isinstance(payload, dict) else None
    if not (isinstance(password, str) and 8 <= len(password) <= 64):
        return jsonify({"error": "password must be 8 to 64 characters"}), 400

    user = db.session.get(UserProfile, user_id)
    if not user:
        return jsonify({"error": "User not found"}), 404

    if hasattr(user, "to_dict"):
        profile = user.to_dict()
    else:
        profile = {"id": user.id, "name": getattr(user, "name", None),
                   "email": getattr(user, "email", None)}
    profile = {k: v for k, v in profile.items() if "password" not in k.lower()}

    row = UserSettings.query.filter_by(user_id=user_id).first()
    data = json.loads(row.data) if row and row.data else {}
    bundle = {
        "exported_at": datetime.now(timezone.utc).isoformat(),
        "profile": profile,
        "settings": {s: {**DEFAULTS[s], **data.get(s, {})} for s in DEFAULTS},
        "devices": data.get("devices", []),
        "access_log": data.get("audit_log", []),
    }

    buffer = io.BytesIO()
    with pyzipper.AESZipFile(
        buffer, "w", compression=pyzipper.ZIP_DEFLATED, encryption=pyzipper.WZ_AES
    ) as zf:
        zf.setpassword(password.encode("utf-8"))
        zf.setencryption(pyzipper.WZ_AES, nbits=256)
        zf.writestr("smart_care_export.json", json.dumps(bundle, indent=2, default=str))
    buffer.seek(0)
    return send_file(
        buffer,
        mimetype="application/zip",
        as_attachment=True,
        download_name="smart_care_records.zip",
    )