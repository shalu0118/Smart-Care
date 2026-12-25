import os
import smtplib
from email.message import EmailMessage


def send_email(to_address, subject, body):
    """Send a plain text email from the Smart Care Gmail account (settings come from .env)."""
    username = os.environ.get("MAIL_USERNAME")
    password = (os.environ.get("MAIL_PASSWORD") or "").replace(" ", "")
    if not username or not password:
        raise RuntimeError("MAIL_USERNAME or MAIL_PASSWORD is missing in .env")

    message = EmailMessage()
    message["From"] = f"Smart Care <{username}>"
    message["To"] = to_address
    message["Subject"] = subject
    message.set_content(body)

    with smtplib.SMTP_SSL("smtp.gmail.com", 465, timeout=15) as server:
        server.login(username, password)
        server.send_message(message)