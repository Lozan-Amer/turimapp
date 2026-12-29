# AI-assisted (Claude), TUR-17 and TUR-18. Needs human review.
from concurrent.futures import ThreadPoolExecutor
from datetime import time
from threading import Barrier, BrokenBarrierError
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import event, inspect, select, text

from app.database import Appointment, Session, get_engine
from app.main import app

# The clock of these tests stops on Tuesday 2026-12-29 at 08:00. The business is open that day
# from 09:00 to 10:00, and its service takes 45 minutes.
TUESDAY = "2026-12-29"
FIRST = {"day": TUESDAY, "starts": "09:00"}


@pytest.fixture
def book(client, services_url):
    def send(headers, service, wanted=FIRST, *, customer=None, owner_id="dana"):
        url = f"{services_url(customer or headers, owner_id)}/{service['id']}/appointments"
        return client.post(url, json=wanted, headers=headers)

    return send


def saved():
    with Session(get_engine()) as session:
        return list(session.scalars(select(Appointment).order_by(Appointment.starts)))


def test_customer_books_a_free_time(open_business, noa, book):
    _, haircut = open_business()

    response = book(noa, haircut)

    assert response.status_code == 201
    answer = response.json()
    assert answer == FIRST | {"id": answer["id"], "ends": "09:45"}
    [appointment] = saved()
    assert (str(appointment.id), str(appointment.service_id)) == (answer["id"], haircut["id"])
    assert appointment.customer_id == "noa"


def test_a_booked_time_is_not_free_for_any_service_of_the_business(
    client, open_business, noa, sign_up, book, free_days
):
    dana, haircut = open_business()
    beard = {"name": "זקן", "duration_minutes": 15}
    beard = client.post("/me/services", json=beard, headers=dana).json()
    before = free_days(noa, haircut)

    assert book(noa, haircut).status_code == 201

    other_customer = sign_up("omer", role="customer")
    after = free_days(other_customer, haircut)
    assert TUESDAY not in after
    assert after == {day: times for day, times in before.items() if day != TUESDAY}
    assert free_days(other_customer, beard)[TUESDAY] == ["09:45"]


def test_an_appointment_takes_no_time_in_another_business(open_business, noa, book, free_days):
    _, haircut = open_business("dana")
    _, other = open_business("saeed")
    assert book(noa, haircut).status_code == 201
    assert free_days(noa, other, "saeed")[TUESDAY] == ["09:00", "09:15"]


@pytest.mark.parametrize(
    "wanted",
    [
        {"day": TUESDAY, "starts": "08:45"},
        {"day": TUESDAY, "starts": "09:30"},
        {"day": "2026-12-30", "starts": "09:00"},
        {"day": "2026-12-22", "starts": "09:00"},
        {"day": "2027-01-12", "starts": "09:00"},
    ],
    ids=["before opening", "ends after closing", "closed day", "last week", "too far ahead"],
)
def test_a_time_that_is_not_offered_gets_409(open_business, noa, book, wanted):
    _, haircut = open_business()
    assert book(noa, haircut, wanted).status_code == 409
    assert saved() == []


def test_a_time_that_passed_today_gets_409(open_business, noa, book, set_now):
    _, haircut = open_business()
    set_now(f"{TUESDAY}T09:05")
    assert book(noa, haircut).status_code == 409
    assert book(noa, haircut, FIRST | {"starts": "09:15"}).status_code == 201


def test_a_time_that_is_already_booked_gets_409(open_business, noa, sign_up, book):
    _, haircut = open_business()
    assert book(noa, haircut).status_code == 201
    omer = sign_up("omer", role="customer")
    for starts in ("09:00", "09:15"):
        assert book(omer, haircut, FIRST | {"starts": starts}).status_code == 409
    assert len(saved()) == 1


@pytest.mark.parametrize(
    "wanted",
    [FIRST | {"starts": "09:10"}, FIRST | {"day": "tomorrow"}, {"day": TUESDAY}, {}],
    ids=["not a quarter", "not a date", "no time", "empty"],
)
def test_wrong_input_gets_422(open_business, noa, book, wanted):
    _, haircut = open_business()
    assert book(noa, haircut, wanted).status_code == 422


def test_missing_service_or_service_of_another_business_gets_404(open_business, noa, book):
    open_business("dana")
    _, other = open_business("saeed")
    for wrong in (other, {"id": uuid4()}):
        assert book(noa, wrong).status_code == 404
    assert saved() == []


def test_only_a_customer_may_book(open_business, noa, book):
    dana, haircut = open_business()
    assert book({}, haircut, customer=noa).status_code == 401
    assert book(dana, haircut, customer=noa).status_code == 403
    assert saved() == []


