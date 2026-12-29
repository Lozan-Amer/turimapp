# AI-assisted (Claude), TUR-26. Needs human review.
"""Reminding every customer who has an appointment tomorrow.

The server sleeps when nobody uses it, so it cannot watch the clock by itself. Google Cloud Scheduler
calls it every evening at 20:00 in Israel (infra/setup-reminders.sh).
"""

from datetime import timedelta
from functools import lru_cache
from typing import Annotated

import jwt
from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel
from sqlalchemy import select

from app.appointment_emails import write_reminder
from app.auth import DbSession
from app.config import firebase_project_id
from app.database import Appointment, User
from app.emails import SendEmail
from app.free_times import Now

router = APIRouter(tags=["reminders"])

# Google's public keys for its own accounts. The ones in app/auth.py are for Firebase users.
GOOGLE_ACCOUNT_KEYS_URL = "https://www.googleapis.com/oauth2/v3/certs"
# Both names are also in infra/setup-reminders.sh.
AUDIENCE = "turimapp-reminders"
SCHEDULER_ACCOUNT = "turimapp-scheduler"

_bearer = HTTPBearer(
    auto_error=False, scheme_name="Scheduler", description="Google ID token of the scheduler"
)


@lru_cache
def get_google_account_keys() -> jwt.PyJWKClient:
    return jwt.PyJWKClient(GOOGLE_ACCOUNT_KEYS_URL)


def only_the_scheduler(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
    google_keys: Annotated[jwt.PyJWKClient, Depends(get_google_account_keys)],
) -> None:
    """Refuse everyone else, because the address of the server is public.

    The scheduler proves who it is with a token that Google signs, so there is no password to keep.
    """
    refused = HTTPException(status.HTTP_401_UNAUTHORIZED, "Only the scheduler may do this")
    if credentials is None:
        raise refused
    try:
        claims = jwt.decode(
            credentials.credentials,
            google_keys.get_signing_key_from_jwt(credentials.credentials),
            algorithms=["RS256"],
            audience=AUDIENCE,
            issuer="https://accounts.google.com",
            leeway=10,
            options={"require": ["exp", "iat", "aud", "iss"]},
        )
    except jwt.PyJWKClientConnectionError as error:
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE, "Cannot check the caller right now"
        ) from error
    except jwt.PyJWTError as error:
        raise refused from error
    # Anyone with a Google account can get a token for this audience. Only the email tells who it is.
    scheduler = f"{SCHEDULER_ACCOUNT}@{firebase_project_id()}.iam.gserviceaccount.com"
    if claims.get("email") != scheduler or claims.get("email_verified") is not True:
        raise refused


class Reminders(BaseModel):
    sent: int


@router.post("/reminders", dependencies=[Depends(only_the_scheduler)])
def send_reminders(session: DbSession, now: Now, send_email: SendEmail) -> Reminders:
    """Email everyone who has an appointment tomorrow and was not reminded of that day yet.

    The scheduler may call twice for the same evening, and calls again after an error. Each
    reminder is marked as soon as it is sent, so another call sends only what is missing.
    """
    tomorrow = now.date() + timedelta(days=1)
    waiting = (
        select(Appointment)
        .join(User, Appointment.customer_id == User.id)
        .where(
            Appointment.day == tomorrow,
            # A moved appointment (TUR-20) was reminded of its old day, so it is waiting again.
            Appointment.reminded_for.is_distinct_from(Appointment.day),
            User.email.is_not(None),
        )
    )
    ids = session.scalars(
        waiting.with_only_columns(Appointment.id).order_by(Appointment.starts)
    ).all()
    session.commit()

    sent = failed = 0
    for appointment_id in ids:
        # Read it again, because it may have changed while the others were sent. The lock keeps it
        # from being cancelled in the middle, and lets a second call skip it.
        appointment = session.scalar(
            waiting.where(Appointment.id == appointment_id).with_for_update(
                of=Appointment, skip_locked=True
            )
        )
        if appointment is not None:
            if send_email(write_reminder(appointment, session)):
                appointment.reminded_for = appointment.day
                sent += 1
            else:
                failed += 1
        session.commit()
    if failed:
        # An error makes the scheduler try again in a while. The reasons are in the log.
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE, f"Sent {sent} reminders, and {failed} failed"
        )
    return Reminders(sent=sent)
