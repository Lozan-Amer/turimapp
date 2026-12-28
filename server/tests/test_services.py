# AI-assisted (Claude), TUR-15. Needs human review.
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest

URL = "/me/services"
HAIRCUT = {"name": "תספורת", "duration_minutes": 45}
COLOR = {"name": "צבע", "duration_minutes": 120}


@pytest.fixture
def add(client):
    """Add a service and return it as the server saved it, with its id."""

    def create(headers, service=HAIRCUT):
        response = client.post(URL, json=service, headers=headers)
        assert response.status_code == 201
        return response.json()

    return create


def test_new_owner_has_no_services(client, sign_up):
    response = client.get(URL, headers=sign_up())
    assert (response.status_code, response.json()) == (200, [])


def test_owner_adds_services_and_sees_them_by_name(client, sign_up, add):
    dana = sign_up()
    haircut, color = add(dana), add(dana, COLOR)

    assert haircut == HAIRCUT | {"id": haircut["id"]}
    assert client.get(URL, headers=dana).json() == [color, haircut]


def test_owner_changes_a_service_and_its_id_stays(client, sign_up, add):
    dana = sign_up()
    haircut = add(dana)
    changed = {"name": "תספורת וזקן", "duration_minutes": 60}

    response = client.put(f"{URL}/{haircut['id']}", json=changed, headers=dana)

    assert (response.status_code, response.json()) == (200, changed | {"id": haircut["id"]})
    assert client.get(URL, headers=dana).json() == [response.json()]


def test_changing_only_the_duration_keeps_the_name(client, sign_up, add):
    dana = sign_up()
    haircut = add(dana)
    longer = HAIRCUT | {"duration_minutes": 60}
    assert client.put(f"{URL}/{haircut['id']}", json=longer, headers=dana).status_code == 200


def test_owner_deletes_a_service(client, sign_up, add):
    dana = sign_up()
    haircut, color = add(dana), add(dana, COLOR)

    assert client.delete(f"{URL}/{haircut['id']}", headers=dana).status_code == 204

    assert client.get(URL, headers=dana).json() == [color]
    assert client.delete(f"{URL}/{haircut['id']}", headers=dana).status_code == 404


def test_a_name_is_used_once_in_a_business(client, sign_up, add):
    dana, saeed = sign_up("dana"), sign_up("saeed")
    haircut, color = add(dana), add(dana, COLOR)

    same_name = {"name": " תספורת ", "duration_minutes": 30}
    assert client.post(URL, json=same_name, headers=dana).status_code == 409
    assert client.put(f"{URL}/{color['id']}", json=same_name, headers=dana).status_code == 409
    assert client.get(URL, headers=dana).json() == [color, haircut]

    add(saeed)  # another business may use the same name


def test_the_same_service_sent_many_times_at_once_is_saved_once(client, sign_up):
    dana = sign_up()
    with ThreadPoolExecutor() as threads:
        answers = list(
            threads.map(lambda _: client.post(URL, json=HAIRCUT, headers=dana), range(8))
        )

    assert sorted(answer.status_code for answer in answers) == [201] + [409] * 7
    assert len(client.get(URL, headers=dana).json()) == 1


def test_owners_do_not_see_or_change_each_other(client, sign_up, add):
    dana, saeed = sign_up("dana"), sign_up("saeed")
    haircut = add(dana)
    url = f"{URL}/{haircut['id']}"

    assert client.get(URL, headers=saeed).json() == []
    assert client.put(url, json=COLOR, headers=saeed).status_code == 404
    assert client.delete(url, headers=saeed).status_code == 404
    assert client.get(URL, headers=dana).json() == [haircut]


@pytest.mark.parametrize(
    ("method", "path"),
    [("GET", URL), ("POST", URL), ("PUT", f"{URL}/{uuid4()}"), ("DELETE", f"{URL}/{uuid4()}")],
)
def test_only_a_signed_in_owner_may_use_it(client, sign_up, method, path):
    body = HAIRCUT if method in ("POST", "PUT") else None
    noa = sign_up("noa", role="customer")

    assert client.request(method, path, json=body).status_code == 401
    assert client.request(method, path, json=body, headers=noa).status_code == 403


@pytest.mark.parametrize(
    "service",
    [
        HAIRCUT | {"name": "   "},
        HAIRCUT | {"name": "א" * 81},
        HAIRCUT | {"duration_minutes": 0},
        HAIRCUT | {"duration_minutes": -15},
        HAIRCUT | {"duration_minutes": 20},
        HAIRCUT | {"duration_minutes": 495},
        {"name": "תספורת"},
    ],
    ids=["empty name", "long name", "zero", "negative", "not a quarter", "too long", "no duration"],
)
def test_wrong_details_get_422_and_change_nothing(client, sign_up, add, service):
    dana = sign_up()
    color = add(dana, COLOR)

    assert client.post(URL, json=service, headers=dana).status_code == 422
    assert client.put(f"{URL}/{color['id']}", json=service, headers=dana).status_code == 422
    assert client.get(URL, headers=dana).json() == [color]
