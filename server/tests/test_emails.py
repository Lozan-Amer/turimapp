# AI-assisted (Claude), TUR-25, TUR-21 and TUR-20. Needs human review.
import json
from concurrent.futures import ThreadPoolExecutor

import httpx2
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient
from sqlalchemy import select, text

from app.auth import get_google_keys
from app.database import Appointment, Session, User, get_engine
from app.emails import get_http
from app.main import app
from app.reminders import get_google_account_keys

TUESDAY = "2026-12-29"


class FakeBrevo:
    """Stands where Brevo's server would be, and keeps the requests that reach it."""

    def __init__(self):
        self.requests = []
        self.answer = httpx2.Response(201, json={"messageId": "1"})
        self.refuse = None  # an address that Brevo does not accept

    def __call__(self, request):
        self.requests.append(request)
        if isinstance(self.answer, Exception):
            raise self.answer
        if self.refuse and self.refuse in request.content.decode():
            return httpx2.Response(400, json={"code": "invalid_parameter"})
        return self.answer

    @property
    def sent(self):
        messages = [json.loads(request.content) for request in self.requests]
        return {message["to"][0]["email"]: message for message in messages}


@pytest.fixture
def brevo(client, monkeypatch):
    monkeypatch.setenv("BREVO_API_KEY", "test-key")
    monkeypatch.setenv("MAIL_FROM", "turimapp@example.com")
    fake = FakeBrevo()
    http = httpx2.Client(transport=httpx2.MockTransport(fake))
    app.dependency_overrides[get_http] = lambda: http
    return fake


@pytest.fixture
def open_app(client, make_token):
    """What the app does when it opens: ask for the profile, with a token that has an email."""

    def load(user_id, email):
        headers = {"Authorization": f"Bearer {make_token(user_id, email=email)}"}
        assert client.get("/me", headers=headers).status_code == 200

    return load


@pytest.fixture
def book(client, open_business, noa, services_url, open_app):
    """Noa books Dana's service on Tuesday at 09:00. Both have an email."""
    _, haircut = open_business()
    open_app("dana", "dana@example.com")
    open_app("noa", "noa@example.com")
    url = f"{services_url(noa)}/{haircut['id']}/appointments"
    return lambda: client.post(url, json={"day": TUESDAY, "starts": "09:00"}, headers=noa)


def rename(user_id, name):
    with Session(get_engine()) as session:
        session.get_one(User, user_id).name = name
        session.commit()


def email_of(user_id):
    with Session(get_engine()) as session:
        return session.get_one(User, user_id).email


def test_a_booking_sends_an_email_to_the_customer_and_to_the_owner(brevo, book):
    assert book().status_code == 201

    assert set(brevo.sent) == {"noa@example.com", "dana@example.com"}
    to_noa, to_dana = brevo.sent["noa@example.com"], brevo.sent["dana@example.com"]
    when = "יום שלישי, 29.12.2026, בשעה 09:00"
    assert to_noa["subject"] == f"התור שלך נקבע: {when}"
    assert to_dana["subject"] == f"נקבע תור חדש: {when}"
    for content in ("textContent", "htmlContent"):
        for word in ("noa", "The business of dana", "תספורת", when):
            assert word in to_noa[content]
        for word in ("dana", "noa", "תספורת", when):
            assert word in to_dana[content]

    assert to_noa["sender"] == {"name": "TurimApp", "email": "turimapp@example.com"}
    assert {str(request.url) for request in brevo.requests} == {
        "https://api.brevo.com/v3/smtp/email"
    }
    assert brevo.requests[0].headers["api-key"] == "test-key"


def test_a_booking_that_was_refused_sends_nothing(brevo, book):
    assert book().status_code == 201
    brevo.requests.clear()
    assert book().status_code == 409
    assert brevo.requests == []


