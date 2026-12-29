# AI-assisted (Claude), TUR-35, TUR-21 and TUR-20. Needs human review.
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier, BrokenBarrierError
from uuid import uuid4

import pytest
from sqlalchemy import event

from app.database import Appointment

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
            "can_change": True,
            "can_move": True,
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


# Cancelling (TUR-21)


@pytest.fixture
def cancel(client):
    return lambda customer, id: client.delete(f"{URL}/{id}", headers=customer).status_code


def test_a_cancelled_appointment_is_gone_and_its_time_is_free(
    client, open_business, noa, book, mine, cancel, free_days
):
    dana, haircut = open_business()
    before = free_days(noa, haircut)
    booked = book(noa, haircut, TUESDAY, "09:00")
    book(noa, haircut, SUNDAY, "16:00")

    assert cancel(noa, booked["id"]) == 204

    assert [a["day"] for a in mine(noa)] == [SUNDAY]
    assert free_days(noa, haircut)[TUESDAY] == before[TUESDAY]
    assert client.get(f"{URL}/today", headers=dana).json()["appointments"] == []
    assert cancel(noa, booked["id"]) == 404


@pytest.mark.parametrize(
    ("starts", "now", "allowed"),
    [
        ("16:00", f"{SUNDAY}T09:59:59", True),
        ("16:00", f"{SUNDAY}T10:00", False),
        ("10:00", f"{SUNDAY}T09:59:59", True),
        ("10:00", f"{SUNDAY}T10:00", False),
        ("09:00", f"{SUNDAY}T08:59:59", True),
        ("09:00", f"{SUNDAY}T09:00", False),
        # Another day, at an hour that would decide otherwise on the day itself.
        ("09:00", "2027-01-02T23:00", True),
    ],
)
def test_until_when_a_customer_can_cancel(
    client, open_business, noa, book, mine, cancel, set_now, starts, now, allowed
):
    dana, haircut = open_business()
    week = [{"weekday": 7, "opens": "09:00", "closes": "17:00"}]
    assert client.put("/me/working-hours", json=week, headers=dana).status_code == 200
    booked = book(noa, haircut, SUNDAY, starts)

    set_now(now)
    assert [a["can_change"] for a in mine(noa)] == [allowed]
    assert cancel(noa, booked["id"]) == (204 if allowed else 409)
    assert len(mine(noa)) == (0 if allowed else 1)


def test_an_appointment_that_is_over_cannot_be_cancelled(open_business, noa, book, cancel, set_now):
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    set_now("2026-12-30T08:00")
    assert cancel(noa, booked["id"]) == 409


def test_only_the_customer_who_booked_can_cancel(
    client, open_business, noa, sign_up, book, mine, cancel
):
    dana, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    assert cancel({}, booked["id"]) == 401
    assert cancel(dana, booked["id"]) == 403
    assert cancel(sign_up("omer", role="customer"), booked["id"]) == 404
    assert cancel(noa, uuid4()) == 404
    assert len(mine(noa)) == 1


def test_an_appointment_of_a_deleted_service_can_be_cancelled(
    client, open_business, noa, book, mine, cancel
):
    dana, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    assert client.delete(f"/me/services/{haircut['id']}", headers=dana).status_code == 204
    assert cancel(noa, booked["id"]) == 204
    assert mine(noa) == []


def test_two_requests_that_cancel_together(open_business, noa, book, cancel):
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    with ThreadPoolExecutor() as pool:
        answers = [pool.submit(cancel, noa, booked["id"]) for _ in range(2)]
        assert sorted(answer.result() for answer in answers) == [204, 404]


# Moving (TUR-20)


@pytest.fixture
def move(client):
    def send(customer, id, day, starts):
        return client.put(f"{URL}/{id}", json={"day": day, "starts": starts}, headers=customer)

    return send


@pytest.fixture
def times_to_move_to(client):
    def load(customer, id):
        response = client.get(f"{URL}/{id}/free-times", headers=customer)
        assert response.status_code == 200
        return {day["day"]: day["times"] for day in response.json() if day["times"]}

    return load


def places(appointments):
    return [(a["id"], a["day"], a["starts"], a["ends"]) for a in appointments]


def test_a_moved_appointment_leaves_its_old_time_free(
    open_business, noa, sign_up, book, mine, move, free_days
):
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")

    answer = move(noa, booked["id"], SUNDAY, "16:15")

    assert answer.status_code == 200
    moved = {"id": booked["id"], "day": SUNDAY, "starts": "16:15", "ends": "17:00"}
    assert answer.json() == moved
    assert places(mine(noa)) == [(booked["id"], SUNDAY, "16:15", "17:00")]
    free = free_days(sign_up("omer", role="customer"), haircut)
    assert free[TUESDAY] == ["09:00", "09:15"]
    assert SUNDAY not in free


def test_an_appointment_can_move_by_a_quarter_of_an_hour(
    open_business, noa, book, mine, move, times_to_move_to
):
    """The new time overlaps the old one, and only this appointment is in the way."""
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    # Without 09:00, where it already is.
    assert times_to_move_to(noa, booked["id"])[TUESDAY] == ["09:15"]
    assert move(noa, booked["id"], TUESDAY, "09:15").status_code == 200
    assert places(mine(noa)) == [(booked["id"], TUESDAY, "09:15", "10:00")]


