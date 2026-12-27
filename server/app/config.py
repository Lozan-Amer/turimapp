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


def cors_origins() -> list[str]:
    """The addresses of the client that browsers may call this server from."""
    origins = os.environ.get("CORS_ORIGINS", "http://localhost:8080")
    return [origin.strip() for origin in origins.split(",") if origin.strip()]
