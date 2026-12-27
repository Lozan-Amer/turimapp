# AI-assisted (Claude), TUR-13. Needs human review.
import time
from typing import Annotated

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi import Depends, FastAPI
from fastapi.testclient import TestClient

from app.auth import get_google_keys, require_role
from app.database import Role, User
from app.main import app


def test_request_without_a_token_gets_401(client):
    assert client.get("/me").status_code == 401
    assert client.post("/me", json={"name": "Dana", "role": "owner"}).status_code == 401


@pytest.mark.parametrize(
    "changes",
    [
        {"exp": int(time.time()) - 60},
        {"aud": "another-project"},
        {"iss": "https://securetoken.google.com/another-project"},
        {"user_id": ""},
        {"user_id": None},
        {"exp": None},
        {"key": rsa.generate_private_key(public_exponent=65537, key_size=2048)},
    ],
    ids=[
        "expired",
        "wrong project",
        "wrong issuer",
        "empty user",
        "no user",
        "no expiry",
        "forged",
    ],
)
def test_bad_token_gets_401(client, make_token, changes):
    headers = {"Authorization": f"Bearer {make_token(**changes)}"}
    assert client.get("/me", headers=headers).status_code == 401


def test_unsigned_token_gets_401(client):
    claims = {
        "sub": "user-1",
        "aud": "test-project",
        "iss": "https://securetoken.google.com/test-project",
        "iat": int(time.time()),
        "exp": int(time.time()) + 3600,
    }
    token = jwt.encode(claims, None, algorithm="none")
    response = client.get("/me", headers={"Authorization": f"Bearer {token}"})
    assert response.status_code == 401


def test_text_that_is_not_a_token_gets_401(client):
    response = client.get("/me", headers={"Authorization": "Bearer hello"})
    assert response.status_code == 401


def test_when_google_is_unreachable_the_answer_is_503(client, as_user):
    class Unreachable:
        def get_signing_key_from_jwt(self, token):
            raise jwt.PyJWKClientConnectionError("no network")

    app.dependency_overrides[get_google_keys] = Unreachable
    assert client.get("/me", headers=as_user()).status_code == 503


@pytest.fixture
def owners_only(client):
    """A small app with one endpoint for owners. The real ones arrive with TUR-14 and TUR-15."""
    small_app = FastAPI()
    small_app.dependency_overrides = app.dependency_overrides

    @small_app.get("/owners-only")
    def owners_only_endpoint(owner: Annotated[User, Depends(require_role(Role.OWNER))]):
        return {"name": owner.name}

    return TestClient(small_app)


def test_owner_may_use_an_owner_endpoint(client, owners_only, as_user):
    client.post("/me", json={"name": "Dana", "role": "owner"}, headers=as_user())
    response = owners_only.get("/owners-only", headers=as_user())
    assert (response.status_code, response.json()) == (200, {"name": "Dana"})


def test_customer_gets_403_from_an_owner_endpoint(client, owners_only, as_user):
    client.post("/me", json={"name": "Noa", "role": "customer"}, headers=as_user())
    assert owners_only.get("/owners-only", headers=as_user()).status_code == 403


def test_account_without_a_profile_gets_403_from_an_owner_endpoint(owners_only, as_user):
    assert owners_only.get("/owners-only", headers=as_user()).status_code == 403


def test_owner_endpoint_without_a_token_gets_401(owners_only):
    assert owners_only.get("/owners-only").status_code == 401
