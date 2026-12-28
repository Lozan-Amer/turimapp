# AI-assisted (Claude), TUR-13. Needs human review.
import pytest

from app import config


def test_health_needs_no_sign_in(client):
    response = client.get("/health")
    assert (response.status_code, response.json()) == (200, {"status": "ok"})


@pytest.mark.parametrize(
    ("role", "business_name"), [("owner", "המספרה של דנה"), ("customer", None)]
)
def test_new_user_creates_a_profile_and_sees_it(client, as_user, role, business_name):
    assert client.get("/me", headers=as_user()).status_code == 404

    profile = {"name": "Dana", "role": role, "business_name": business_name}
    created = client.post("/me", json=profile | {"name": "  Dana "}, headers=as_user())

    assert (created.status_code, created.json()) == (201, profile)
    assert client.get("/me", headers=as_user()).json() == profile


def test_every_user_sees_only_their_own_profile(client, sign_up):
    dana, noa = sign_up("dana"), sign_up("noa", role="customer")

    assert client.get("/me", headers=dana).json()["name"] == "dana"
    assert client.get("/me", headers=noa).json()["name"] == "noa"


def test_a_customer_cannot_become_an_owner(client, as_user):
    client.post("/me", json={"name": "Noa", "role": "customer"}, headers=as_user())

    owner = {"name": "Noa", "role": "owner", "business_name": "Noa's"}
    again = client.post("/me", json=owner, headers=as_user())

    assert again.status_code == 409
    assert client.get("/me", headers=as_user()).json()["role"] == "customer"


@pytest.mark.parametrize(
    "profile",
    [
        {"name": "   ", "role": "customer"},
        {"name": "x" * 81, "role": "customer"},
        {"name": "Dana", "role": "admin"},
        {"name": "Dana"},
        {"name": "Dana", "role": "owner"},
        {"name": "Dana", "role": "owner", "business_name": "  "},
        {"name": "Dana", "role": "owner", "business_name": "x" * 81},
        {"name": "Dana", "role": "customer", "business_name": "Dana's"},
    ],
    ids=[
        "empty name",
        "long name",
        "unknown role",
        "no role",
        "owner without a business",
        "empty business name",
        "long business name",
        "customer with a business",
    ],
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
