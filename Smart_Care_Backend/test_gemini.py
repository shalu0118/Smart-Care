import os
import time
import requests
from dotenv import load_dotenv

load_dotenv()
key = os.getenv("GEMINI_API_KEY")

models = [
    "gemini-3.5-flash-lite",
    "gemini-3.1-flash-lite-preview",
    "gemini-3-flash-preview",
    "gemini-3.5-flash",
    "gemini-3.6-flash",
    "gemini-3.7-flash",
]

for m in models:
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent"
    t = time.time()
    try:
        r = requests.post(
            url,
            headers={"x-goog-api-key": key},
            json={"contents": [{"parts": [{"text": "Say hi"}]}]},
            timeout=20,
        )
        note = "OK" if r.status_code == 200 else r.text[:80].replace("\n", " ")
        print(m, r.status_code, round(time.time() - t, 1), note)
    except Exception:
        print(m, "no answer in 20s")