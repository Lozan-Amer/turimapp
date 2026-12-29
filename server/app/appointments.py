# AI-assisted (Claude), TUR-17, TUR-18, TUR-20 and TUR-25. Needs human review.
"""Booking an appointment."""

from datetime import date, datetime, time, timedelta
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.appointment_emails import Change, write_emails
from app.auth import DbSession, require_role
from app.database import Appointment, Business, Role, Service, User
from app.emails import SendEmail
from app.free_times import ChosenBusiness, ChosenService, FreeDay, Now, load_free_days
from app.working_hours import QuarterHour

router = APIRouter(tags=["appointments"])


def lock_calendar(business_id: UUID, session: Session) -> None:
    """Let one request at a time add or move appointments in this business.

    A second one waits here until the first is saved, so when it checks the free times it already
    sees the change. The commit, or an error, lets the next one in.
    """
    session.execute(
        select(Business.id).where(Business.id == business_id).with_for_update(key_share=True)
    )


def end_of(service: Service, day: date, starts: time) -> time:
    return (datetime.combine(day, starts) + timedelta(minutes=service.duration_minutes)).time()


class AppointmentIn(BaseModel):
    day: date
    starts: QuarterHour

    def is_in(self, free_days: list[FreeDay]) -> bool:
        return any(free.day == self.day and self.starts in free.times for free in free_days)


class AppointmentOut(AppointmentIn):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    ends: QuarterHour


@router.post(
    "/businesses/{business_id}/services/{service_id}/appointments",
    status_code=status.HTTP_201_CREATED,
)
def book_appointment(
    wanted: AppointmentIn,
    # The customer comes from the checked token, so nobody can book for someone else.
    customer: Annotated[User, Depends(require_role(Role.CUSTOMER))],
    service: ChosenService,
    business: ChosenBusiness,
    session: DbSession,
    now: Now,
    send_email: SendEmail,
) -> AppointmentOut:
    """Book one of the free times. The same rules that showed the time also accept it here."""
    lock_calendar(business.id, session)
    if not wanted.is_in(load_free_days(service, business, session, now)):
        raise HTTPException(status.HTTP_409_CONFLICT, "This time is not free")

    appointment = Appointment(
        business_id=business.id,
        service_id=service.id,
        customer_id=customer.id,
        day=wanted.day,
        starts=wanted.starts,
        ends=end_of(service, wanted.day, wanted.starts),
    )
    session.add(appointment)
    emails = write_emails(Change.BOOKED, appointment, session)
    session.commit()
    booked = AppointmentOut.model_validate(appointment)
    session.close()  # do not hold a database connection while the email service answers
    for email in emails:
        send_email(email)
    return booked
