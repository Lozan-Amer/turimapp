# AI-assisted (Claude), TUR-35, TUR-21 and TUR-20. Needs human review.
"""The appointments that a customer booked, in any business: seeing, moving and cancelling them."""

from datetime import date, datetime, time
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict
from sqlalchemy import and_, or_, select

from app.appointment_emails import Change, write_emails
from app.appointments import AppointmentIn, AppointmentOut, end_of, lock_calendar
from app.auth import DbSession, require_role
from app.businesses import BusinessOut
from app.database import Appointment, Business, Role, Service, User
from app.emails import SendEmail
from app.free_times import FreeDay, Now, load_free_days
from app.working_hours import QuarterHour

router = APIRouter(prefix="/me/appointments", tags=["my appointments"])

LAST_CHANGE = time(10)


def can_change(appointment: Appointment, now: datetime) -> bool:
    """Whether the customer may still cancel or move it. The team chose one rule for both.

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
    # False also when the owner deleted the service: the appointment stays, but there are no new
    # times for it.
    can_move: bool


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
            can_move=can_change(appointment, now) and not service.hidden,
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


def _service_to_move(appointment: Appointment, session: DbSession, now: datetime) -> Service:
    """The service of an appointment that may move now. 403, and not 409, tells the app that
    choosing another time would not help."""
    service = session.get_one(Service, appointment.service_id)
    if not can_change(appointment, now):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "It is too late to move")
    if service.hidden:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "This service is not offered anymore")
    return service


@router.get("/{appointment_id}/free-times")
def get_times_to_move_to(
    appointment_id: UUID,
    customer: Annotated[User, Depends(require_role(Role.CUSTOMER))],
    session: DbSession,
    now: Now,
) -> list[FreeDay]:
    """Like the free times of the service, with the hours that only this appointment takes.

    The present time of the appointment is not in the list, because moving there changes nothing.
    """
    appointment = session.get(Appointment, appointment_id)
    if appointment is None or appointment.customer_id != customer.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such appointment")
    service = _service_to_move(appointment, session, now)
    business = session.get_one(Business, appointment.business_id)
    days = load_free_days(service, business, session, now, moving=appointment)
    for free in days:
        if free.day == appointment.day:
            free.times = [start for start in free.times if start != appointment.starts]
    return days


@router.put("/{appointment_id}")
def move_my_appointment(
    appointment_id: UUID,
    wanted: AppointmentIn,
    customer: Annotated[User, Depends(require_role(Role.CUSTOMER))],
    session: DbSession,
    now: Now,
    send_email: SendEmail,
) -> AppointmentOut:
    """Move it to one of the free times. After any refusal it stays exactly where it was."""
    mine = select(Appointment).where(
        Appointment.id == appointment_id, Appointment.customer_id == customer.id
    )
    business_id = session.scalar(mine.with_only_columns(Appointment.business_id))
    if business_id is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such appointment")
    # First the lock that booking takes, and only then read the appointment: it may have moved or
    # been cancelled while this request waited.
    lock_calendar(business_id, session)
    appointment = session.scalar(mine.with_for_update())
    if appointment is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such appointment")

    moved_from = (appointment.day, appointment.starts)
    if moved_from == (wanted.day, wanted.starts):
        # The app asks again when it did not get our answer. It already moved, so no more emails.
        return AppointmentOut.model_validate(appointment)

    service = _service_to_move(appointment, session, now)
    business = session.get_one(Business, business_id)
    if not wanted.is_in(load_free_days(service, business, session, now, moving=appointment)):
        raise HTTPException(status.HTTP_409_CONFLICT, "This time is not free")

    appointment.day, appointment.starts = wanted.day, wanted.starts
    appointment.ends = end_of(service, wanted.day, wanted.starts)
    emails = write_emails(Change.MOVED, appointment, session, moved_from=moved_from)
    session.commit()
    moved = AppointmentOut.model_validate(appointment)
    session.close()  # do not hold a database connection while the email service answers
    for email in emails:
        send_email(email)
    return moved
