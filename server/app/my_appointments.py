# AI-assisted (Claude), TUR-35 and TUR-21. Needs human review.
"""The appointments that a customer booked, in any business, and cancelling them."""

from datetime import date, datetime, time
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict
from sqlalchemy import and_, or_, select

from app.appointment_emails import Change, write_emails
from app.auth import DbSession, require_role
from app.businesses import BusinessOut
from app.database import Appointment, Business, Role, Service, User
from app.emails import SendEmail
from app.free_times import Now
from app.working_hours import QuarterHour

router = APIRouter(prefix="/me/appointments", tags=["my appointments"])

LAST_CHANGE = time(10)


def can_change(appointment: Appointment, now: datetime) -> bool:
    """Whether the customer may still cancel. The team decided that moving (TUR-20) is the same.

    It is possible until 10:00 on the day of the appointment, or until the appointment starts if
    that is earlier. After that the customer has to talk to the business.
    """
    until = min(appointment.starts, LAST_CHANGE)
    return (now.date(), now.time()) < (appointment.day, until)


class BookedService(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    name: str


class MyAppointment(BaseModel):
    """The ids are here so that the app can cancel (TUR-21) and move (TUR-20) an appointment."""

    id: UUID
    day: date
    starts: QuarterHour
    ends: QuarterHour
    business: BusinessOut
    service: BookedService
    can_change: bool


@router.get("")
def get_my_appointments(
    # The customer comes from the checked token, so nobody can see the appointments of another.
    customer: Annotated[User, Depends(require_role(Role.CUSTOMER))],
    session: DbSession,
    now: Now,
) -> list[MyAppointment]:
    """The appointments that did not end yet, the nearest first."""
    rows = session.execute(
        select(Appointment, Business, Service)
        .join(Business, Appointment.business_id == Business.id)
        # A deleted service is only hidden, so its appointments are here too, with its name.
        .join(Service, Appointment.service_id == Service.id)
        .where(
            Appointment.customer_id == customer.id,
            or_(
                Appointment.day > now.date(),
                and_(Appointment.day == now.date(), Appointment.ends > now.time()),
            ),
        )
        .order_by(Appointment.day, Appointment.starts, Appointment.created_at)
    )
    return [
        MyAppointment(
            id=appointment.id,
            day=appointment.day,
            starts=appointment.starts,
            ends=appointment.ends,
            business=BusinessOut.model_validate(business),
            service=BookedService.model_validate(service),
            can_change=can_change(appointment, now),
        )
        for appointment, business, service in rows
    ]


@router.delete("/{appointment_id}", status_code=status.HTTP_204_NO_CONTENT)
def cancel_my_appointment(
    appointment_id: UUID,
    customer: Annotated[User, Depends(require_role(Role.CUSTOMER))],
    session: DbSession,
    now: Now,
    send_email: SendEmail,
) -> None:
    """Delete the appointment, so its time is free again."""
    # The lock is for two requests that cancel together: the second one waits, finds nothing,
    # and does not send the emails again.
    appointment = session.scalar(
        select(Appointment)
        .where(Appointment.id == appointment_id, Appointment.customer_id == customer.id)
        .with_for_update()
    )
    if appointment is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such appointment")
    if not can_change(appointment, now):
        raise HTTPException(status.HTTP_409_CONFLICT, "It is too late to cancel")

    emails = write_emails(Change.CANCELLED, appointment, session)
    session.delete(appointment)
    session.commit()
    session.close()  # do not hold a database connection while the email service answers
    for email in emails:
        send_email(email)
