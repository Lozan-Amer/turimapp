# AI-assisted (Claude), TUR-15. Needs human review.
"""The services of a business and how long each one takes. Free hours depend on it (TUR-16)."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.auth import DbSession, require_role
from app.database import Role, Service, User

router = APIRouter(prefix="/me/services", tags=["services"])

Owner = Annotated[User, Depends(require_role(Role.OWNER))]


class ServiceIn(BaseModel):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]
    # An estimate. Quarters of an hour, like the working hours, and 8 hours at most.
    duration_minutes: Annotated[int, Field(ge=15, le=480, multiple_of=15)]


class ServiceOut(ServiceIn):
    model_config = ConfigDict(from_attributes=True)

    id: UUID


# The owner comes from the checked token and never from the request. A service of another
# business gets the same 404 as a service that does not exist, and so does a deleted one.


def get_my_service(service_id: UUID, owner: Owner, session: DbSession) -> Service:
    service = session.get(Service, service_id)
    if service is None or service.hidden or service.owner_id != owner.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No such service")
    return service


MyService = Annotated[Service, Depends(get_my_service)]


def _commit(session: Session) -> None:
    try:
        session.commit()
    except IntegrityError as error:  # the database allows each name once in a business
        raise HTTPException(status.HTTP_409_CONFLICT, "This name is already in use") from error


@router.get("")
def get_my_services(owner: Owner, session: DbSession) -> list[ServiceOut]:
    rows = session.scalars(
        select(Service)
        .where(Service.owner_id == owner.id, Service.hidden.is_(False))
        .order_by(Service.name)
    )
    return [ServiceOut.model_validate(row) for row in rows]


@router.post("", status_code=status.HTTP_201_CREATED)
def add_service(details: ServiceIn, owner: Owner, session: DbSession) -> ServiceOut:
    service = Service(owner_id=owner.id, **details.model_dump())
    session.add(service)
    _commit(session)
    return ServiceOut.model_validate(service)


@router.put("/{service_id}")
def change_service(details: ServiceIn, service: MyService, session: DbSession) -> ServiceOut:
    service.name = details.name
    service.duration_minutes = details.duration_minutes
    _commit(session)
    return ServiceOut.model_validate(service)


@router.delete("/{service_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_service(service: MyService, session: DbSession) -> None:
    """Hide it from everyone. The appointments that customers already booked for it stay."""
    service.hidden = True
    session.commit()
