# AI-assisted (Claude), TUR-13. Needs human review.
"""Settings that differ between computers. They come from environment variables, never from code."""

import os


def _required(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise RuntimeError(f"{name} is not set. Copy .env.example to .env and fill it in.")
    return value


def firebase_project_id() -> str:
    return _required("FIREBASE_PROJECT_ID")


def database_url() -> str:
    return _required("DATABASE_URL")


def brevo_api_key() -> str:
    """The key of the email service. Without it, or without MAIL_FROM, no email is sent."""
    return os.environ.get("BREVO_API_KEY", "").strip()


def mail_from() -> str:
    """The address that emails come from. It has to be a verified sender in Brevo."""
    return os.environ.get("MAIL_FROM", "").strip()


def cors_origins() -> list[str]:
    """The addresses of the client that browsers may call this server from."""
    origins = os.environ.get("CORS_ORIGINS", "http://localhost:8080")
    return [origin.strip() for origin in origins.split(",") if origin.strip()]
