# AI-assisted (Claude), TUR-35. Needs human review.
import pytest

URL = "/me/appointments"

# The clock of these tests stops on Tuesday 2026-12-29 at 08:00. The business is open that day
# from 09:00 to 10:00, and on Sunday from 16:00 to 17:00. Its service takes 45 minutes.
TUESDAY, SUNDAY = "2026-12-29", "2027-01-03"


@pytest.fixture
def book(client, services_url):
    def send(customer, service, day, starts, owner_id="dana"):
        url = f"{services_url(customer, owner_id)}/{service['id']}/appointments"
        response = client.post(url, json={"day": day, "starts": starts}, headers=customer)
        assert response.status_code == 201
        return response.json()

    return send


@pytest.fixture
def mine(client):
    def load(customer):
        response = client.get(URL, headers=customer)
        assert response.status_code == 200
        return response.json()

    return load


def times(appointments):
    return [(a["day"], a["starts"], a["business"]["name"]) for a in appointments]


def test_an_appointment_has_everything_needed_to_show_and_manage_it(
    client, open_business, noa, book, mine
):
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:15")
    [business] = client.get("/businesses", headers=noa).json()

    assert mine(noa) == [
        {
            "id": booked["id"],
            "day": TUESDAY,
            "starts": "09:15",
            "ends": "10:00",
            "business": business,
            "service": {"id": haircut["id"], "name": "תספורת"},
        }
    ]


def test_the_nearest_appointment_of_all_businesses_is_first(open_business, noa, book, mine):
    _, haircut = open_business("dana")
    _, other = open_business("saeed")
    book(noa, haircut, SUNDAY, "16:00")
    book(noa, other, TUESDAY, "09:15", owner_id="saeed")
    book(noa, haircut, TUESDAY, "09:00")

    assert times(mine(noa)) == [
        (TUESDAY, "09:00", "The business of dana"),
        (TUESDAY, "09:15", "The business of saeed"),
        (SUNDAY, "16:00", "The business of dana"),
    ]


def test_an_appointment_leaves_the_list_when_it_ends(open_business, noa, book, mine, set_now):
    _, haircut = open_business()
    book(noa, haircut, TUESDAY, "09:00")
    book(noa, haircut, SUNDAY, "16:00")

    set_now(f"{TUESDAY}T09:44")  # it already started, and the customer is there now
    assert [a["day"] for a in mine(noa)] == [TUESDAY, SUNDAY]
    set_now(f"{TUESDAY}T09:45")
    assert [a["day"] for a in mine(noa)] == [SUNDAY]
    # The next day, early in the morning: only the date says that Tuesday's appointment is over.
    set_now("2026-12-30T00:00")
    assert [a["day"] for a in mine(noa)] == [SUNDAY]


def test_a_customer_sees_only_their_own_appointments(open_business, noa, sign_up, book, mine):
    _, haircut = open_business()
    omer = sign_up("omer", role="customer")
    book(noa, haircut, TUESDAY, "09:00")
    assert mine(omer) == []


def test_an_appointment_of_a_deleted_service_stays_with_its_name(
    client, open_business, noa, book, mine
):
    dana, haircut = open_business()
    book(noa, haircut, TUESDAY, "09:00")
    assert client.delete(f"/me/services/{haircut['id']}", headers=dana).status_code == 204
    assert [a["service"]["name"] for a in mine(noa)] == ["תספורת"]


def test_only_a_signed_in_customer_has_this_list(client, sign_up):
    assert client.get(URL).status_code == 401
    assert client.get(URL, headers=sign_up("dana")).status_code == 403