def test_a_new_duration_does_not_move_an_old_appointment(client, open_business, noa, book):
    dana, haircut = open_business()
    book(noa, haircut)
    shorter = {"name": "תספורת", "duration_minutes": 15}
    client.put(f"/me/services/{haircut['id']}", json=shorter, headers=dana)
    assert [appointment.ends for appointment in saved()] == [time(9, 45)]


# Two customers who book at the very same moment (TUR-18)


@pytest.fixture
def same_moment():
    """Hold every booking that passed the check until a second one also passed it.

    Without protection both always get here together, so the test does not depend on luck. With
    protection the second one is still waiting its turn, so the first goes on after a second.
    """
    both_passed = Barrier(2)

    def wait(*_):
        try:
            both_passed.wait(timeout=1)
        except BrokenBarrierError:
            pass

    event.listen(Appointment, "before_insert", wait)
    yield
    event.remove(Appointment, "before_insert", wait)


@pytest.mark.parametrize("second", ["09:00", "09:15"], ids=["same time", "overlapping time"])
def test_only_one_of_two_customers_gets_the_time(
    open_business, noa, sign_up, book, same_moment, second
):
    _, haircut = open_business()
    omer = sign_up("omer", role="customer")

    with ThreadPoolExecutor() as pool:
        answers = [
            pool.submit(book, noa, haircut),
            pool.submit(book, omer, haircut, FIRST | {"starts": second}),
        ]
        statuses = sorted(answer.result().status_code for answer in answers)

    assert statuses == [201, 409]
    assert len(saved()) == 1


def test_two_services_of_one_business_cannot_get_the_same_time(
    client, open_business, noa, sign_up, book, same_moment
):
    dana, haircut = open_business()
    beard = {"name": "זקן", "duration_minutes": 15}
    beard = client.post("/me/services", json=beard, headers=dana).json()
    omer = sign_up("omer", role="customer")

    with ThreadPoolExecutor() as pool:
        answers = [pool.submit(book, noa, haircut), pool.submit(book, omer, beard)]
        statuses = sorted(answer.result().status_code for answer in answers)

    assert statuses == [201, 409]
    assert len(saved()) == 1


def test_customers_of_different_businesses_do_not_wait_for_each_other(
    open_business, noa, sign_up, book, same_moment
):
    _, haircut = open_business("dana")
    _, other = open_business("saeed")
    omer = sign_up("omer", role="customer")

    with ThreadPoolExecutor() as pool:
        answers = [
            pool.submit(book, noa, haircut),
            pool.submit(book, omer, other, owner_id="saeed"),
        ]
        assert [answer.result().status_code for answer in answers] == [201, 201]


# Deleting a service that has appointments


def test_a_deleted_service_is_hidden_and_its_appointments_stay(
    client, open_business, noa, book, services_url, free_days
):
    dana, haircut = open_business()
    book(noa, haircut)

    assert client.delete(f"/me/services/{haircut['id']}", headers=dana).status_code == 204

    assert client.get("/me/services", headers=dana).json() == []
    assert client.get(services_url(noa), headers=noa).json() == []
    assert book(noa, haircut).status_code == 404
    assert [str(appointment.service_id) for appointment in saved()] == [haircut["id"]]

    # The same name can be used again, and the old appointment still takes its time.
    again = {"name": "תספורת", "duration_minutes": 15}
    response = client.post("/me/services", json=again, headers=dana)
    assert response.status_code == 201
    assert free_days(noa, response.json())[TUESDAY] == ["09:45"]


def test_a_database_from_before_appointments_is_updated(client, open_business, noa, book):
    dana, haircut = open_business()
    with get_engine().begin() as connection:  # back to the tables of TUR-15
        connection.execute(text("DROP TABLE appointments"))
        connection.execute(text("DROP INDEX service_name_once_per_owner"))
        connection.execute(
            text(
                "ALTER TABLE services DROP COLUMN hidden,"
                " ADD CONSTRAINT service_name_once_per_owner UNIQUE (owner_id, name)"
            )
        )

    for _ in range(2):  # the new version of the server starts, and later starts again
        with TestClient(app):
            pass

    assert client.get("/me/services", headers=dana).json() == [haircut]
    same_name = {"name": "תספורת", "duration_minutes": 15}
    assert client.post("/me/services", json=same_name, headers=dana).status_code == 409
    assert book(noa, haircut).status_code == 201
    assert client.delete(f"/me/services/{haircut['id']}", headers=dana).status_code == 204
    assert client.post("/me/services", json=same_name, headers=dana).status_code == 201
    [name_index] = [
        index
        for index in inspect(get_engine()).get_indexes("services")
        if index["name"] == "service_name_once_per_owner"
    ]
    assert name_index["unique"]
