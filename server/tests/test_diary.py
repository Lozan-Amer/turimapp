# AI-assisted (Claude), TUR-19 and TUR-36. Needs human review.
import pytest

URL = "/me/appointments/today"
DAYS_URL = "/me/appointments/days"

# The clock of these tests stops on Tuesday 2026-12-29 at 08:00. The business is open that day
# from 09:00 to 10:00, and on Sunday from 16:00 to 17:00.
TUESDAY, SUNDAY = "2026-12-29", "2027-01-03"


@pytest.fixture
def book(client, services_url):
    def send(customer, service, day, starts, owner_id="dana"):
        url = f"{services_url(customer, owner_id)}/{service['id']}/appointments"
        response = client.post(url, json={"day": day, "starts": starts}, headers=customer)
        assert response.status_code == 201

    return send


@pytest.fixture
def add_beard(client):
    """A second service, of 15 minutes."""

    def add(owner):
        beard = {"name": "זקן", "duration_minutes": 15}
        return client.post("/me/services", json=beard, headers=owner).json()

    return add


@pytest.fixture
def diary(client):
    def load(owner):
        response = client.get(URL, headers=owner)
        assert response.status_code == 200
        return response.json()

    return load


def summary(day):
    return [(a["starts"], a["service_name"], a["customer_name"]) for a in day["appointments"]]


def test_owner_sees_todays_appointments_by_time(
    open_business, noa, sign_up, book, add_beard, diary
):
    dana, haircut = open_business()
    beard = add_beard(dana)
    omer = sign_up("omer", role="customer")
    book(noa, haircut, TUESDAY, "09:15")
    book(omer, beard, TUESDAY, "09:00")

    today = diary(dana)

    assert today["day"] == TUESDAY
    assert summary(today) == [("09:00", "זקן", "omer"), ("09:15", "תספורת", "noa")]
    last = today["appointments"][1]
    # The Firebase id of the customer stays inside the server.
    assert last == {
        "id": last["id"],
        "starts": "09:15",
        "ends": "10:00",
        "service_name": "תספורת",
        "customer_name": "noa",
    }


def test_a_day_without_appointments_is_empty(open_business, diary):
    dana, _ = open_business()
    assert diary(dana) == {"day": TUESDAY, "appointments": []}


def test_only_the_appointments_of_the_present_day_appear(open_business, noa, book, diary, set_now):
    dana, haircut = open_business()
    book(noa, haircut, TUESDAY, "09:00")
    book(noa, haircut, SUNDAY, "16:00")

    set_now(f"{TUESDAY}T23:59")  # an appointment that ended stays until the end of the day
    assert summary(diary(dana)) == [("09:00", "תספורת", "noa")]
    set_now("2026-12-30T00:00")
    assert diary(dana) == {"day": "2026-12-30", "appointments": []}
    set_now(f"{SUNDAY}T08:00")
    assert summary(diary(dana)) == [("16:00", "תספורת", "noa")]


def test_an_owner_sees_only_their_own_business(open_business, noa, book, diary):
    dana, _ = open_business("dana")
    saeed, other = open_business("saeed")
    book(noa, other, TUESDAY, "09:00", owner_id="saeed")

    assert diary(dana)["appointments"] == []
    assert len(diary(saeed)["appointments"]) == 1


def test_an_appointment_of_a_deleted_service_stays_with_its_name(
    client, open_business, noa, book, diary
):
    dana, haircut = open_business()
    book(noa, haircut, TUESDAY, "09:00")
    assert client.delete(f"/me/services/{haircut['id']}", headers=dana).status_code == 204
    assert summary(diary(dana)) == [("09:00", "תספורת", "noa")]


def test_a_new_duration_does_not_change_the_end(client, open_business, noa, book, diary):
    dana, haircut = open_business()
    book(noa, haircut, TUESDAY, "09:00")
    longer = {"name": "תספורת", "duration_minutes": 60}
    client.put(f"/me/services/{haircut['id']}", json=longer, headers=dana)
    assert diary(dana)["appointments"][0]["ends"] == "09:45"


@pytest.mark.parametrize("url", [URL, DAYS_URL])
def test_only_a_signed_in_owner_has_a_diary(client, noa, url):
    assert client.get(url).status_code == 401
    assert client.get(url, headers=noa).status_code == 403


@pytest.fixture
def busy_days(client):
    """The days of the diary that have appointments."""

    def load(owner):
        response = client.get(DAYS_URL, headers=owner)
        assert response.status_code == 200
        return {day["day"]: summary(day) for day in response.json() if day["appointments"]}

    return load


def test_every_appointment_is_on_its_own_day(
    client, open_business, noa, sign_up, book, add_beard, busy_days
):
    dana, haircut = open_business()
    beard = add_beard(dana)
    omer = sign_up("omer", role="customer")
    book(noa, haircut, SUNDAY, "16:15")
    book(omer, beard, SUNDAY, "16:00")
    book(omer, haircut, TUESDAY, "09:00")

    assert busy_days(dana) == {
        TUESDAY: [("09:00", "תספורת", "omer")],
        SUNDAY: [("16:00", "זקן", "omer"), ("16:15", "תספורת", "noa")],
    }
    days = [day["day"] for day in client.get(DAYS_URL, headers=dana).json()]
    assert len(days) == 14
    assert days == sorted(days)
    assert days[0] == TUESDAY


def test_the_last_day_that_can_be_booked_is_in_the_diary(open_business, noa, book, busy_days):
    dana, haircut = open_business()
    book(noa, haircut, "2027-01-10", "16:00")  # the last Sunday that is open for booking
    assert list(busy_days(dana)) == ["2027-01-10"]


def test_past_days_leave_the_diary(open_business, noa, book, busy_days, set_now):
    dana, haircut = open_business()
    book(noa, haircut, TUESDAY, "09:00")
    book(noa, haircut, SUNDAY, "16:00")
    set_now(f"{TUESDAY}T23:59")
    assert list(busy_days(dana)) == [TUESDAY, SUNDAY]
    set_now("2026-12-30T00:00")
    assert list(busy_days(dana)) == [SUNDAY]


def test_the_days_of_another_business_stay_private(open_business, noa, book, busy_days):
    dana, _ = open_business("dana")
    saeed, other = open_business("saeed")
    book(noa, other, SUNDAY, "16:00", owner_id="saeed")
    assert busy_days(dana) == {}
    assert list(busy_days(saeed)) == [SUNDAY]
