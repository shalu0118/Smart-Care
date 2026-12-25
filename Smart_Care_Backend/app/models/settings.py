import json

from app.extensions import db

class UserSettings(db.Model):
    """One row per user. Every settings section is stored as JSON in `data`,
    so adding a new section later needs no new column or migration."""

    __tablename__ = "user_settings"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer, db.ForeignKey("user_profiles.id"), unique=True, nullable=False
    )
    data = db.Column(db.Text, nullable=False, default="{}")

    def get_section(self, section):
        return json.loads(self.data or "{}").get(section, {})

    def set_section(self, section, values):
        all_data = json.loads(self.data or "{}")
        all_data[section] = values
        self.data = json.dumps(all_data)