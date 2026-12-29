# AI-assisted (Claude), TUR-29. Needs human review.
"""Starts the whole system on this computer: the built app in Chromium, our server and PostgreSQL.

Three things around it are simulated, so the test needs no secret and touches nothing real:
- Firebase: the browser gets its answers from FakeFirebase, and the server gets its public key.
- The email service: emails go to a list and not to Brevo.
- The clock of the business: it always shows Tuesday, 29.12.2026, at 08:00.
"""

import os
import threading
import time
from collections.abc import Iterator
from datetime import datetime
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

import jwt
import pytest
import uvicorn
from cryptography.hazmat.primitives.asymmetric import rsa
from playwright.sync_api import Browser, Page, Route, expect, sync_playwright

# A separate database, because the test deletes its tables. The same one as in server/tests.
os.environ["DATABASE_URL"] = os.environ.get(
    "TEST_DATABASE_URL", "postgresql+psycopg://postgres:postgres@localhost:5432/turimapp_test"
)
os.environ["FIREBASE_PROJECT_ID"] = "test-project"
os.environ["CORS_ORIGINS"] = "http://localhost:8080"
for name in ("BREVO_API_KEY", "MAIL_FROM"):  # no test may send a real email
    os.environ.pop(name, None)

from app.auth import get_google_keys
from app.database import Base, get_engine
from app.emails import Email, get_send_email
from app.free_times import BUSINESS_TIME_ZONE, get_now
from app.main import app

APP_URL = "http://localhost:8080"
SERVER_PORT = 8000
BUILT_APP = Path(__file__).parent.parent / "client" / "build" / "web"
FAILURES = Path(__file__).parent / "failures"

expect.set_options(timeout=10_000)


class FakeFirebase:
    """Signs people up like Firebase does. The server really checks the signature of its tokens."""

    def __init__(self) -> None:
        self._key = rsa.generate_private_key(public_exponent=65537, key_size=2048)

    def get_signing_key_from_jwt(self, _token: str) -> rsa.RSAPublicKey:
        """What the server asks from Google's public keys."""
        return self._key.public_key()

    def answer(self, route: Route) -> None:
        """What the browser asks from Firebase."""
        action = urlsplit(route.request.url).path.rpartition(":")[2]
        request = route.request.post_data_json or {}
        if action == "signUp":
            answer = {
                "localId": request["email"],
                "email": request["email"],
                "idToken": self._token(request["email"]),
                "refreshToken": "not-used",
                "expiresIn": "3600",
            }
        elif action == "lookup":
            claims = jwt.decode(request["idToken"], options={"verify_signature": False})
            user = {
                "localId": claims["sub"],
                "email": claims["email"],
                "emailVerified": False,
                "providerUserInfo": [
                    {
                        "providerId": "password",
                        "rawId": claims["email"],
                        "federatedId": claims["email"],
                        "email": claims["email"],
                    }
                ],
                "createdAt": "1798520400000",
                "lastLoginAt": "1798520400000",
            }
            answer = {"users": [user]}
        else:
            route.abort()
            return
        route.fulfill(json=answer, headers={"Access-Control-Allow-Origin": "*"})

    def _token(self, email: str) -> str:
        now = int(time.time())
        claims = {
            "sub": email,
            "email": email,
            "firebase": {"sign_in_provider": "password"},
            "aud": "test-project",
            "iss": "https://securetoken.google.com/test-project",
            "iat": now,
            "exp": now + 3600,
        }
        return jwt.encode(claims, self._key, algorithm="RS256", headers={"kid": "test-key"})


@pytest.fixture
def firebase() -> FakeFirebase:
    return FakeFirebase()


@pytest.fixture
def sent_emails(firebase: FakeFirebase) -> Iterator[list[Email]]:
    """Runs the server with an empty database, and returns the emails that it sends."""
    emails: list[Email] = []

    def send(email: Email) -> bool:
        emails.append(email)
        return True

    now = datetime(2026, 12, 29, 8, 0, tzinfo=BUSINESS_TIME_ZONE)
    app.dependency_overrides = {
        get_google_keys: lambda: firebase,
        get_send_email: lambda: send,
        get_now: lambda: now,
    }
    Base.metadata.drop_all(get_engine())
    server = uvicorn.Server(uvicorn.Config(app, port=SERVER_PORT, log_level="warning"))
    thread = threading.Thread(target=server.run, daemon=True)
    thread.start()
    while not server.started:
        assert thread.is_alive(), "The server did not start. The reason is in the log."
        time.sleep(0.05)
    yield emails
    server.should_exit = True
    thread.join()
    app.dependency_overrides = {}


@pytest.fixture
def app_url() -> Iterator[str]:
    """Serves the app that flutter built."""
    assert (BUILT_APP / "main.dart.js").exists(), "Build the app first, see e2e/README.md"

    class Quiet(SimpleHTTPRequestHandler):
        def log_message(self, *_args) -> None:
            pass

    site = ThreadingHTTPServer(("localhost", 8080), partial(Quiet, directory=BUILT_APP))
    threading.Thread(target=site.serve_forever, daemon=True).start()
    yield APP_URL
    site.shutdown()
    site.server_close()


@pytest.fixture
def browser() -> Iterator[Browser]:
    with sync_playwright() as playwright:
        # CHROMIUM is the path of an installed browser. Without it, Playwright uses its own.
        browser = playwright.chromium.launch(executable_path=os.environ.get("CHROMIUM"))
        yield browser
        browser.close()


@pytest.fixture
def open_app(request, browser, app_url, sent_emails, firebase):
    """Opens the app for one more person, in a separate browser window with its own sign-in."""
    pages: dict[str, Page] = {}

    def guard(route: Route) -> None:
        host = urlsplit(route.request.url).hostname
        if host == "identitytoolkit.googleapis.com":
            firebase.answer(route)
        # The Firebase code and the fonts come from gstatic.com, like on the real site.
        elif host == "localhost" or host.endswith(".gstatic.com"):
            route.continue_()
        else:
            route.abort()

    def open_window(person: str) -> Page:
        page = pages[person] = browser.new_context(locale="he-IL").new_page()
        page.set_default_timeout(10_000)
        page.route("**/*", guard)
        page.goto(app_url)
        # Flutter draws on a canvas. This hidden button, made for screen readers, makes it also
        # describe every button and text in HTML, and that is how the test finds them.
        page.locator("flt-semantics-placeholder").dispatch_event("click")
        return page

    yield open_window
    if request.node.stash.get(FAILED, False):
        FAILURES.mkdir(exist_ok=True)
        for person, page in pages.items():
            page.screenshot(path=FAILURES / f"{person}.png")


FAILED = pytest.StashKey[bool]()


@pytest.hookimpl(wrapper=True)
def pytest_runtest_makereport(item, call):
    report = yield
    if report.when == "call":
        item.stash[FAILED] = report.failed
    return report
