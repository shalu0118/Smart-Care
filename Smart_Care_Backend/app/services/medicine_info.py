"""Plain-language purpose of common medicines, matched from a scanned medicine name.

The purposes are written by hand in simple English on purpose. They are not taken
from openFDA, because FDA label text is too technical. A medicine that is not in
this list gets no purpose, so the app never guesses.

To add a medicine, add one line to MEDICINES:
    "generic name": ("purpose in simple words", ["brand or other name", ...]),
"""
import re

try:
    from rapidfuzz import fuzz, process
except ImportError:  # the chatbot already needs rapidfuzz, this is only a safety net
    fuzz = process = None

FUZZY_CUTOFF = 90

MEDICINES = {
    # pain and fever
    "paracetamol": (
        "Fever and mild to moderate pain",
        ["acetaminophen", "dolo", "crocin", "calpol", "pcm", "paracip"],
    ),
    "ibuprofen": ("Pain, swelling and fever", ["brufen", "advil"]),
    "ibuprofen and paracetamol": ("Pain, swelling and fever", ["combiflam"]),
    "diclofenac": ("Pain and swelling, such as joint and muscle pain", ["voveran", "voltaren"]),
    "aceclofenac": ("Pain and swelling, such as joint and muscle pain", ["zerodol", "aceclo"]),
    "aceclofenac and paracetamol": (
        "Pain, swelling and fever",
        ["zerodol p", "aceclo plus"],
    ),
    "naproxen": ("Pain and swelling", ["naprosyn"]),
    "mefenamic acid": ("Pain, fever and period pain", ["meftal"]),
    "aspirin": (
        "Pain and fever. A low dose is also used to help prevent blood clots",
        ["ecosprin", "disprin"],
    ),
    "tramadol": ("Moderate to severe pain", ["tramazac"]),
    "thiocolchicoside": ("Muscle spasm and stiffness", ["thiocol"]),
    "gabapentin": ("Nerve pain and some types of seizures", ["gabapin"]),
    "pregabalin": ("Nerve pain", ["pregabid", "lyrica"]),
    # infections
    "amoxicillin": ("Bacterial infections", ["amoxil", "mox"]),
    "amoxicillin and clavulanic acid": ("Bacterial infections", ["augmentin", "clavam"]),
    "azithromycin": ("Bacterial infections", ["azithral", "azee", "zithromax"]),
    "ciprofloxacin": ("Bacterial infections", ["cipro", "ciplox"]),
    "ofloxacin": ("Bacterial infections", ["oflox"]),
    "cefixime": ("Bacterial infections", ["zifi", "suprax"]),
    "doxycycline": ("Bacterial infections", ["doxy", "doxt"]),
    "metronidazole": (
        "Infections caused by bacteria and parasites, such as in the gut or teeth",
        ["flagyl", "metrogyl"],
    ),
    "fluconazole": ("Fungal infections", ["forcan", "zocon"]),
    "albendazole": ("Worm infections in the gut", ["zentel"]),
    "ivermectin": ("Parasite infections such as worms and scabies", ["ivecop"]),
    # allergy, cough, breathing
    "cetirizine": ("Allergy: runny nose, sneezing and itching", ["zyrtec", "okacet", "cetzine"]),
    "levocetirizine": ("Allergy: runny nose, sneezing and itching", ["levocet", "xyzal"]),
    "loratadine": ("Allergy: runny nose, sneezing and itching", ["claritin"]),
    "fexofenadine": ("Allergy: runny nose, sneezing and itching", ["allegra"]),
    "chlorpheniramine": ("Cold and allergy symptoms", ["cpm"]),
    "montelukast": ("Asthma and allergies", ["montair"]),
    "salbutamol": ("Asthma and wheezing, it opens the airways", ["albuterol", "asthalin", "ventolin"]),
    "ambroxol": ("Cough with thick phlegm", ["ambrodil"]),
    "dextromethorphan": ("Dry cough", []),
    "prednisolone": ("Swelling and allergic conditions (a steroid)", ["wysolone"]),
    # stomach
    "pantoprazole": ("Acidity, heartburn and stomach ulcers", ["pan", "pantop", "pantocid"]),
    "pantoprazole and domperidone": (
        "Acidity and heartburn, with nausea",
        ["pan d", "pantop d", "pantocid d"],
    ),
    "omeprazole": ("Acidity, heartburn and stomach ulcers", ["omez", "prilosec"]),
    "esomeprazole": ("Acidity, heartburn and stomach ulcers", ["nexium", "esomac"]),
    "rabeprazole": ("Acidity, heartburn and stomach ulcers", ["razo", "rablet"]),
    "famotidine": ("Acidity and heartburn", ["famocid"]),
    "domperidone": ("Nausea, vomiting and bloating", ["domstal", "vomistop"]),
    "ondansetron": ("Nausea and vomiting", ["ondem", "zofran"]),
    "loperamide": ("Diarrhoea", ["eldoper"]),
    "dicyclomine": ("Stomach cramps and pain", ["dicyclomine hydrochloride"]),
    "oral rehydration salts": ("Dehydration from diarrhoea or vomiting", ["ors", "electral"]),
    # diabetes, heart, thyroid
    "metformin": ("Type 2 diabetes, to control blood sugar", ["glycomet", "glucophage"]),
    "glimepiride": ("Type 2 diabetes, to control blood sugar", ["amaryl"]),
    "amlodipine": ("High blood pressure", ["amlong", "norvasc"]),
    "atenolol": ("High blood pressure and heart conditions", ["aten"]),
    "metoprolol": ("High blood pressure and heart conditions", ["metolar"]),
    "telmisartan": ("High blood pressure", ["telma"]),
    "losartan": ("High blood pressure", ["losar"]),
    "atorvastatin": ("High cholesterol", ["atorva", "lipitor"]),
    "rosuvastatin": ("High cholesterol", ["rosuvas", "crestor"]),
    "clopidogrel": ("Prevents blood clots, to protect the heart and brain", ["clopilet", "plavix"]),
    "levothyroxine": ("Underactive thyroid (hypothyroidism)", ["thyronorm", "eltroxin"]),
    # vitamins and minerals
    "vitamin d3": ("Vitamin D deficiency, for strong bones", ["cholecalciferol", "d3"]),
    "calcium": ("Strong bones and calcium deficiency", ["shelcal", "calcium carbonate"]),
    "iron": ("Low iron (anaemia)", ["ferrous sulphate", "ferrous"]),
    "folic acid": ("Folate deficiency and anaemia, also used in pregnancy", ["folvite"]),
    "vitamin b12": (
        "Vitamin B12 deficiency and nerve health",
        ["methylcobalamin", "cyanocobalamin", "mecobalamin", "b12"],
    ),
    "vitamin c": ("Vitamin C deficiency and general health", ["limcee", "ascorbic acid"]),
    "zinc": ("Zinc deficiency, also used in diarrhoea", ["zinc sulphate"]),
    "multivitamin": ("Vitamin and mineral supplement", ["becosules", "zincovit", "b complex"]),
}