@pytest.mark.parametrize(
    "answer",
    [httpx2.ConnectTimeout("too slow"), httpx2.Response(401, json={"code": "unauthorized"})],
    ids=["no answer", "refused"],
)
def test_the_booking_stays_when_the_email_fails(brevo, book, caplog, answer):
    brevo.answer = answer

    assert book().status_code == 201

    assert len(brevo.requests) == 2  # a failure for one person does not skip the other
    assert caplog.text.count("An email was not sent") == 2
    assert "test-key" not in caplog.text
    with Session(get_engine()) as session:
        assert len(list(session.scalars(select(Appointment)))) == 1


@pytest.mark.parametrize("missing", ["BREVO_API_KEY", "MAIL_FROM"])
def test_without_settings_nothing_is_sent(brevo, book, monkeypatch, missing):
    monkeypatch.delenv(missing)
    assert book().status_code == 201
    assert brevo.requests == []


def test_someone_without_a_known_email_is_skipped(brevo, book):
    with get_engine().begin() as connection:
        connection.execute(text("UPDATE users SET email = NULL WHERE id = 'dana'"))
    assert book().status_code == 201
    assert set(brevo.sent) == {"noa@example.com"}


def test_a_name_cannot_put_html_into_an_email(brevo, book):
    rename("noa", '<a href="https://evil.example">x</a>')
    assert book().status_code == 201
    for message in brevo.sent.values():
        assert "<a" not in message["htmlContent"]
        assert "&lt;a" in message["htmlContent"]


def test_cancelling_sends_an_email_to_the_customer_and_to_the_owner(
    brevo, book, client, noa, set_now
):
    url = f"/me/appointments/{book().json()['id']}"
    brevo.requests.clear()

    set_now(f"{TUESDAY}T09:00")
    assert client.delete(url, headers=noa).status_code == 409
    assert brevo.requests == []

    set_now(f"{TUESDAY}T08:00")
    assert client.delete(url, headers=noa).status_code == 204
    assert len(brevo.requests) == 2
    to_noa, to_dana = brevo.sent["noa@example.com"], brevo.sent["dana@example.com"]
    when = "יום שלישי, 29.12.2026, בשעה 09:00"
    assert to_noa["subject"] == f"התור שלך בוטל: {when}"
    assert to_dana["subject"] == f"תור בוטל: {when}"
    assert "The business of dana" in to_noa["textContent"]
    assert "לקוח: noa" in to_dana["textContent"]
    assert "המועד הקודם" not in to_noa["textContent"]


def test_the_cancellation_stays_when_the_email_fails(brevo, book, client, noa):
    url = f"/me/appointments/{book().json()['id']}"
    brevo.answer = httpx2.ConnectTimeout("too slow")
    assert client.delete(url, headers=noa).status_code == 204
    assert client.get("/me/appointments", headers=noa).json() == []


def test_moving_sends_the_new_time_and_the_old_one(brevo, book, client, noa):
    url = f"/me/appointments/{book().json()['id']}"
    brevo.requests.clear()
    moved = {"day": "2027-01-03", "starts": "16:15"}

    assert client.put(url, json=moved | {"starts": "16:45"}, headers=noa).status_code == 409
    assert brevo.requests == []

    assert client.put(url, json=moved, headers=noa).status_code == 200
    assert len(brevo.requests) == 2
    to_noa, to_dana = brevo.sent["noa@example.com"], brevo.sent["dana@example.com"]
    when = "יום ראשון, 03.01.2027, בשעה 16:15"
    assert to_noa["subject"] == f"מועד התור שלך השתנה: {when}"
    assert to_dana["subject"] == f"מועד של תור השתנה: {when}"
    for email in (to_noa, to_dana):
        assert "המועד הקודם: יום שלישי, 29.12.2026, בשעה 09:00" in email["textContent"]

    # The app asks again when the first answer got lost.
    assert client.put(url, json=moved, headers=noa).status_code == 200
    assert len(brevo.requests) == 2


