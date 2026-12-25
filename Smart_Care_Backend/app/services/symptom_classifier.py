import os

import joblib
import pandas as pd
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.naive_bayes import MultinomialNB
from sklearn.pipeline import Pipeline
from sklearn.model_selection import train_test_split
from sklearn.metrics import accuracy_score, classification_report

# app/services/ -> app/ -> backend/
SERVICES_DIR = os.path.dirname(os.path.abspath(__file__))
APP_DIR = os.path.dirname(SERVICES_DIR)
BACKEND_DIR = os.path.dirname(APP_DIR)

DATA_PATH = os.path.join(BACKEND_DIR, "data", "symptoms_dataset.csv")
MODEL_PATH = os.path.join(APP_DIR, "ml_models", "symptom_model.pkl")


def train_model():
    df = pd.read_csv(DATA_PATH)
    df = df.dropna(subset=["text", "label"])

    X = df["text"]
    y = df["label"]

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42
    )

    pipeline = Pipeline([
        ("tfidf", TfidfVectorizer(stop_words="english", max_features=5000)),
        ("nb", MultinomialNB()),
    ])

    pipeline.fit(X_train, y_train)

    predictions = pipeline.predict(X_test)
    print("Accuracy:", accuracy_score(y_test, predictions))
    print(classification_report(y_test, predictions))

    joblib.dump(pipeline, MODEL_PATH)
    print(f"Model saved to {MODEL_PATH}")
    return pipeline


def predict_disease(symptom_text: str) -> str:
    pipeline = joblib.load(MODEL_PATH)
    prediction = pipeline.predict([symptom_text])
    return prediction[0]


if __name__ == "__main__":
    train_model()
    sample = "fever, cough, headache"
    print(f"Sample prediction for '{sample}':", predict_disease(sample))
