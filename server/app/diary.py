# AI-assisted (Claude), TUR-19. Needs human review.
"""The diary of an owner: the appointments that customers booked for today."""

from datetime import date
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import select

from app.auth import DbSession, require_role
from app.database import Appointment, Business, Role, Service, User
from app.free_times import Now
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


# The owner comes from the checked token and never from the request, so an owner cannot see the
# customers of another business.


@router.get("/today")
def get_my_day(owner: Owner, session: DbSession, now: Now) -> Diary:
    """All of today's appointments by time, also the ones that already ended."""
    rows = session.execute(
        select(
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
        .where(Business.owner_id == owner.id, Appointment.day == now.date())
        .order_by(Appointment.starts, Appointment.created_at)
    )
    return Diary(
        day=now.date(),
        appointments=[DiaryAppointment(**row) for row in rows.mappings()],
    )