@pytest.mark.parametrize(
    ("day", "starts"),
    [
        (SUNDAY, "16:00"),  # omer is there
        (SUNDAY, "16:15"),  # overlaps omer
        (TUESDAY, "09:30"),  # ends after the business closes
        ("2026-12-30", "09:00"),  # a closed day
        ("2026-12-22", "09:00"),  # in the past
        ("2027-01-12", "09:00"),  # more than two weeks ahead
    ],
)
def test_after_a_refusal_the_appointment_stays_where_it_was(
    open_business, noa, sign_up, book, mine, move, times_to_move_to, day, starts
):
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    book(sign_up("omer", role="customer"), haircut, SUNDAY, "16:00")
    before = mine(noa)

    assert starts not in times_to_move_to(noa, booked["id"]).get(day, [])
    assert move(noa, booked["id"], day, starts).status_code == 409
    assert mine(noa) == before


@pytest.mark.parametrize(
    ("now", "allowed"), [(f"{SUNDAY}T09:59:59", True), (f"{SUNDAY}T10:00", False)]
)
def test_until_when_a_customer_can_move(
    client, open_business, noa, book, mine, move, set_now, now, allowed
):
    """The same rule as cancelling. Its other cases are tested there."""
    _, haircut = open_business()
    booked = book(noa, haircut, SUNDAY, "16:00")
    set_now(now)
    assert [a["can_move"] for a in mine(noa)] == [allowed]
    times = client.get(f"{URL}/{booked['id']}/free-times", headers=noa)
    assert times.status_code == (200 if allowed else 403)
    assert move(noa, booked["id"], SUNDAY, "16:15").status_code == (200 if allowed else 403)
    assert [a["starts"] for a in mine(noa)] == ["16:15" if allowed else "16:00"]


def test_an_appointment_of_a_deleted_service_cannot_move_but_can_be_cancelled(
    client, open_business, noa, book, mine, move
):
    dana, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    assert client.delete(f"/me/services/{haircut['id']}", headers=dana).status_code == 204

    [appointment] = mine(noa)
    assert (appointment["can_change"], appointment["can_move"]) == (True, False)
    assert client.get(f"{URL}/{booked['id']}/free-times", headers=noa).status_code == 403
    assert move(noa, booked["id"], SUNDAY, "16:00").status_code == 403
    assert mine(noa) == [appointment]


def test_a_moved_appointment_gets_the_present_duration_of_the_service(
    client, open_business, noa, book, mine, move, times_to_move_to
):
    dana, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    longer = {"name": "תספורת", "duration_minutes": 60}
    url = f"/me/services/{haircut['id']}"
    assert client.put(url, json=longer, headers=dana).status_code == 200

    assert times_to_move_to(noa, booked["id"])[SUNDAY] == ["16:00"]
    assert move(noa, booked["id"], SUNDAY, "16:00").status_code == 200
    assert places(mine(noa)) == [(booked["id"], SUNDAY, "16:00", "17:00")]


def test_only_the_customer_who_booked_can_move(client, open_business, noa, sign_up, book, move):
    dana, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    omer = sign_up("omer", role="customer")
    for person, id, status in [
        ({}, booked["id"], 401),
        (dana, booked["id"], 403),
        (omer, booked["id"], 404),
        (noa, uuid4(), 404),
    ]:
        assert client.get(f"{URL}/{id}/free-times", headers=person).status_code == status
        assert move(person, id, SUNDAY, "16:00").status_code == status


@pytest.fixture
def same_moment():
    """Hold every change that passed the check until a second one also passed it.

    Like in test_appointments.py: without protection both always get here together.
    """
    both_passed = Barrier(2)

    def wait(*_):
        try:
            both_passed.wait(timeout=1)
        except BrokenBarrierError:
            pass

    for change in ("before_insert", "before_update"):
        event.listen(Appointment, change, wait)
    yield both_passed
    for change in ("before_insert", "before_update"):
        event.remove(Appointment, change, wait)


def test_a_move_and_a_booking_of_the_same_time_together(
    client, open_business, noa, sign_up, book, mine, move, services_url, same_moment
):
    _, haircut = open_business()
    omer = sign_up("omer", role="customer")
    booked = book(noa, haircut, TUESDAY, "09:00")  # waits a second alone, and breaks the barrier
    same_moment.reset()
    url = f"{services_url(omer)}/{haircut['id']}/appointments"
    wanted = {"day": SUNDAY, "starts": "16:00"}
    with ThreadPoolExecutor() as pool:
        moving = pool.submit(move, noa, booked["id"], SUNDAY, "16:15")
        booking = pool.submit(client.post, url, json=wanted, headers=omer)
        statuses = (moving.result().status_code, booking.result().status_code)

    assert statuses in [(200, 409), (409, 201)]
    [appointment] = mine(noa)
    assert appointment["day"] == (SUNDAY if statuses[0] == 200 else TUESDAY)


def test_a_move_and_a_cancellation_together(open_business, noa, book, mine, move, cancel):
    """Whoever is first, the appointment is gone and nothing fails in the middle."""
    _, haircut = open_business()
    booked = book(noa, haircut, TUESDAY, "09:00")
    with ThreadPoolExecutor() as pool:
        moving = pool.submit(move, noa, booked["id"], SUNDAY, "16:00")
        cancelling = pool.submit(cancel, noa, booked["id"])
        assert moving.result().status_code in (200, 404)
        assert cancelling.result() == 204
    assert mine(noa) == []
