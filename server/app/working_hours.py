# AI-assisted (Claude), TUR-14. Needs human review.
"""The weekly working hours of a business. Customers will book only inside them (TUR-16)."""

from datetime import time
from itertools import pairwise
from typing import Annotated, Self

from fastapi import APIRouter, Depends
from pydantic import AfterValidator, BaseModel, ConfigDict, Field, PlainSerializer, model_validator
from sqlalchemy import delete, select

from app.auth import DbSession, require_role
from app.database import Role, User, WorkingHours

router = APIRouter(prefix="/me/working-hours", tags=["working hours"])

Owner = Annotated[User, Depends(require_role(Role.OWNER))]


def _quarter_hour(value: time) -> time:
    if value.tzinfo or value.minute % 15 or value.second or value.microsecond:
        raise ValueError("Use a quarter of an hour, such as 09:00 or 09:15")
    return value


# The clock on the wall of the business, without a time zone. In JSON it looks like "09:00".
QuarterHour = Annotated[
    time,
    AfterValidator(_quarter_hour),
    PlainSerializer(lambda value: value.strftime("%H:%M"), return_type=str),
]


class OpenHours(BaseModel):
    """One range in one day. A day with a break has two of them, and a closed day has none."""

    model_config = ConfigDict(from_attributes=True)

    weekday: Annotated[int, Field(ge=1, le=7, description="1 is Monday, 7 is Sunday (ISO 8601)")]
    opens: QuarterHour
    closes: QuarterHour

    @model_validator(mode="after")
    def _closes_after_it_opens(self) -> Self:
        if self.closes <= self.opens:
            raise ValueError("The closing time must be after the opening time")
        return self


def _sorted_without_overlap(week: list[OpenHours]) -> list[OpenHours]:
    week = sorted(week, key=lambda hours: (hours.weekday, hours.opens))
    for earlier, later in pairwise(week):
        if earlier.weekday == later.weekday and later.opens < earlier.closes:
            raise ValueError("Two ranges in the same day overlap")
    return week


Week = Annotated[list[OpenHours], AfterValidator(_sorted_without_overlap)]


# Like /me, both endpoints know the owner from the checked token and never from the request,
# so an owner cannot see or change the hours of another business.


@router.get("")
def get_my_working_hours(owner: Owner, session: DbSession) -> list[OpenHours]:
    rows = session.scalars(
        select(WorkingHours)
        .where(WorkingHours.owner_id == owner.id)
        .order_by(WorkingHours.weekday, WorkingHours.opens)
    )
    return [OpenHours.model_validate(row) for row in rows]


@router.put("")
def replace_my_working_hours(week: Week, owner: Owner, session: DbSession) -> list[OpenHours]:
    """Save the whole week at once. It replaces everything that was saved before."""
    # Two saves at the same moment wait for each other here, so their hours cannot mix.
    session.refresh(owner, with_for_update=True)
    session.execute(delete(WorkingHours).where(WorkingHours.owner_id == owner.id))
    session.add_all(WorkingHours(owner_id=owner.id, **hours.model_dump()) for hours in week)
    session.commit()
    return week
