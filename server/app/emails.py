# AI-assisted (Claude), TUR-25. Needs human review.
"""Sending an email, through Brevo. What the emails say is in app/appointment_emails.py."""

import logging
from collections.abc import Callable
from dataclasses import dataclass
from functools import lru_cache
from typing import Annotated

import httpx2
from fastapi import Depends

from app.config import brevo_api_key, mail_from

BREVO_URL = "https://api.brevo.com/v3/smtp/email"

log = logging.getLogger(__name__)


@dataclass(frozen=True)
class Email:
    to: str
    subject: str
    text: str
    html: str


@lru_cache
def get_http() -> httpx2.Client:
    # Someone is waiting for the answer to their booking, so a slow Brevo may not hold them long.
    # The app itself gives up after 15 seconds.
    return httpx2.Client(timeout=3)


def get_send_email(http: Annotated[httpx2.Client, Depends(get_http)]) -> Callable[[Email], bool]:
    """The function that sends one email. It never fails: a problem goes to the log, and the answer is False.

    A change of an appointment is already saved by then, and it stays valid also without the email.
    """
    key, sender = brevo_api_key(), mail_from()

    def send(email: Email) -> bool:
        if not key or not sender:
            log.warning("Email is off, because BREVO_API_KEY or MAIL_FROM is not set")
            return False
        message = {
            "sender": {"name": "TurimApp", "email": sender},
            "to": [{"email": email.to}],
            "subject": email.subject,
            "textContent": email.text,
            "htmlContent": email.html,
        }
        try:
            answer = http.post(BREVO_URL, json=message, headers={"api-key": key})
        except httpx2.HTTPError as error:
            log.warning("An email was not sent: %s", type(error).__name__)
            return False
        if not answer.is_success:
            # Brevo explains the reason here, for example a wrong key or a blocked address.
            log.warning("An email was not sent: %s %s", answer.status_code, answer.text[:300])
        return answer.is_success

    return send


SendEmail = Annotated[Callable[[Email], bool], Depends(get_send_email)]
