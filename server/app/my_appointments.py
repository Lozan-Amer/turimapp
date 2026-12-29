# AI-assisted (Claude), TUR-35. Needs human review.
"""The appointments that a customer booked, in any business."""

from datetime import date
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict
from sqlalchemy import and_, or_, select

from app.auth import DbSession, require_role
from app.businesses import BusinessOut
from app.database import Appointment, Business, Role, Service, User
from app.free_times import Now
from app.working_hours import QuarterHour

router = APIRouter(prefix="/me/appointments", tags=["my appointments"])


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
        )
        for appointment, business, service in rows
    ]
