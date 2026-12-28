# AI-assisted (Claude), TUR-34. Needs human review.
"""The businesses that a customer chooses from, and the name that each owner gives."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, StringConstraints
from sqlalchemy import select

from app.auth import DbSession, require_role
from app.database import Business, Role, User

router = APIRouter(tags=["businesses"])

BusinessName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]


class BusinessIn(BaseModel):
    name: BusinessName


class BusinessOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    # The id of the business, not of its owner. The owner's Firebase id stays inside the server.
    id: UUID
    name: str


@router.get("/businesses", dependencies=[Depends(require_role(Role.CUSTOMER))])
def get_businesses(session: DbSession) -> list[BusinessOut]:
    """Every business that has a name, by name."""
    rows = session.scalars(select(Business).order_by(Business.name, Business.id))
    return [BusinessOut.model_validate(row) for row in rows]


@router.put("/me/business")
def name_my_business(
    details: BusinessIn,
    owner: Annotated[User, Depends(require_role(Role.OWNER))],
    session: DbSession,
) -> BusinessOut:
    """Save the name. Owners who signed up before TUR-34 have no business row until they do."""
    # Two saves at the same moment wait for each other here, so only one of them adds the row.
    session.refresh(owner, with_for_update=True)
    if owner.business is None:
        owner.business = Business(name=details.name)
    else:
        owner.business.name = details.name
    session.commit()
    return BusinessOut.model_validate(owner.business)
