import os
import requests
from dotenv import load_dotenv

load_dotenv()

API_KEY = os.getenv("GEMINI_API_KEY")
MODEL = os.getenv("GEMINI_MODEL", "gemini-flash-latest")
# If the first model is busy (503) or slow, the next one is tried
MODELS = [MODEL] + [
    m for m in ("gemini-flash-lite-latest", "gemini-2.5-flash") if m != MODEL
]
BASE_URL = "https://generativelanguage.googleapis.com/v1beta/models/{}:generateContent"

LANG_NAMES = {"en": "English", "ta": "Tamil", "kn": "Kannada", "hi": "Hindi", "te": "Telugu"}

# Last few messages per user, so the chat feels like a real conversation
_history = {}
MAX_TURNS = 6

APP_INFO = """
Smart Care is a multilingual health app for patients. Features that work today:
- Profile: the user saves their allergies, existing conditions and current medicines.
- Symptom checker: the user describes symptoms (on the Symptom Checker screen, or here in the chat, where the assistant asks a few follow-up questions) and gets an educational estimate of what condition it may relate to. It is not a diagnosis.
- Prescription scanner: tap the + button in the chat and choose Rx Script, or use the scan screen, then take or pick a photo of a prescription. The app reads the medicines, doses and timings, checks each medicine's safety against the user's profile, and can read the results aloud. Messy handwriting may not be read correctly.
- Medicine safety check: the user types a medicine name in the chat and the assistant checks it against the user's allergies, conditions and current medicines using the FDA drug database.
- Reminders: medicine reminders with morning, afternoon and night doses, refill and doctor visit reminders, and a water reminder, with phone alerts. The user manages them in the Reminders tab.
- Notifications: an inbox for prescription scans, safety warnings and new reminders.
- Health tracking: hydration and vitals, plus a place to keep health records.
- Languages: English, Tamil, Kannada, Hindi and Telugu. The user changes it in Profile & Settings, then App Language.
- Emergency: the phone button at the top of the chat starts a call to 112.
You (the assistant) cannot set reminders, scan images or change settings yourself. Tell the user where to tap instead.
Only describe features listed here. If the user asks about something else (for example uploading PDF or Word files in the chat), say it is not available yet.
"""


def _system_prompt(language):
    lang = LANG_NAMES.get(language, "English")
    prompt = (
        "You are the Smart Care health assistant inside a mobile app. "
        "Give general health information only, in simple everyday words, in 2 to 4 short sentences. "
        "Never diagnose, never give medicine doses, never prescribe. "
        "For symptoms the user has right now, suggest the app's symptom checker and seeing a doctor. "
        "If the user describes an emergency (chest pain, trouble breathing, heavy bleeding, "
        "fainting, stroke signs), tell them to call 112 immediately. "
        + APP_INFO +
        "If the question is not about health or this app, politely say you can only help with health. "
        f"Always reply in {lang}."
    )
    if language != "en":
        prompt += (
            " When you mention a medicine, write the local word followed by the English name "
            "in brackets, for example: local word (paracetamol)."
        )
    return prompt


def ask_gemini(user_id, text, language="en"):
    """Return Gemini's reply, or None if anything goes wrong (caller falls back)."""
    if not API_KEY:
        print("[gemini] no GEMINI_API_KEY found in .env")
        return None

    history = _history.setdefault(user_id, [])
    contents = history + [{"role": "user", "parts": [{"text": text}]}]

    body = {
        "system_instruction": {"parts": [{"text": _system_prompt(language)}]},
        "contents": contents,
        "generationConfig": {"maxOutputTokens": 2000, "temperature": 0.6},
    }

    reply = ""
    for model in MODELS:
        try:
            res = requests.post(
                BASE_URL.format(model),
                json=body,
                headers={"x-goog-api-key": API_KEY},
                timeout=15,
            )
            res.raise_for_status()
            cand = res.json()["candidates"][0]
            parts = cand.get("content", {}).get("parts", [])
            reply = "".join(p.get("text", "") for p in parts if not p.get("thought")).strip()
            if reply:
                break
            print(f"[gemini] {model}: empty reply, finishReason:", cand.get("finishReason"))
        except Exception as e:
            print(f"[gemini] {model} failed:", e)

    if not reply:
        return None

    history.append({"role": "user", "parts": [{"text": text}]})
    history.append({"role": "model", "parts": [{"text": reply}]})
    del history[:-MAX_TURNS * 2]
    return reply