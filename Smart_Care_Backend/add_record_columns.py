"""One-time script: adds the new Records columns to your existing database.

Run it once from the backend folder (your data is kept):
    python add_record_columns.py
Safe to run again. Columns that already exist are skipped.
"""
import os
import sqlite3

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.path.join(BASE_DIR, "instance", "smart_care.db")

NEW_COLUMNS = [
    ("stored_name", "VARCHAR(100)"),
    ("mime_type", "VARCHAR(100)"),
    ("file_size", "INTEGER"),
    ("is_favorite", "BOOLEAN DEFAULT 0"),
    ("is_highlighted", "BOOLEAN DEFAULT 0"),
    ("view_count", "INTEGER DEFAULT 0"),
    ("last_viewed_at", "DATETIME"),
]

if not os.path.isfile(DB_PATH):
    raise SystemExit(f"Database not found at {DB_PATH}. Run this from the backend folder.")

conn = sqlite3.connect(DB_PATH)
try:
    existing = {row[1] for row in conn.execute("PRAGMA table_info(medical_records)")}
    if not existing:
        raise SystemExit("Table medical_records not found. Start the backend once, then run this again.")

    for name, ddl in NEW_COLUMNS:
        if name in existing:
            print(f"skipped {name} (already there)")
        else:
            conn.execute(f"ALTER TABLE medical_records ADD COLUMN {name} {ddl}")
            print(f"added   {name}")
    conn.commit()
finally:
    conn.close()
print("Done.")