# name or brand -> generic name
_LOOKUP = {}
for _generic, (_purpose, _aliases) in MEDICINES.items():
    for _name in [_generic] + _aliases:
        _LOOKUP[_name] = _generic

# longest first, so "pan d" is tried before "pan"
_NAMES_LONGEST_FIRST = sorted(_LOOKUP, key=len, reverse=True)
_SINGLE_WORD_NAMES = [n for n in _LOOKUP if " " not in n and len(n) >= 5]

# words on a prescription that are not part of the medicine name
_NOISE = re.compile(
    r"\b(tab|tabs|tablet|tablets|cap|caps|capsule|capsules|syp|syrup|susp|suspension|"
    r"inj|injection|drops|oint|ointment|cream|gel|sr|xr|er|ds|forte)\b"
)
# strengths such as 500, 500mg, 5 ml, 0.5 mg (not the digit in d3 or b12)
_STRENGTH = re.compile(r"\b\d+(?:\.\d+)?\s*(?:mg|mcg|g|ml|iu|%)?(?![a-z0-9])")


def _clean(name):
    text = (name or "").lower()
    text = re.sub(r"[^a-z0-9.\s]", " ", text)  # drops + / - ( ) , and so on
    text = _STRENGTH.sub(" ", text)
    text = _NOISE.sub(" ", text)
    return re.sub(r"\s+", " ", text).strip()


def lookup_medicine(name):
    """Find the purpose of a scanned medicine name.

    Returns {"found": bool, "generic": str or None, "purpose": str or None,
             "approximate": bool}. approximate is True when the name was only a close match.
    """
    text = _clean(name)
    generics = []

    # 1. exact names and brands, whole words only
    remaining = f" {text} "
    for known in _NAMES_LONGEST_FIRST:
        pattern = f" {known} "
        if pattern in remaining:
            generic = _LOOKUP[known]
            if generic not in generics:
                generics.append(generic)
            remaining = remaining.replace(pattern, " ", 1)

    # 2. a close match for a misread word, for example "Paracetamo1"
    approximate = False
    if not generics and process is not None:
        for word in text.split():
            if len(word) < 5:
                continue
            best = process.extractOne(word, _SINGLE_WORD_NAMES, scorer=fuzz.ratio)
            if best and best[1] >= FUZZY_CUTOFF:
                generic = _LOOKUP[best[0]]
                if generic not in generics:
                    generics.append(generic)
                approximate = True

    if not generics:
        return {"found": False, "generic": None, "purpose": None, "approximate": False}

    purposes = []
    for g in generics:
        p = MEDICINES[g][0]
        if p not in purposes:
            purposes.append(p)

    return {
        "found": True,
        "generic": ", ".join(g.title() for g in generics),
        "purpose": "; ".join(purposes),
        "approximate": approximate,
    }