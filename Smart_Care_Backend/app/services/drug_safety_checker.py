import re
import requests

OPENFDA_URL = "https://api.fda.gov/drug/label.json"

# Profile values that mean "nothing", not a real condition, allergy or medicine
IGNORE = {"none", "non", "no", "nil", "na", "n/a", "-", "nothing"}


def _clean_list(value):
    items = [x.strip() for x in (value or "").lower().split(",")]
    return [x for x in items if x and x not in IGNORE]


def _in_text(term, text):
    return re.search(r"\b" + re.escape(term) + r"\b", text) is not None


def fetch_drug_label(medicine_name):
    """Fetch openFDA label data for a given medicine name."""
    params = {
        "search": f'openfda.generic_name:"{medicine_name}"',
        "limit": 1,
    }
    try:
        response = requests.get(OPENFDA_URL, params=params, timeout=10)
        response.raise_for_status()
        data = response.json()
        results = data.get("results")
        if results:
            return results[0]
    except requests.RequestException:
        pass
    return None


def check_drug_safety(medicine_name, user_profile):
    """Compare a medicine's openFDA label against the user's health profile."""
    label = fetch_drug_label(medicine_name)

    result = {
        "medicine_name": medicine_name,
        "status": "unknown",
        "flags": [],
    }

    if not label:
        result["status"] = "not_found"
        return result

    warnings_text = " ".join(label.get("warnings", [])).lower()
    interactions_text = " ".join(label.get("drug_interactions", [])).lower()
    combined_text = warnings_text + " " + interactions_text

    allergies = _clean_list(user_profile.allergies)
    conditions = _clean_list(user_profile.existing_conditions)
    medications = _clean_list(user_profile.current_medications)

    for allergy in allergies:
        # Direct match: user is allergic to this exact medicine
        if allergy == medicine_name.strip().lower():
            result["flags"].append(f"Direct allergy match: you are allergic to {allergy}")
        # Indirect match: allergy mentioned within this drug's warning text
        elif _in_text(allergy, combined_text):
            result["flags"].append(f"Possible allergy conflict: {allergy}")

    for condition in conditions:
        if _in_text(condition, combined_text):
            result["flags"].append(f"Possible condition warning: {condition}")

    for med in medications:
        if _in_text(med, combined_text):
            result["flags"].append(f"Possible interaction with current medication: {med}")

    result["status"] = "warning" if result["flags"] else "safe"
    return result