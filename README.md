# Smart Care — Multilingual Symptom Mapper and Drug Analyzer

An AI-powered healthcare platform that helps users understand prescriptions, 
check medicine safety, and get preliminary symptom guidance — in multiple 
languages, without needing medical expertise.

## Features (In Progress)

- ✅ User health profile management (registration, login, secure password hashing, JWT auth)
- ✅ REST API backend with Flask + SQLite
- ✅ AI symptom classification (TF-IDF + Naive Bayes, 94% accuracy on Symptom2Disease dataset)
- ✅ Vitals sync, medicine reminders, hydration tracking, medical records (metadata) — supporting modules
- 🔜 Prescription OCR scanning and translation
- 🔜 Drug interaction & allergy safety checks (openFDA)
- 🔜 Multilingual voice/text symptom checker
- 🔜 Smartwatch health monitoring integration
- 🔜 Flutter frontend (in progress)

## Tech Stack

**Backend:** Python, Flask (app factory + blueprints), Flask-SQLAlchemy, SQLite, Flask-JWT-Extended  
**ML/NLP:** scikit-learn (TF-IDF + Naive Bayes), NLTK  
**Auth:** Werkzeug password hashing, JWT access tokens  
**Frontend:** Flutter

## Project Structure

```
backend/
├── app/
│   ├── routes/       # Blueprints: auth, symptom, vitals, reminders, hydration, records
│   ├── models/       # SQLAlchemy models
│   ├── services/     # Symptom classifier
│   └── ml_models/    # Trained model (.pkl)
├── data/             # Training dataset
├── instance/         # SQLite database
├── config.py
├── run.py            # Entry point
└── requirements.txt
```

## Getting Started

```bash
cd backend
python -m venv venv
venv\Scripts\activate          # Windows
pip install -r requirements.txt
python run.py
```

Server runs at `http://127.0.0.1:5000`

### API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/` | Health check |
| POST | `/api/user/profile` | Create user profile |
| GET | `/api/user/profile/<id>` | Get user profile |
| POST | `/api/auth/login` | User login |
| POST | `/api/auth/reset-password` | Reset password |
| POST | `/api/auth/google` | Google sign-in *(not yet configured)* |
| POST | `/api/auth/abha` | ABHA sign-in *(not yet configured)* |
| POST | `/api/symptom` | AI symptom prediction |
| POST | `/api/vitals/sync` | Log vitals (heart rate, SpO2, blood sugar) |
| GET | `/api/vitals/latest` | Get latest vitals |
| GET | `/api/reminders` | List medicine reminders |
| POST | `/api/reminders` | Create a reminder |
| POST | `/api/reminders/mark-taken` | Toggle reminder as taken |
| GET | `/api/hydration/today` | Today's hydration log + streak |
| POST | `/api/hydration/add-water` | Log water intake |
| GET | `/api/records` | List medical records |
| POST | `/api/records/upload` | Upload record metadata |
| POST | `/api/records/<id>/share` | Generate share link for a record |
| POST | `/api/records/scan` | Prescription OCR scan *(Module 3, not yet implemented)* |

## Status

🚧 Under active development — final year student project.