def test_the_move_stays_when_the_email_fails(brevo, book, client, noa):
    url = f"/me/appointments/{book().json()['id']}"
    brevo.answer = httpx2.ConnectTimeout("too slow")
    moved = {"day": "2027-01-03", "starts": "16:15"}
    assert client.put(url, json=moved, headers=noa).status_code == 200
    assert client.get("/me/appointments", headers=noa).json()[0]["day"] == "2027-01-03"


# Where the email address comes from


def test_the_email_is_saved_at_sign_up_and_follows_firebase(client, make_token, open_app):
    headers = {"Authorization": f"Bearer {make_token('noa', email='noa@example.com')}"}
    created = client.post("/me", json={"name": "Noa", "role": "customer"}, headers=headers)
    assert "email" not in created.json()
    assert email_of("noa") == "noa@example.com"

    open_app("noa", "new@example.com")
    assert email_of("noa") == "new@example.com"

    open_app("noa", None)  # a token without an email does not erase the one we know
    assert email_of("noa") == "new@example.com"


def test_a_database_from_before_emails_is_updated(client, sign_up, open_app):
    sign_up("dana")
    with get_engine().begin() as connection:
        connection.execute(text("ALTER TABLE users DROP COLUMN email"))

    for _ in range(2):  # the new version of the server starts, and later starts again
        with TestClient(app):
            pass

    assert email_of("dana") is None
    open_app("dana", "dana@example.com")
    assert email_of("dana") == "dana@example.com"


# Reminders on the evening before (TUR-26)

SCHEDULER = "turimapp-scheduler@test-project.iam.gserviceaccount.com"
EVENING_BEFORE = "2026-12-28T20:00"


@pytest.fixture
def run(client, make_token):
    """What Cloud Scheduler does at 20:00. Pass a claim to change its token, or None to drop it."""
    app.dependency_overrides[get_google_account_keys] = app.dependency_overrides[get_google_keys]

    def call(**changes):
        claims = {
            "aud": "turimapp-reminders",
            "iss": "https://accounts.google.com",
            "email": SCHEDULER,
            "email_verified": True,
        } | changes
        headers = {"Authorization": f"Bearer {make_token('123', **claims)}"}
        return client.post("/reminders", headers=headers)

    return call


@pytest.fixture
def booked(brevo, book, set_now):
    """Noa has an appointment on Tuesday at 09:00, and now it is 20:00 on Monday."""
    set_now(EVENING_BEFORE)
    assert book().status_code == 201
    brevo.requests.clear()


def change(sql):
    with get_engine().begin() as connection:
        connection.execute(text(sql))


def test_the_customer_is_reminded_on_the_evening_before(brevo, booked, run):
    answer = run()

    assert (answer.status_code, answer.json()) == (200, {"sent": 1})
    assert set(brevo.sent) == {"noa@example.com"}  # and not the owner
    reminder = brevo.sent["noa@example.com"]
    when = "יום שלישי, 29.12.2026, בשעה 09:00"
    assert reminder["subject"] == f"תזכורת: יש לך תור מחר: {when}"
    for content in ("textContent", "htmlContent"):
        for word in ("noa", "The business of dana", "תספורת", when):
            assert word in reminder[content]


@pytest.mark.parametrize("now", ["2026-12-27T20:00", "2026-12-29T08:00"], ids=["early", "same day"])
def test_only_appointments_of_tomorrow_are_reminded(brevo, booked, run, set_now, now):
    set_now(now)
    assert run().json() == {"sent": 0}
    assert brevo.requests == []


def test_a_second_call_does_not_remind_again(brevo, booked, run):
    run()
    assert run().json() == {"sent": 0}
    assert len(brevo.requests) == 1


def test_two_calls_together_send_one_reminder(brevo, booked, run):
    with ThreadPoolExecutor() as pool:
        answers = [call.result() for call in [pool.submit(run) for _ in range(4)]]
    assert sum(answer.json()["sent"] for answer in answers) == 1
    assert len(brevo.requests) == 1


