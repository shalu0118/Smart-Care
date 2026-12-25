import pandas as pd
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.naive_bayes import MultinomialNB
import pickle
import os

# Load the dataset
df = pd.read_csv("data/chatbot_intents.csv")

X = df["text"]
y = df["intent"]

# Vectorize
vectorizer = TfidfVectorizer()
X_vec = vectorizer.fit_transform(X)

# Train
model = MultinomialNB()
model.fit(X_vec, y)

# Save model + vectorizer together
os.makedirs("app/ml_models", exist_ok=True)
with open("app/ml_models/chatbot_model.pkl", "wb") as f:
    pickle.dump({"model": model, "vectorizer": vectorizer}, f)

print("Chatbot intent model trained and saved to app/ml_models/chatbot_model.pkl")