import re

# OCR often mixes up letters and digits inside a dose like 1-0-1.
# Dose digits are almost always 0, 1 or 2, so only those misreads are fixed.
OCR_FIXES = {
    'o': '0', 'O': '0',
    'l': '1', 'I': '1', 'i': '1', '|': '1', '!': '1',
    'z': '2', 'Z': '2',
}

_DIGIT = r'[0-2OolIi|!Zz]'
# dash, en dash, em dash, minus sign, underscore, plus, slash or dot between digits
_SEP = r'\s*[-\u2013\u2014\u2212_+/.]\s*'

# 1-0-1, 1 - 0 - 1, 1+0+1, 1/0/1, l-O-l, and 4-part 1-0-0-1
DASH_DOSE = re.compile(
    rf'(?<![\w.]){_DIGIT}(?:{_SEP}{_DIGIT}){{2,3}}(?!\w)'
)

# EasyOCR often drops faint dashes and returns "1  0  1" (three separate boxes)
SPACED_DOSE = re.compile(
    r'(?<![\w.\-/+])([0-2])\s+([0-2])\s+([0-2])(?![\w.\-/+])'
)

TIMING_MAP = {
    'AF': 'After Food',
    'A/F': 'After Food',
    'BF': 'Before Food',
    'B/F': 'Before Food',
}

_ONCE = {"morning": 1, "afternoon": 0, "night": 0}
_TWICE = {"morning": 1, "afternoon": 0, "night": 1}
_THRICE = {"morning": 1, "afternoon": 1, "night": 1}
_NIGHT = {"morning": 0, "afternoon": 0, "night": 1}

_PER_DAY = r'\s*(?:a\s+|per\s+|/\s*)?(?:day|daily)\b'

FREQUENCY_PATTERNS = [
    (re.compile(
        r'\b(?:(?:thrice|three\s+times)(?:' + _PER_DAY + r')?'
        r'|(?:3|4|four)\s*(?:times|x)' + _PER_DAY + r')', re.I), _THRICE),
    (re.compile(
        r'\b(?:(?:twice|two\s+times)(?:' + _PER_DAY + r')?'
        r'|2\s*(?:times|x)' + _PER_DAY + r')', re.I), _TWICE),
    (re.compile(r'\b(?:once|1\s*(?:time|x))' + _PER_DAY, re.I), _ONCE),
    (re.compile(r'\b(?:tds|tid|qid|qds)\b', re.I), _THRICE),
    (re.compile(r'\b(?:bd|bid)\b', re.I), _TWICE),
    (re.compile(r'\b(?:od|qd)\b', re.I), _ONCE),
    (re.compile(r'\b(?:hs|nocte|bedtime|at\s+night|every\s+night)\b', re.I), _NIGHT),
]

MEDICINE_HINT_PATTERN = re.compile(r'\b\d+\s*(mg|ml|mcg|g)\b', re.IGNORECASE)

# Lines that start like a medicine name, e.g. "Tab Paracetamol"
NAME_PREFIX_PATTERN = re.compile(
    r'^\s*(?:tab|tabs|tablet|cap|caps|capsule|syp|syrup|susp|inj|drops?|oint|cream|gel)\b',
    re.IGNORECASE,
)

Q_HOUR_PATTERN = re.compile(r'\bq(\d{1,2})h\b', re.IGNORECASE)

Q_HOUR_DOSAGE = {
    4: {"morning": 1, "afternoon": 1, "night": 1},   # q4h ~ every 4 hrs (approx 3x marked)
    6: {"morning": 1, "afternoon": 1, "night": 1},   # q6h ~ 4x/day
    8: {"morning": 1, "afternoon": 1, "night": 1},   # q8h ~ 3x/day
    12: {"morning": 1, "afternoon": 0, "night": 1},  # q12h ~ 2x/day
    24: {"morning": 1, "afternoon": 0, "night": 0},  # q24h ~ once/day
}

# A dose-only line can join a medicine line that is at most this many lines above it
MAX_LINES_BETWEEN = 2


def _dose_from_token(token: str):
    """Turn a token like '1-0-1' or 'l - O - l' into morning/afternoon/night."""
    digits = [int(OCR_FIXES.get(ch, ch)) for ch in re.findall(_DIGIT, token)]
    if len(digits) == 3:
        m, a, n = digits
    elif len(digits) == 4:
        # morning - afternoon - evening - night: evening and night share the night slot
        m, a, e, n = digits
        n = max(e, n)
    else:
        return None
    return {"morning": m, "afternoon": a, "night": n}


