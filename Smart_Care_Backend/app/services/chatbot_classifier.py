import os
import pickle
import re

from rapidfuzz import process, fuzz

from app.services.drug_safety_checker import check_drug_safety
from app.services.gemini_chat import ask_gemini
from app.services.symptom_classifier import predict_disease

MODEL_PATH = os.path.join(os.path.dirname(__file__), "..", "ml_models", "chatbot_model.pkl")

with open(MODEL_PATH, "rb") as f:
    data = pickle.load(f)
    model = data["model"]
    vectorizer = data["vectorizer"]

# In-memory symptom conversation per user (resets on server restart)
conversation_state = {}

SYMPTOM_QUESTIONS = [
    "Where exactly are you feeling this?",
    "How severe is it — mild, moderate, or severe?",
    "How long have you had this?",
    "Are you experiencing anything else alongside this, like fever, nausea, or fatigue?",
    "Does anything make it better or worse — eating, movement, or rest?",
]

INTENT_REPLIES = {
    "greeting": "Hello! How can I assist your health and symptoms today?",
    "prescription_help": "You can scan your prescription using the camera or gallery — tap the '+' button and choose 'Rx Script'.",
    "drug_safety": "I can check medicine safety against your health profile. Please provide the medicine name and I'll look into it.",
    "reminder": "You can view and manage your medicine reminders from the Reminders tab.",
    "general_query": "I'm SmartCare AI — I can help you check symptoms, scan prescriptions, verify medicine safety, and manage reminders. How can I help?",
}

GREETING_REPLY = "Hello! I'm Smart Care. Tell me your symptoms, a medicine name, or ask a health question."
GREETINGS = {
    "hi", "hello", "hey", "hii", "hiii", "helo", "howdy", "namaste",
    "good morning", "good afternoon", "good evening", "good night",
}

EXIT_WORDS = {"stop", "cancel", "nevermind", "never mind", "exit", "quit"}

BODY_PARTS = {
    "head": ["head", "skull", "forehead", "temple", "headache", "migraine"],
    "eye": ["eye", "eyes", "vision"],
    "ear": ["ear", "ears"],
    "nose": ["nose", "nostril", "nostrils"],
    "throat": ["throat", "tonsil", "tonsils"],
    "neck": ["neck"],
    "chest": ["chest", "ribs", "heart"],
    "stomach": ["stomach", "belly", "abdomen", "tummy"],
    "back": ["back", "spine"],
    "shoulder": ["shoulder", "shoulders"],
    "arm": ["arm", "arms", "elbow"],
    "hand": ["hand", "hands", "wrist", "finger", "fingers"],
    "hip": ["hip", "hips", "pelvis"],
    "leg": ["leg", "legs", "thigh", "knee", "knees", "calf"],
    "foot": ["foot", "feet", "ankle", "toe", "toes", "heel"],
    "skin": ["skin", "rash", "itch", "itching"],
    "tooth": ["tooth", "teeth", "gum", "gums", "jaw"],
}

MEDICINES = [
    "paracetamol", "acetaminophen", "dolo", "crocin", "calpol", "ibuprofen",
    "brufen", "aspirin", "diclofenac", "naproxen", "tramadol", "combiflam",
    "amoxicillin", "augmentin", "azithromycin", "ciprofloxacin",
    "doxycycline", "cephalexin", "cefixime", "metronidazole", "clindamycin",
    "cetirizine", "levocetirizine", "loratadine", "fexofenadine",
    "chlorpheniramine", "montelukast", "salbutamol", "benadryl",
    "omeprazole", "pantoprazole", "ranitidine", "famotidine", "rabeprazole",
    "domperidone", "ondansetron", "loperamide", "antacid", "digene",
    "metformin", "glimepiride", "insulin", "amlodipine", "atenolol",
    "losartan", "telmisartan", "metoprolol", "atorvastatin", "rosuvastatin",
    "clopidogrel", "warfarin", "ramipril",
    "prednisolone", "dexamethasone", "levothyroxine", "vitamin", "calcium",
    "ors", "zinc", "folic", "gabapentin", "sertraline",
]

# openFDA uses US generic names, so map Indian/brand names to them
FDA_NAMES = {
    "paracetamol": "acetaminophen", "dolo": "acetaminophen",
    "crocin": "acetaminophen", "calpol": "acetaminophen",
    "brufen": "ibuprofen", "salbutamol": "albuterol",
    "augmentin": "amoxicillin",
}

PAIN_WORDS = {
    "mild": 3, "slight": 2, "little": 2, "minor": 2,
    "moderate": 5, "medium": 5,
    "bad": 7, "strong": 7, "severe": 8, "intense": 8, "terrible": 9,
    "unbearable": 10, "worst": 10, "excruciating": 10,
}


def _words(text):
    return re.findall(r"[a-z]+", text.lower())


def is_greeting(text):
    words = _words(text)
    if not words or len(words) > 3:
        return False
    return words[0] in GREETINGS or " ".join(words[:2]) in GREETINGS


def find_body_parts(text):
    words = _words(text)
    return [p for p, syns in BODY_PARTS.items() if any(w in syns for w in words)]


