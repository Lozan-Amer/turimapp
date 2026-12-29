# AI-assisted (Claude), TUR-25 and TUR-21. Needs human review.
import json
from datetime import date, time

import httpx2
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text

from app.appointment_emails import Change, write_emails
from app.database import Appointment, Session, User, get_engine
from app.emails import get_http
from app.main import app

TUESDAY = "2026-12-29"


class FakeBrevo:
    """Stands where Brevo's server would be, and keeps the requests that reach it."""

    def __init__(self):
        self.requests = []
        self.answer = httpx2.Response(201, json={"messageId": "1"})

    def __call__(self, request):
        self.requests.append(request)
        if isinstance(self.answer, Exception):
            raise self.answer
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


# Moving does not exist in the app yet (TUR-20), so its emails are tested directly.


def test_a_moved_appointment_shows_the_new_time_and_the_old_one(brevo, book):
    book()
    with Session(get_engine()) as session:
        appointment = session.scalars(select(Appointment)).one()
        old = (date(2027, 1, 3), time(16, 15))
        to_noa, to_dana = write_emails(Change.MOVED, appointment, session, moved_from=old)
    assert to_noa.subject == "מועד התור שלך השתנה: יום שלישי, 29.12.2026, בשעה 09:00"
    assert to_dana.subject.startswith("מועד של תור השתנה: ")
    for email in (to_noa, to_dana):
        assert "המועד הקודם: יום ראשון, 03.01.2027, בשעה 16:15" in email.text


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
