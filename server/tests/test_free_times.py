# AI-assisted (Claude), TUR-16. Needs human review.
from datetime import UTC, datetime, time
from uuid import uuid4

import pytest

from app.free_times import BUSINESS_TIME_ZONE, find_free_times, get_now
from app.main import app


def at(text):
    return time.fromisoformat(text)


def ranges(*texts):
    """Turn "09:00-13:00" into a pair of times."""
    return [tuple(at(part) for part in text.split("-")) for text in texts]


def free(open_hours, taken, duration):
    return [f"{start:%H:%M}" for start in find_free_times(open_hours, taken, duration)]


# The calculation


def test_a_service_ends_by_closing_time():
    assert free(ranges("09:00-10:00"), [], 30) == ["09:00", "09:15", "09:30"]
    assert free(ranges("09:00-10:00"), [], 60) == ["09:00"]
    assert free(ranges("09:00-10:00"), [], 75) == []


def test_a_service_does_not_continue_into_a_break():
    assert free(ranges("09:00-10:00", "16:00-17:00"), [], 45) == [
        "09:00",
        "09:15",
        "16:00",
        "16:15",
    ]


def test_two_ranges_that_touch_are_one():
    assert free(ranges("09:00-10:00", "10:00-11:00"), [], 90) == ["09:00", "09:15", "09:30"]


def test_a_closed_day_has_no_free_times():
    assert free([], [], 15) == []


def test_an_appointment_takes_its_time_and_not_more():
    day = ranges("09:00-12:00")
    # One may end when the appointment starts, and another may start when it ends.
    assert free(day, ranges("10:00-11:00"), 60) == ["09:00", "11:00"]
    assert free(day, ranges("10:00-11:00"), 45) == ["09:00", "09:15", "11:00", "11:15"]


def test_a_gap_between_appointments_fits_only_a_short_service():
    day, taken = ranges("09:00-12:00"), ranges("09:00-10:00", "10:30-12:00")
    assert free(day, taken, 30) == ["10:00"]
    assert free(day, taken, 45) == []


def test_an_appointment_that_is_not_in_quarters_takes_every_quarter_it_touches():
    assert free(ranges("09:00-10:00"), ranges("09:20-09:35"), 15) == ["09:00", "09:45"]


def test_a_fully_booked_day_has_no_free_times():
    assert free(ranges("09:00-10:00"), ranges("09:00-10:00"), 15) == []


# The API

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


def services_url(client, customer, owner_id="dana"):
    businesses = client.get("/businesses", headers=customer).json()
    [found] = [b["id"] for b in businesses if b["name"] == f"The business of {owner_id}"]
    return f"/businesses/{found}/services"


def free_days(client, customer, service):
    """The days that have free times."""
    url = f"{services_url(client, customer)}/{service['id']}/free-times"
    response = client.get(url, headers=customer)
    assert response.status_code == 200
    return {day["day"]: day["times"] for day in response.json() if day["times"]}


def test_customer_sees_only_the_services_of_the_chosen_business(client, open_business, noa):
    _, haircut = open_business("dana")
    open_business("saeed")
    assert client.get(services_url(client, noa), headers=noa).json() == [haircut]


def test_customer_sees_two_weeks_of_free_times(client, open_business, noa):
    _, haircut = open_business()
    url = f"{services_url(client, noa)}/{haircut['id']}/free-times"

    days = client.get(url, headers=noa).json()

    assert len(days) == 14
    assert (days[0]["day"], days[-1]["day"]) == ("2026-12-29", "2027-01-11")
    assert days[1] == {"day": "2026-12-30", "times": []}
    assert free_days(client, noa, haircut) == {
        "2026-12-29": ["09:00", "09:15"],
        "2027-01-03": ["16:00", "16:15"],
        "2027-01-05": ["09:00", "09:15"],
        "2027-01-10": ["16:00", "16:15"],
    }


@pytest.mark.parametrize(
    ("now", "today"),
    [("09:00", ["09:00", "09:15"]), ("09:01", ["09:15"]), ("09:16", None)],
)
def test_times_that_passed_today_are_not_free(client, open_business, noa, set_now, now, today):
    _, haircut = open_business()
    set_now(f"2026-12-29T{now}")
    assert free_days(client, noa, haircut).get("2026-12-29") == today


def test_the_clock_is_in_israel_and_not_in_utc():
    now = get_now()
    assert now.utcoffset() == datetime.now(UTC).astimezone(BUSINESS_TIME_ZONE).utcoffset()
    assert now.utcoffset().total_seconds() in (2 * 3600, 3 * 3600)


def test_a_change_of_hours_or_duration_changes_the_free_times(client, open_business, noa):
    dana, haircut = open_business()
    longer = {"name": "תספורת", "duration_minutes": 60}
    client.put(f"/me/services/{haircut['id']}", json=longer, headers=dana)
    assert free_days(client, noa, haircut)["2026-12-29"] == ["09:00"]

    client.put("/me/working-hours", json=[], headers=dana)
    assert free_days(client, noa, haircut) == {}


def test_missing_business_or_service_gets_404(client, open_business, noa):
    dana, haircut = open_business("dana")
    _, other = open_business("saeed")
    url = services_url(client, noa)

    assert client.get(f"/businesses/{uuid4()}/services", headers=noa).status_code == 404
    for wrong in (uuid4(), other["id"]):
        assert client.get(f"{url}/{wrong}/free-times", headers=noa).status_code == 404

    client.delete(f"/me/services/{haircut['id']}", headers=dana)
    assert client.get(f"{url}/{haircut['id']}/free-times", headers=noa).status_code == 404


def test_only_a_customer_may_see_them(client, open_business, noa):
    dana, haircut = open_business()
    url = services_url(client, noa)
    for path in (url, f"{url}/{haircut['id']}/free-times"):
        assert client.get(path).status_code == 401
        assert client.get(path, headers=dana).status_code == 403
