# AI-assisted (Claude), TUR-16 and TUR-20. Needs human review.
"""When a customer can come: the services of a business, and the free times for each of them."""

from collections.abc import Iterable
from datetime import date, datetime, time, timedelta
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.auth import DbSession, require_role
from app.database import Appointment, Business, Role, Service, WorkingHours
from app.services import ServiceOut
from app.working_hours import QuarterHour

DAYS_AHEAD = 14  # today is the first of them
STEP = 15  # minutes. Working hours and durations are also in quarters of an hour.

# All the businesses are in Israel, and the server itself runs on UTC.
BUSINESS_TIME_ZONE = ZoneInfo("Asia/Jerusalem")

# A part of one day, such as 09:00 to 13:00.
Range = tuple[time, time]


def _minutes(value: time) -> int:
    return value.hour * 60 + value.minute


def _quarters(ranges: Iterable[Range]) -> set[int]:
    """Every quarter of an hour that the ranges touch, as minutes from midnight."""
    return {
        quarter
        for start, end in ranges
        for quarter in range(_minutes(start) // STEP * STEP, _minutes(end), STEP)
    }


def find_free_times(
    open_hours: Iterable[Range], taken: Iterable[Range], duration_minutes: int
) -> list[time]:
    """The times in one day when a service can start and also end before anything gets in its way.

    A service fits only if every quarter of an hour that it needs is open and not taken.
    """
    free = _quarters(open_hours) - _quarters(taken)
    return [
        time(start // 60, start % 60)
        for start in sorted(free)
        if free.issuperset(range(start, start + duration_minutes, STEP))
    ]


def get_now() -> datetime:
    """The present time on the clock of the business. The tests replace it."""
    return datetime.now(BUSINESS_TIME_ZONE)


def get_business(business_id: UUID, session: DbSession) -> Business:
    business = session.get(Business, business_id)
    if business is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such business")
    return business


ChosenBusiness = Annotated[Business, Depends(get_business)]


def get_service(service_id: UUID, business: ChosenBusiness, session: DbSession) -> Service:
    service = session.get(Service, service_id)
    if service is None or service.hidden or service.owner_id != business.owner_id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such service")
    return service


ChosenService = Annotated[Service, Depends(get_service)]
Now = Annotated[datetime, Depends(get_now)]


class FreeDay(BaseModel):
    day: date
    times: list[QuarterHour]


router = APIRouter(
    prefix="/businesses/{business_id}/services",
    tags=["free times"],
    dependencies=[Depends(require_role(Role.CUSTOMER))],
)


@router.get("")
def get_services(business: ChosenBusiness, session: DbSession) -> list[ServiceOut]:
    rows = session.scalars(
        select(Service)
        .where(Service.owner_id == business.owner_id, Service.hidden.is_(False))
        .order_by(Service.name)
    )
    return [ServiceOut.model_validate(row) for row in rows]


def load_free_days(
    service: Service,
    business: Business,
    session: Session,
    now: datetime,
    moving: Appointment | None = None,
) -> list[FreeDay]:
    """Today and the days after it, in order. A day without free times has an empty list.

    An appointment that is moving (TUR-20) does not block its own time, so it can also move by a
    quarter of an hour.
    """
    week: dict[int, list[Range]] = {}
    for hours in session.scalars(
        select(WorkingHours).where(WorkingHours.owner_id == business.owner_id)
    ):
        week.setdefault(hours.weekday, []).append((hours.opens, hours.closes))

    # The business does one thing at a time, so an appointment for any service takes its time.
    taken: dict[date, list[Range]] = {}
    for appointment in session.scalars(
        select(Appointment).where(
            Appointment.business_id == business.id,
            Appointment.day >= now.date(),
            Appointment.day < now.date() + timedelta(days=DAYS_AHEAD),
        )
    ):
        if moving is not None and appointment.id == moving.id:
            continue
        taken.setdefault(appointment.day, []).append((appointment.starts, appointment.ends))

    days = []
    for offset in range(DAYS_AHEAD):
        day = now.date() + timedelta(days=offset)
        times = find_free_times(
            week.get(day.isoweekday(), []), taken.get(day, []), service.duration_minutes
        )
        if offset == 0:
            times = [start for start in times if start >= now.time()]
        days.append(FreeDay(day=day, times=times))
    return days


@router.get("/{service_id}/free-times")
def get_free_times(
    service: ChosenService, business: ChosenBusiness, session: DbSession, now: Now
) -> list[FreeDay]:
    """Today and the days after it, in order. A day without free times has an empty list."""
    return load_free_days(service, business, session, now)
