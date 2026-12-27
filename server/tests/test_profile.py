# AI-assisted (Claude), TUR-13. Needs human review.
import pytest

from app import config


def test_health_needs_no_sign_in(client):
    response = client.get("/health")
    assert (response.status_code, response.json()) == (200, {"status": "ok"})


@pytest.mark.parametrize("role", ["owner", "customer"])
def test_new_user_creates_a_profile_and_sees_it(client, as_user, role):
    assert client.get("/me", headers=as_user()).status_code == 404

    created = client.post("/me", json={"name": "  Dana ", "role": role}, headers=as_user())

    assert created.status_code == 201
    assert client.get("/me", headers=as_user()).json() == {"name": "Dana", "role": role}


def test_every_user_sees_only_their_own_profile(client, as_user):
    client.post("/me", json={"name": "Dana", "role": "owner"}, headers=as_user("dana"))
    client.post("/me", json={"name": "Noa", "role": "customer"}, headers=as_user("noa"))

    assert client.get("/me", headers=as_user("dana")).json()["name"] == "Dana"
    assert client.get("/me", headers=as_user("noa")).json()["name"] == "Noa"


def test_a_customer_cannot_become_an_owner(client, as_user):
    client.post("/me", json={"name": "Noa", "role": "customer"}, headers=as_user())

    again = client.post("/me", json={"name": "Noa", "role": "owner"}, headers=as_user())

    assert again.status_code == 409
    assert client.get("/me", headers=as_user()).json()["role"] == "customer"


@pytest.mark.parametrize(
    "profile",
    [
        {"name": "   ", "role": "owner"},
        {"name": "x" * 81, "role": "owner"},
        {"name": "Dana", "role": "admin"},
        {"name": "Dana"},
    ],
    ids=["empty name", "long name", "unknown role", "no role"],
)
def test_wrong_input_gets_422(client, as_user, profile):
    assert client.post("/me", json=profile, headers=as_user()).status_code == 422


def test_browser_may_call_only_from_our_client(client):
    def allowed_origin(origin):
        headers = {"Origin": origin, "Access-Control-Request-Method": "GET"}
        return client.options("/me", headers=headers).headers.get("access-control-allow-origin")

    assert allowed_origin("http://localhost:8080") == "http://localhost:8080"
    assert allowed_origin("https://evil.example") is None


def test_missing_setting_has_a_clear_error(monkeypatch):
    monkeypatch.delenv("FIREBASE_PROJECT_ID")
    with pytest.raises(RuntimeError, match="FIREBASE_PROJECT_ID is not set"):
        config.firebase_project_id()
