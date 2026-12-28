# AI-assisted (Claude), TUR-13. Needs human review.
"""The tests use a real PostgreSQL and a fake Google key, so they need no secret and no Firebase."""

import os
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

# A separate database, because the tests delete its tables.
os.environ["DATABASE_URL"] = os.environ.get(
    "TEST_DATABASE_URL", "postgresql+psycopg://postgres:postgres@localhost:5432/turimapp_test"
)
os.environ["FIREBASE_PROJECT_ID"] = "test-project"

from app.auth import get_google_keys
from app.database import Base, get_engine
from app.main import app

GOOGLE_KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)


class FakeGoogleKeys:
    def get_signing_key_from_jwt(self, token):
        jwt.get_unverified_header(token)  # like the real one, fails when it is not a token
        return GOOGLE_KEY.public_key()


@pytest.fixture
def make_token():
    """Build a token like Firebase does. Pass a claim to change it, or None to drop it."""

    def make(user_id="user-1", key=GOOGLE_KEY, **changes):
        now = int(time.time())
        claims = {
            "sub": user_id,
            "aud": "test-project",
            "iss": "https://securetoken.google.com/test-project",
            "iat": now,
            "exp": now + 3600,
        } | changes
        claims = {name: value for name, value in claims.items() if value is not None}
        return jwt.encode(claims, key, algorithm="RS256", headers={"kid": "test-key"})

    return make


@pytest.fixture
def as_user(make_token):
    """The headers of a signed-in user."""
    return lambda user_id="user-1": {"Authorization": f"Bearer {make_token(user_id)}"}


@pytest.fixture
def client():
    Base.metadata.drop_all(get_engine())
    app.dependency_overrides[get_google_keys] = FakeGoogleKeys
    with TestClient(app) as test_client:  # startup creates the tables
        yield test_client
    app.dependency_overrides.clear()


@pytest.fixture
def sign_up(client, as_user):
    """Create a profile and return the headers of its user."""

    def create(user_id="dana", role="owner"):
        headers = as_user(user_id)
        profile = {"name": user_id, "role": role}
        if role == "owner":
            profile["business_name"] = f"The business of {user_id}"
        assert client.post("/me", json=profile, headers=headers).status_code == 201
        return headers

    return create