def _find_dose(line: str):
    """Return (dosage dict, start, end) for the first dose found in the line, else None."""
    # 1. dash style: 1-0-1
    for match in DASH_DOSE.finditer(line):
        dosage = _dose_from_token(match.group())
        if dosage is not None:
            return dosage, match.start(), match.end()

    # 2. words and short forms: once daily, twice a day, BD, TDS, HS ...
    for pattern, dosage in FREQUENCY_PATTERNS:
        match = pattern.search(line)
        if match:
            return dict(dosage), match.start(), match.end()

    # 3. every X hours: q6h, q8h, q12h ...
    qmatch = Q_HOUR_PATTERN.search(line)
    if qmatch:
        hours = int(qmatch.group(1))
        if hours in Q_HOUR_DOSAGE:
            return dict(Q_HOUR_DOSAGE[hours]), qmatch.start(), qmatch.end()

    # 4. three digits with only spaces between them: 1 0 1
    smatch = SPACED_DOSE.search(line)
    if smatch:
        dosage = {
            "morning": int(smatch.group(1)),
            "afternoon": int(smatch.group(2)),
            "night": int(smatch.group(3)),
        }
        return dosage, smatch.start(), smatch.end()

    return None


def _find_timing(line: str):
    for key, value in TIMING_MAP.items():
        if re.search(rf'\b{re.escape(key)}\b', line, re.IGNORECASE):
            return value
    return None


def _has_letters(text: str) -> bool:
    return len(re.findall(r'[A-Za-z]', text)) >= 3


def _looks_like_medicine(line: str) -> bool:
    return bool(MEDICINE_HINT_PATTERN.search(line) or NAME_PREFIX_PATTERN.match(line))


def _average(a, b):
    values = [v for v in (a, b) if v is not None]
    return round(sum(values) / len(values), 1) if values else None


def group_into_rows(results, y_ratio=0.6):
    """Join EasyOCR boxes on the same line, so the medicine name, dose and timing stay together."""
    items = []
    for bbox, text, conf in results:
        text = (text or "").strip()
        if not text:
            continue
        xs = [p[0] for p in bbox]
        ys = [p[1] for p in bbox]
        items.append({
            "text": text,
            "conf": float(conf),
            "x": min(xs),
            "y": sum(ys) / len(ys),
            "h": max(ys) - min(ys),
        })

    items.sort(key=lambda i: i["y"])

    rows = []
    for item in items:
        if rows:
            last = rows[-1]
            y_mean = sum(i["y"] for i in last) / len(last)
            h_mean = sum(i["h"] for i in last) / len(last)
            if abs(item["y"] - y_mean) <= max(h_mean, 1) * y_ratio:
                last.append(item)
                continue
        rows.append([item])

    output = []
    for row in rows:
        row.sort(key=lambda i: i["x"])
        text = "  ".join(i["text"] for i in row)
        conf = round(sum(i["conf"] for i in row) / len(row) * 100, 1)
        output.append((text, conf))
    return output


def structure_prescription_text(lines, confidence_map=None):
    structured = []

    # A medicine line with no dose yet. The dose may be on the next line.
    pending = None
    pending_age = 0

    for line in lines:
        confidence = confidence_map.get(line) if confidence_map else None
        timing = _find_timing(line)
        found = _find_dose(line)

        if pending is not None:
            pending_age += 1
            if pending_age > MAX_LINES_BETWEEN:
                pending = None

        if found:
            dosage, start, _end = found
            name = line[:start].strip(" -:,.")

            if _has_letters(name):
                # medicine name and dose on the same line
                structured.append({
                    "raw_line": line,
                    "medicine_name": name,
                    "dosage": dosage,
                    "timing": timing,
                    "confidence": confidence,
                })
                pending = None
            elif pending is not None:
                # dose-only line: it belongs to the medicine line above it
                pending["dosage"] = dosage
                pending["raw_line"] = f'{pending["raw_line"]}  {line}'
                pending["timing"] = pending["timing"] or timing
                pending["confidence"] = _average(pending["confidence"], confidence)
                pending = None
            # a dose with no medicine anywhere near it is dropped
            continue

        # no dose on this line: keep it if it looks like a medicine name
        if _looks_like_medicine(line):
            entry = {
                "raw_line": line,
                "medicine_name": line.strip(),
                "dosage": None,  # unknown, may be filled from the next line
                "timing": timing,
                "confidence": confidence,
            }
            structured.append(entry)
            pending = entry
            pending_age = 0

    return structured