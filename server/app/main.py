# AI-assisted (Claude), TUR-13. Needs human review.
"""The TurimApp API. Run it and open /docs to try every endpoint."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Annotated, Self

from fastapi import FastAPI, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, StringConstraints, model_validator
from sqlalchemy.exc import IntegrityError

from app.appointments import router as appointments_router
from app.auth import DbSession, UserEmail, UserId
from app.businesses import BusinessName
from app.businesses import router as businesses_router
from app.config import cors_origins, firebase_project_id
from app.database import Business, Role, User, create_tables
from app.diary import router as diary_router
from app.free_times import router as free_times_router
from app.my_appointments import router as my_appointments_router
from app.reminders import router as reminders_router
from app.services import router as services_router
from app.working_hours import router as working_hours_router


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    firebase_project_id()  # stop at startup, not at the first request, if it is missing
    create_tables()
    yield


app = FastAPI(title="TurimApp API", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins(),
    allow_methods=["*"],
    allow_headers=["Authorization", "Content-Type"],
)
app.include_router(working_hours_router)
app.include_router(services_router)
app.include_router(businesses_router)
app.include_router(free_times_router)
app.include_router(appointments_router)
app.include_router(diary_router)
app.include_router(my_appointments_router)
app.include_router(reminders_router)


class ProfileIn(BaseModel):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]
    role: Role
    business_name: BusinessName | None = None

    @model_validator(mode="after")
    def _only_an_owner_has_a_business(self) -> Self:
        if (self.role == Role.OWNER) != (self.business_name is not None):
            raise ValueError("An owner needs a business name, and a customer has none")
        return self


class ProfileOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    name: str
    role: Role
    # Null for a customer, and for an owner who still has to give it with PUT /me/business.
    business_name: str | None


@app.get("/health")
def get_health() -> dict[str, str]:
    return {"status": "ok"}


# Both endpoints take the user id from the checked token and never from the request,
# so there is no way to ask for another person's profile.


@app.get("/me")
def get_my_profile(user_id: UserId, email: UserEmail, session: DbSession) -> ProfileOut:
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No profile yet")
    # The app calls this whenever it opens, so our copy of the email stays the same as in Firebase.
    if email and user.email != email:
        user.email = email
        session.commit()
    return ProfileOut.model_validate(user)


@app.post("/me", status_code=status.HTTP_201_CREATED)
def create_my_profile(
    profile: ProfileIn, user_id: UserId, email: UserEmail, session: DbSession
) -> ProfileOut:
    user = User(id=user_id, name=profile.name, role=profile.role, email=email)
    if profile.business_name is not None:
        user.business = Business(name=profile.business_name)
    session.add(user)
    try:
        session.commit()
    except IntegrityError as error:  # this account already has a profile, and a role is final
        raise HTTPException(status.HTTP_409_CONFLICT, "Profile already exists") from error
    return ProfileOut.model_validate(user)
