# AI-assisted (Claude), TUR-13. Needs human review.
"""The tests use a real PostgreSQL and a fake Google key, so they need no secret and no Firebase."""

import os
import time
from datetime import datetime

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

# A separate database, because the tests delete its tables.
os.environ["DATABASE_URL"] = os.environ.get(
    "TEST_DATABASE_URL", "postgresql+psycopg://postgres:postgres@localhost:5432/turimapp_test"
)
os.environ["FIREBASE_PROJECT_ID"] = "test-project"
for name in ("BREVO_API_KEY", "MAIL_FROM"):  # no test may send a real email
    os.environ.pop(name, None)

from app.auth import get_google_keys
from app.database import Base, get_engine
from app.free_times import BUSINESS_TIME_ZONE, get_now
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


TUESDAY, SUNDAY = 2, 7


@pytest.fixture
def set_now(client):
    """Stop the clock of the business. 2026-12-29 is a Tuesday."""

    def stop(text):
        now = datetime.fromisoformat(text).replace(tzinfo=BUSINESS_TIME_ZONE)
        app.dependency_overrides[get_now] = lambda: now

    stop("2026-12-29T08:00")
    return stop


@pytest.fixture
def open_business(client, sign_up, set_now):
    """A business that works on Tuesday and Sunday, with one service of 45 minutes."""

    def create(owner_id="dana"):
        owner = sign_up(owner_id)
        week = [
            {"weekday": TUESDAY, "opens": "09:00", "closes": "10:00"},
            {"weekday": SUNDAY, "opens": "16:00", "closes": "17:00"},
        ]
        assert client.put("/me/working-hours", json=week, headers=owner).status_code == 200
        haircut = {"name": "תספורת", "duration_minutes": 45}
        service = client.post("/me/services", json=haircut, headers=owner).json()
        return owner, service

    return create


@pytest.fixture
def noa(sign_up):
    return sign_up("noa", role="customer")


@pytest.fixture
def services_url(client):
    """The address where a customer finds the services of a business."""

    def find(customer, owner_id="dana"):
        businesses = client.get("/businesses", headers=customer).json()
        [found] = [b["id"] for b in businesses if b["name"] == f"The business of {owner_id}"]
        return f"/businesses/{found}/services"

    return find


@pytest.fixture
def free_days(client, services_url):
    """The days that have free times, as a customer sees them."""

    def load(customer, service, owner_id="dana"):
        url = f"{services_url(customer, owner_id)}/{service['id']}/free-times"
        response = client.get(url, headers=customer)
        assert response.status_code == 200
        return {day["day"]: day["times"] for day in response.json() if day["times"]}

    return load
