from flask import Flask, app, jsonify   
from flask_jwt_extended import JWTManager
from app.extensions import db, limiter


def _add_missing_columns():
    """create_all() does not change a table that already exists, so new
    columns are added here. Safe to run on every start."""
    from sqlalchemy import inspect, text

    wanted = {
        "reminders": [
            ("kind", "VARCHAR(20) DEFAULT 'tablet'"),
            ("dose_date", "VARCHAR(10)"),
            ("note", "TEXT"),
            ("slot", "VARCHAR(10)"),
        ],
    }
    inspector = inspect(db.engine)
    for table, columns in wanted.items():
        have = {c["name"] for c in inspector.get_columns(table)}
        for name, ddl in columns:
            if name not in have:
                db.session.execute(text(f"ALTER TABLE {table} ADD COLUMN {name} {ddl}"))
    db.session.commit()


def create_app():
    app = Flask(__name__)
    app.config.from_object("config.Config")

    db.init_app(app)
    JWTManager(app)
    limiter.init_app(app)

    @app.errorhandler(429)
    def too_many_requests(e):
        return jsonify({
            "status": "error",
            "message": "Too many attempts. Please wait a few minutes and try again.",
        }), 429

    with app.app_context():
        from app import models  # noqa: F401  (registers models with SQLAlchemy)
        db.create_all()
        _add_missing_columns()

    from app.routes.main import main_bp
    from app.routes.auth import auth_bp
    from app.routes.symptom import symptom_bp
    from app.routes.vitals import vitals_bp
    from app.routes.reminders import reminders_bp
    from app.routes.hydration import hydration_bp
    from app.routes.records import records_bp
    from app.routes.prescription_routes import prescription_bp
    from app.routes.settings import settings_bp
    from app.routes.notifications import notifications_bp
    from app.routes.drug_safety_routes import drug_safety_bp
    from app.routes.chatbot_routes import chatbot_bp
    from app.routes.translate import translate_bp
    from app.routes.appointments import appointments_bp
    from app.routes.emergency_contacts import emergency_bp
    from app.routes.meals import meals_bp

    app.register_blueprint(meals_bp)
    app.register_blueprint(emergency_bp)
    app.register_blueprint(appointments_bp)
    app.register_blueprint(translate_bp)
    app.register_blueprint(notifications_bp)
    app.register_blueprint(settings_bp)
    app.register_blueprint(main_bp)
    app.register_blueprint(auth_bp)
    app.register_blueprint(symptom_bp)
    app.register_blueprint(vitals_bp)
    app.register_blueprint(reminders_bp)
    app.register_blueprint(hydration_bp)
    app.register_blueprint(records_bp)
    app.register_blueprint(prescription_bp)
    app.register_blueprint(drug_safety_bp)
    app.register_blueprint(chatbot_bp)

    return app