import os
from datetime import timedelta

from dotenv import load_dotenv

BASE_DIR = os.path.dirname(os.path.abspath(__file__))

# Load the secrets from Smart_Care_Backend/.env
load_dotenv(os.path.join(BASE_DIR, ".env"))


class Config:
    SQLALCHEMY_DATABASE_URI = "sqlite:///" + os.path.join(BASE_DIR, "instance", "smart_care.db")
    SQLALCHEMY_TRACK_MODIFICATIONS = False

    # Where uploaded record files are saved (PDF and photos of reports).
    UPLOAD_FOLDER = os.path.join(BASE_DIR, "uploads", "records")

    # Reject any request bigger than 12 MB before it is read (files are limited to 10 MB).
    MAX_CONTENT_LENGTH = 12 * 1024 * 1024
    
    # JWT secret comes only from .env. The app refuses to start without it.
    JWT_SECRET_KEY = os.environ.get("JWT_SECRET_KEY")
    if not JWT_SECRET_KEY:
        raise RuntimeError("JWT_SECRET_KEY is missing. Add it to Smart_Care_Backend/.env")

    JWT_ACCESS_TOKEN_EXPIRES = timedelta(days=7)