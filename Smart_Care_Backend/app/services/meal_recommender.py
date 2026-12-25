from datetime import date

NONE_WORDS = {"", "none", "non", "nil", "na", "n/a", "no", "not applicable"}

# word typed in the profile -> condition tag
CONDITION_WORDS = {
    "diabet": "diabetes", "sugar": "diabetes",
    "blood pressure": "bp", "hypertens": "bp", "bp": "bp",
    "heart": "heart", "cardiac": "heart",
    "cholesterol": "cholesterol", "lipid": "cholesterol",
}

# word typed in the profile -> allergen tag
ALLERGEN_WORDS = {
    "peanut": "peanut", "nut": "nuts", "almond": "nuts", "cashew": "nuts",
    "milk": "milk", "dairy": "milk", "lactose": "milk", "curd": "milk",
    "egg": "egg", "gluten": "gluten", "wheat": "gluten",
    "fish": "fish", "shellfish": "shellfish", "prawn": "shellfish",
    "shrimp": "shellfish", "soy": "soy",
}

ALL = {"diabetes", "bp", "heart", "cholesterol", "weight"}

# (name, slot, allergens, suits)
MEALS = [
    ("Ragi dosa with sambar", "breakfast", set(), ALL),
    ("Moong dal cheela with mint chutney", "breakfast", set(), ALL),
    ("Vegetable oats upma", "breakfast", {"gluten"}, ALL),
    ("Idli with sambar", "breakfast", set(), {"bp", "heart", "cholesterol", "weight"}),
    ("Boiled egg with a fruit", "breakfast", {"egg"}, {"diabetes", "bp", "weight"}),

    ("Brown rice, dal and vegetable curry", "lunch", set(), ALL),
    ("Vegetable millet khichdi", "lunch", set(), ALL),
    ("Chickpea and cucumber salad bowl", "lunch", set(), ALL),
    ("Grilled fish with vegetables and millet", "lunch", {"fish"}, ALL),
    ("Curd rice with cucumber salad", "lunch", {"milk"}, {"bp", "heart", "cholesterol", "weight"}),
    ("Roti with palak paneer (small portion)", "lunch", {"milk", "gluten"}, {"diabetes", "bp", "weight"}),

    ("Sprouts salad with lemon", "snack", set(), ALL),
    ("Roasted chana", "snack", set(), ALL),
    ("Guava or apple slices", "snack", set(), ALL),
    ("Cucumber and carrot sticks", "snack", set(), ALL),
    ("Unsalted buttermilk", "snack", {"milk"}, ALL),
    ("A small handful of almonds", "snack", {"nuts"}, ALL),

    ("Clear vegetable soup with 2 phulkas", "dinner", {"gluten"}, ALL),
    ("Ragi roti with vegetable curry", "dinner", set(), ALL),
    ("Lentil soup with steamed vegetables", "dinner", set(), ALL),
    ("Grilled chicken with sauteed vegetables", "dinner", set(), {"diabetes", "bp", "heart", "weight"}),
    ("Vegetable dal with 1 chapati", "dinner", {"gluten"}, ALL),
]

AVOID = {
    "diabetes": ["Sweets, sugary drinks and fruit juice", "White rice and white bread in large portions"],
    "bp": ["Pickles, papad and packet snacks", "Extra salt on the plate"],
    "heart": ["Deep fried food and ghee in large amounts", "Processed and packaged meat"],
    "cholesterol": ["Fried food and bakery items", "Organ meat and egg yolks in excess"],
    "weight": ["Sugary drinks and late night snacking", "Large portions of rice and fried items"],
}

TIPS = {
    "diabetes": "Eat at fixed times and keep the plate half vegetables.",
    "bp": "Cook with less salt and add lemon or herbs for taste.",
    "heart": "Choose grilled, steamed or boiled over fried.",
    "cholesterol": "Add oats, beans and fruit for fibre.",
    "weight": "Walk for 20 to 30 minutes after meals and drink water before eating.",
}
ALLERGEN_AVOID = {
    "peanut": "Peanuts, peanut oil and peanut chutney",
    "nuts": "Almonds, cashews and other tree nuts",
    "milk": "Milk, curd, paneer, ghee and butter",
    "egg": "Eggs and bakery items made with egg",
    "gluten": "Wheat, rava, maida and bread",
    "fish": "Fish and fish oil",
    "shellfish": "Prawns, crab and other shellfish",
    "soy": "Soy milk, tofu and soy chunks",
}

EAT_TYPES = {
    "diabetes": "Millets, dals and green vegetables",
    "bp": "Fresh fruits, vegetables and low-salt home food",
    "heart": "Steamed or grilled food, fruits and vegetables",
    "cholesterol": "Beans, fruits and vegetables",
    "weight": "Sprouts, dals, vegetables and light dinners",
}

DEFAULT_EAT = "Whole grains, vegetables, dal and fruits"


def _items(text):
    """Split a profile field like 'diabetes, none' into clean lowercase words."""
    if not text:
        return []
    parts = [p.strip().lower() for p in str(text).replace(";", ",").split(",")]
    return [p for p in parts if p not in NONE_WORDS]


def _match(items, table):
    found = set()
    for item in items:
        for word, tag in table.items():
            if word in item:
                found.add(tag)
    return found


def _bmi(profile):
    h, w = profile.height, profile.weight
    if not h or not w:
        return None
    h_m = h / 100 if h > 3 else h  # accepts cm or metres
    return round(w / (h_m * h_m), 1)


def get_recommendations(profile):
    conditions = _match(_items(profile.existing_conditions), CONDITION_WORDS)
    allergies = _match(_items(profile.allergies), ALLERGEN_WORDS)

    bmi = _bmi(profile)
    if bmi is not None and bmi >= 25:
        conditions.add("weight")

    day = date.today().toordinal()  # menu changes every day
    meals = {}
    for slot in ("breakfast", "lunch", "snack", "dinner"):
        options = [
            m[0] for m in MEALS
            if m[1] == slot
            and not (m[2] & allergies)
            and conditions <= m[3]
        ]
        if not options:
            meals[slot] = []
            continue
        start = day % len(options)
        meals[slot] = [options[(start + i) % len(options)] for i in range(min(2, len(options)))]

    avoid = [ALLERGEN_AVOID[a] for a in sorted(allergies)]
    tips, eat = [], []
    for c in sorted(conditions):
        avoid += AVOID[c]
        tips.append(TIPS[c])
        eat.append(EAT_TYPES[c])
    if not eat:
        eat.append(DEFAULT_EAT)
    if not conditions:
        tips.append("Eat a balanced plate with vegetables, a protein and a whole grain.")

    return {
        "bmi": bmi,
        "conditions": sorted(conditions),
        "allergies": sorted(allergies),
        "meals": meals,
        "avoid": avoid,
        "eat": eat,
        "tips": tips,
        "disclaimer": "General food guidance only. Please follow your doctor's or dietitian's advice.",
    }