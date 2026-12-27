# AI-assisted (Claude), TUR-13. Needs human review.
"""The TurimApp API. Run it and open /docs to try every endpoint."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Annotated

from fastapi import FastAPI, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, StringConstraints
from sqlalchemy.exc import IntegrityError

from app.auth import DbSession, UserId
from app.config import cors_origins, firebase_project_id
from app.database import Role, User, create_tables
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


class ProfileIn(BaseModel):
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]
    role: Role


class ProfileOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    name: str
    role: Role


@app.get("/health")
def get_health() -> dict[str, str]:
    return {"status": "ok"}


# Both endpoints take the user id from the checked token and never from the request,
# so there is no way to ask for another person's profile.


@app.get("/me")
def get_my_profile(user_id: UserId, session: DbSession) -> ProfileOut:
    user = session.get(User, user_id)
    if user is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No profile yet")
    return ProfileOut.model_validate(user)


@app.post("/me", status_code=status.HTTP_201_CREATED)
def create_my_profile(profile: ProfileIn, user_id: UserId, session: DbSession) -> ProfileOut:
    user = User(id=user_id, name=profile.name, role=profile.role)
    session.add(user)
    try:
        session.commit()
    except IntegrityError as error:  # this account already has a profile, and a role is final
        raise HTTPException(status.HTTP_409_CONFLICT, "Profile already exists") from error
    return ProfileOut.model_validate(user)
