# AI-assisted (Claude), TUR-17. Needs human review.
"""Booking an appointment."""

from datetime import date, datetime, timedelta
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict

from app.auth import DbSession, require_role
from app.database import Appointment, Role, User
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
) -> AppointmentOut:
    """Book one of the free times. The same rules that showed the time also accept it here."""
    # Two customers who book at the very same moment can both pass this check. Preventing that is
    # the next story.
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
    session.commit()
    return AppointmentOut.model_validate(appointment)
