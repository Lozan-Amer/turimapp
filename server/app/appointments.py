# AI-assisted (Claude), TUR-17, TUR-18 and TUR-25. Needs human review.
"""Booking an appointment."""

from datetime import date, datetime, timedelta
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select

from app.appointment_emails import Change, write_emails
from app.auth import DbSession, require_role
from app.database import Appointment, Business, Role, User
from app.emails import SendEmail
from app.free_times import ChosenBusiness, ChosenService, Now, get_free_times
from app.working_hours import QuarterHour

router = APIRouter(tags=["appointments"])


class AppointmentIn(BaseModel):
    day: date
    starts: QuarterHour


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
    # One booking at a time in each business. A second customer waits here until the first booking
    # is saved, so the check below already sees it. The commit, or an error, lets the next one in.
    # Any other code that adds or moves appointments has to take this lock too.
    session.execute(
        select(Business.id).where(Business.id == business.id).with_for_update(key_share=True)
    )
    free_days = get_free_times(service, business, session, now)
    if not any(free.day == wanted.day and wanted.starts in free.times for free in free_days):
        raise HTTPException(status.HTTP_409_CONFLICT, "This time is not free")

    ends = datetime.combine(wanted.day, wanted.starts) + timedelta(minutes=service.duration_minutes)
    appointment = Appointment(
        business_id=business.id,
        service_id=service.id,
        customer_id=customer.id,
        day=wanted.day,
        starts=wanted.starts,
        ends=ends.time(),
    )
    session.add(appointment)
    emails = write_emails(Change.BOOKED, appointment, session)
    session.commit()
    booked = AppointmentOut.model_validate(appointment)
    session.close()  # do not hold a database connection while the email service answers
    for email in emails:
        send_email(email)
    return booked
