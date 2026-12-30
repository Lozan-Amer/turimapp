# AI-assisted (Claude), TUR-19 and TUR-36. Needs human review.
"""The diary of an owner: the appointments that customers booked, day by day."""

from datetime import date, timedelta
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import DbSession, require_role
from app.database import Appointment, Business, Role, Service, User
from app.free_times import DAYS_AHEAD, Now
from app.working_hours import QuarterHour

router = APIRouter(prefix="/me/appointments", tags=["diary"])

Owner = Annotated[User, Depends(require_role(Role.OWNER))]


class DiaryAppointment(BaseModel):
    id: UUID
    starts: QuarterHour
    ends: QuarterHour
    service_name: str
    customer_name: str


class Diary(BaseModel):
    day: date
    appointments: list[DiaryAppointment]


def _load_days(owner: User, session: Session, first: date, count: int) -> list[Diary]:
    """The days from the first one, in order. A day without appointments has an empty list."""
    days = [Diary(day=first + timedelta(days=offset), appointments=[]) for offset in range(count)]
    by_day = {diary.day: diary.appointments for diary in days}
    rows = session.execute(
        select(
            Appointment.day,
            Appointment.id,
            Appointment.starts,
            Appointment.ends,
            Service.name.label("service_name"),
            User.name.label("customer_name"),
        )
        .join(Business, Appointment.business_id == Business.id)
        # A deleted service is only hidden, so its appointments are here too, with its name.
        .join(Service, Appointment.service_id == Service.id)
        .join(User, Appointment.customer_id == User.id)
        .where(Business.owner_id == owner.id, Appointment.day.in_(by_day))
        .order_by(Appointment.starts, Appointment.created_at)
    )
    for row in rows.mappings():
        by_day[row["day"]].append(DiaryAppointment.model_validate(dict(row)))
    return days


# The owner comes from the checked token and never from the request, so an owner cannot see the
# customers of another business.


@router.get("/days")
def get_my_days(owner: Owner, session: DbSession, now: Now) -> list[Diary]:
    """Today and the days after it, as far ahead as a customer can book.

    Today also has the appointments that already ended.
    """
    return _load_days(owner, session, now.date(), DAYS_AHEAD)


@router.get("/today")
def get_my_day(owner: Owner, session: DbSession, now: Now) -> Diary:
    """Only today. For an app that was opened before the diary had more days (TUR-36)."""
    [today] = _load_days(owner, session, now.date(), 1)
    return today