def test_a_cancelled_appointment_is_not_reminded(brevo, booked, run):
    change("DELETE FROM appointments")  # what cancelling does (TUR-21)
    assert run().json() == {"sent": 0}
    assert brevo.requests == []


def test_a_moved_appointment_is_reminded_of_its_new_time(brevo, booked, run, set_now, client, noa):
    run()
    [appointment] = client.get("/me/appointments", headers=noa).json()
    moved = {"day": "2027-01-03", "starts": "16:15"}
    url = f"/me/appointments/{appointment['id']}"
    assert client.put(url, json=moved, headers=noa).status_code == 200
    brevo.requests.clear()
    assert run().json() == {"sent": 0}

    set_now("2027-01-02T20:00")
    assert run().json() == {"sent": 1}
    [message] = brevo.sent.values()
    assert "יום ראשון, 03.01.2027, בשעה 16:15" in message["textContent"]


def test_an_appointment_of_a_deleted_service_is_reminded(brevo, booked, run):
    change("UPDATE services SET hidden = true")
    assert run().json() == {"sent": 1}


def test_a_customer_without_a_known_email_is_skipped(brevo, booked, run):
    change("UPDATE users SET email = NULL WHERE id = 'noa'")
    assert run().json() == {"sent": 0}


def test_a_failed_reminder_is_sent_by_the_next_call(
    brevo, booked, run, client, sign_up, services_url, open_app
):
    """One customer that the email service refuses does not hold back the other."""
    ron = sign_up("ron", role="customer")
    open_app("ron", "ron@example.com")
    change("UPDATE working_hours SET closes = '12:00' WHERE weekday = 2")
    [service] = client.get(services_url(ron), headers=ron).json()
    url = f"{services_url(ron)}/{service['id']}/appointments"
    later = {"day": "2026-12-29", "starts": "10:00"}
    assert client.post(url, json=later, headers=ron).status_code == 201
    brevo.requests.clear()

    good, brevo.answer = brevo.answer, httpx2.Response(500)
    assert run().status_code == 503
    assert len(brevo.requests) == 2

    brevo.requests.clear()
    brevo.refuse = "noa@example.com"
    brevo.answer = good
    answer = run()
    assert (answer.status_code, answer.json()["detail"]) == (503, "Sent 1 reminders, and 1 failed")

    brevo.requests.clear()
    brevo.refuse = None
    assert run().json() == {"sent": 1}
    assert [json.loads(r.content)["to"][0]["email"] for r in brevo.requests] == ["noa@example.com"]


# Who may ask for the reminders


@pytest.mark.parametrize(
    "changes",
    [
        {"email": "someone@gmail.com"},
        {"email": None},
        {"email_verified": False},
        {"aud": "https://another.example"},
        {"iss": "https://securetoken.google.com/test-project"},
        {"exp": 1},
        {"key": rsa.generate_private_key(public_exponent=65537, key_size=2048)},
    ],
    ids=["other account", "no email", "unverified", "audience", "issuer", "expired", "signature"],
)
def test_only_the_scheduler_may_call(brevo, booked, run, changes):
    assert run(**changes).status_code == 401
    assert brevo.requests == []


def test_a_user_of_the_app_may_not_call(run, client, noa):
    assert client.post("/reminders", headers=noa).status_code == 401
    assert client.post("/reminders").status_code == 401
    assert client.post("/reminders", headers={"Authorization": "Bearer x"}).status_code == 401


def test_a_database_from_before_reminders_is_updated(brevo, booked, run):
    change("ALTER TABLE appointments DROP COLUMN reminded_for")
    for _ in range(2):  # the new version of the server starts, and later starts again
        with TestClient(app):
            pass
    assert run().json() == {"sent": 1}
