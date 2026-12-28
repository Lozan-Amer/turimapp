# AI-assisted (Claude), TUR-34. Needs human review.
from concurrent.futures import ThreadPoolExecutor

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.database import get_engine
from app.main import app

URL = "/businesses"
MY_URL = "/me/business"


@pytest.fixture
def old_owner(client, as_user):
    """An owner who signed up before TUR-34, in a database that had no table for businesses."""
    with get_engine().begin() as connection:
        connection.execute(text("DROP TABLE appointments, businesses"))
        connection.execute(
            text("INSERT INTO users (id, name, role) VALUES ('old', 'Old', 'owner')")
        )
    with TestClient(app):  # the new version of the server starts
        return as_user("old")


def names(client, headers):
    response = client.get(URL, headers=headers)
    assert response.status_code == 200
    return [business["name"] for business in response.json()]


def test_customer_sees_all_businesses_by_name(client, sign_up):
    noa = sign_up("noa", role="customer")
    assert names(client, noa) == []

    sign_up("saeed")
    sign_up("dana")
    assert names(client, noa) == ["The business of dana", "The business of saeed"]


def test_the_list_does_not_reveal_who_the_owner_is(client, sign_up):
    sign_up("dana")
    [business] = client.get(URL, headers=sign_up("noa", role="customer")).json()
    assert business == {"id": business["id"], "name": "The business of dana"}
    assert business["id"] != "dana"


def test_two_businesses_may_have_the_same_name(client, sign_up):
    for owner in (sign_up("dana"), sign_up("saeed")):
        assert client.put(MY_URL, json={"name": "המספרה"}, headers=owner).status_code == 200
    assert names(client, sign_up("noa", role="customer")) == ["המספרה", "המספרה"]


def test_old_owner_joins_the_list_after_giving_a_name(client, sign_up, old_owner):
    noa = sign_up("noa", role="customer")
    assert client.get("/me", headers=old_owner).json()["business_name"] is None
    assert names(client, noa) == []

    saved = client.put(MY_URL, json={"name": " המספרה "}, headers=old_owner)

    assert (saved.status_code, saved.json()["name"]) == (200, "המספרה")
    assert client.get("/me", headers=old_owner).json()["business_name"] == "המספרה"
    assert client.get(URL, headers=noa).json() == [saved.json()]


def test_old_owner_saves_many_times_at_once_and_has_one_business(client, sign_up, old_owner):
    with ThreadPoolExecutor() as threads:
        saves = list(
            threads.map(
                lambda number: client.put(MY_URL, json={"name": f"{number}"}, headers=old_owner),
                range(8),
            )
        )

    assert {save.status_code for save in saves} == {200}
    assert len(names(client, sign_up("noa", role="customer"))) == 1


def test_a_new_name_keeps_the_id_and_other_businesses(client, sign_up):
    dana, noa = sign_up("dana"), sign_up("noa", role="customer")
    sign_up("saeed")
    [before, _] = client.get(URL, headers=noa).json()

    renamed = client.put(MY_URL, json={"name": "A new name"}, headers=dana).json()

    assert renamed == {"id": before["id"], "name": "A new name"}
    assert names(client, noa) == ["A new name", "The business of saeed"]


def test_only_a_customer_sees_the_list(client, sign_up, as_user):
    assert client.get(URL).status_code == 401
    assert client.get(URL, headers=sign_up("dana")).status_code == 403
    assert client.get(URL, headers=as_user("no-profile")).status_code == 403


def test_only_an_owner_names_a_business(client, sign_up):
    body = {"name": "המספרה"}
    assert client.put(MY_URL, json=body).status_code == 401
    noa = sign_up("noa", role="customer")
    assert client.put(MY_URL, json=body, headers=noa).status_code == 403
    assert names(client, noa) == []


@pytest.mark.parametrize("body", [{"name": "  "}, {"name": "א" * 81}, {}])
def test_wrong_name_gets_422_and_changes_nothing(client, sign_up, body):
    dana = sign_up("dana")
    assert client.put(MY_URL, json=body, headers=dana).status_code == 422
    assert client.get("/me", headers=dana).json()["business_name"] == "The business of dana"
