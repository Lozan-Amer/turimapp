# AI-assisted (Claude), TUR-13. Needs human review.
"""The connection to PostgreSQL and the tables."""

from collections.abc import Iterator
from datetime import datetime
from enum import StrEnum
from functools import lru_cache

from sqlalchemy import DateTime, Engine, Enum, String, create_engine, func
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column

from app.config import database_url


class Base(DeclarativeBase):
    pass


class Role(StrEnum):
    OWNER = "owner"
    CUSTOMER = "customer"


class User(Base):
    """What TurimApp knows about a person. The password and email stay in Firebase."""

    __tablename__ = "users"

    # The user id that Firebase gave. As the primary key, it allows one profile per account.
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    name: Mapped[str] = mapped_column(String(80))
    role: Mapped[Role] = mapped_column(
        Enum(
            Role,
            name="user_role",
            native_enum=False,
            create_constraint=True,
            values_callable=lambda roles: [role.value for role in roles],
        )
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


@lru_cache
def get_engine() -> Engine:
    return create_engine(database_url(), pool_pre_ping=True)


def create_tables() -> None:
    """Create the tables that are missing. It does not change a table that already exists."""
    Base.metadata.create_all(get_engine())


def get_session() -> Iterator[Session]:
    with Session(get_engine()) as session:
        yield session