def find_medicines(text):
    found = []
    for w in _words(text):
        if len(w) < 4:
            continue
        m = process.extractOne(w, MEDICINES, scorer=fuzz.ratio, score_cutoff=85)
        if m and m[0] not in found:
            found.append(m[0])
    return found


def find_pain_level(text):
    t = text.lower()
    m = re.search(r"\b(10|[1-9])\s*(?:/|out of)\s*10\b", t)
    if m:
        return int(m.group(1))
    m = re.search(r"pain(?:\s+level)?(?:\s+is|\s+of)?\s*(10|[1-9])\b", t)
    if m:
        return int(m.group(1))
    for w in _words(t):
        if w in PAIN_WORDS:
            return PAIN_WORDS[w]
    return None


def find_duration(text):
    m = re.search(r"(\d+)\s*(day|days|week|weeks|month|months|hour|hours)", text.lower())
    return f"{m.group(1)} {m.group(2)}" if m else None


def predict_intent(text):
    return model.predict(vectorizer.transform([text]))[0]


def is_valid_answer(text):
    cleaned = text.strip()
    return len(cleaned) >= 2 and any(c.isalpha() for c in cleaned)


def safety_reply(name, profile):
    result = check_drug_safety(FDA_NAMES.get(name, name), profile)
    if result["status"] == "not_found":
        return f"I couldn't find safety information for {name}. Please ask your doctor or pharmacist."
    if result["status"] == "warning":
        flags = "; ".join(result["flags"])
        return f"Be careful with {name}: {flags}. Please check with your doctor or pharmacist before taking it."
    return f"I found no conflicts between {name} and your health profile. This is not medical advice, so confirm with your doctor or pharmacist if you are unsure."


def get_reply(user_id, text, profile=None, language="en", original=None):
    # Cancel a symptom conversation
    if text.strip().lower() in EXIT_WORDS:
        conversation_state.pop(user_id, None)
        return {"intent": "general_query", "reply": "No problem, I've stopped that. Let me know if you'd like to check symptoms again."}

    # Continue a symptom conversation
    if user_id in conversation_state:
        state = conversation_state[user_id]

        if not is_valid_answer(text):
            return {
                "intent": "symptom_check",
                "reply": "I didn't quite catch that — could you answer in a few words? " + SYMPTOM_QUESTIONS[state["step"]],
            }

        state["answers"].append(text)
        state["step"] += 1

        if state["step"] < len(SYMPTOM_QUESTIONS):
            return {"intent": "symptom_check", "reply": SYMPTOM_QUESTIONS[state["step"]]}

        description = ". ".join([state["initial_symptom"]] + state["answers"])
        disease = predict_disease(description)
        del conversation_state[user_id]
        return {
            "intent": "symptom_check",
            "reply": (
                f"Based on everything you've told me, this could be related to: {disease}. "
                f"This is an educational estimate, not a diagnosis — please consult a doctor if symptoms persist or worsen."
            ),
        }

    info = {
        "body_parts": find_body_parts(text),
        "medicines": find_medicines(text),
        "pain_level": find_pain_level(text),
        "duration": find_duration(text),
    }

    # Short greeting: instant reply, no API call
    if is_greeting(text):
        return {"intent": "greeting", "reply": GREETING_REPLY, "entities": info}

    # Medicine mentioned (and no body part): safety check
    if info["medicines"] and not info["body_parts"]:
        if profile is None:
            names = ", ".join(info["medicines"])
            return {
                "intent": "drug_safety",
                "reply": f"I noticed you mentioned {names}. " + INTENT_REPLIES["drug_safety"],
                "entities": info,
            }
        replies = [safety_reply(n, profile) for n in info["medicines"][:3]]
        return {"intent": "drug_safety", "reply": " ".join(replies), "entities": info}

    intent = predict_intent(text)

    # Start the symptom conversation, skipping questions already answered
    if intent == "symptom_check" or (info["body_parts"] and intent == "general_query"):
        state = {"step": 0, "initial_symptom": text, "answers": []}
        prefix = ""

        if info["body_parts"]:
            parts = ", ".join(info["body_parts"])
            state["answers"].append(parts)
            state["step"] = 1
            prefix = f"Got it, {parts}. "
            if info["pain_level"] is not None:
                state["answers"].append(f"pain level {info['pain_level']} out of 10")
                state["step"] = 2
                if info["duration"]:
                    state["answers"].append(info["duration"])
                    state["step"] = 3

        conversation_state[user_id] = state
        return {"intent": "symptom_check", "reply": prefix + SYMPTOM_QUESTIONS[state["step"]], "entities": info}

    # Everything the rules above didn't handle goes to Gemini;
    # if it fails, use the fixed reply below
    ai_reply = ask_gemini(user_id, original or text, language)
    if ai_reply:
        return {"intent": "general_query", "reply": ai_reply, "entities": info, "translated": True}

    reply = INTENT_REPLIES.get(intent, "I'm not sure I understood that. Could you rephrase?")
    return {"intent": intent, "reply": reply, "entities": info} 