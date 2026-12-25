from deep_translator import GoogleTranslator, MyMemoryTranslator

SUPPORTED = {"en": "English", "ta": "Tamil", "kn": "Kannada", "hi": "Hindi", "te": "Telugu"}

# MyMemory uses regional language codes
_MYMEMORY = {"en": "en-GB", "ta": "ta-IN", "kn": "kn-IN", "hi": "hi-IN"}

def translate_text(text, target="en", source="auto"):
    text = (text or "").strip()
    if not text:
        return ""
    if target not in SUPPORTED:
        raise ValueError(f"Unsupported language: {target}")

    # 1st choice: Google
    try:
        return GoogleTranslator(source=source, target=target).translate(text)
    except Exception as e:
        print(f"[translator] Google failed: {e}")

    # 2nd choice: MyMemory (assumes the text is English)
    try:
        return MyMemoryTranslator(
            source="en-GB", target=_MYMEMORY[target]
        ).translate(text)
    except Exception as e:
        print(f"[translator] MyMemory failed: {e}")

    # Last resort: return the original text
    return text