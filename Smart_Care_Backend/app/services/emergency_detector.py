import re

# Phrases that point to a medical emergency. Matched on lower-case English text.
_EMERGENCY_PATTERNS = [
    # chest / heart
    r"chest (pain|pains|tightness|pressure|discomfort)",
    r"pain in (my |the )?chest",
    r"heart attack",
    # breathing
    r"(difficulty|trouble|struggling|hard) (in )?(breathing|to breathe)",
    r"(cannot|can not|can't|cant|unable to|not able to) breathe",
    r"short(ness)? of breath",
    r"breathless",
    r"gasping",
    # consciousness and seizures
    r"unconscious",
    r"passed out",
    r"fainted",
    r"not responding",
    r"seizure",
    r"convulsion",
    # stroke signs
    r"face (is )?drooping",
    r"slurred speech",
    r"sudden weakness",
    # bleeding
    r"(heavy|severe|uncontrolled) bleeding",
    r"(vomiting|vomited|coughing up|coughing) blood",
    # severe allergic reaction
    r"(throat|tongue|face) (is )?swelling",
    r"swelling (of|in) (the |my )?(throat|tongue|face)",
    r"throat (is )?closing",
    # poisoning
    r"overdose",
]

_COMPILED = [re.compile(p) for p in _EMERGENCY_PATTERNS]

# "no chest pain", "without difficulty breathing", "do not have chest pain"
_NEGATION = re.compile(
    r"\b(no|not|without|never|don't have|dont have|do not have)\s+(any\s+)?$"
)


def is_emergency(text):
    """True if the text describes a symptom that needs urgent medical care."""
    if not text:
        return False
    text = text.lower()
    for pattern in _COMPILED:
        for match in pattern.finditer(text):
            before = text[max(0, match.start() - 20):match.start()]
            if _NEGATION.search(before):
                continue
            return True
    return False