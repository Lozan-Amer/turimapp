# AI-assisted (Claude), TUR-13. Needs human review.
"""The connection to PostgreSQL and the tables."""

from collections.abc import Iterator
from datetime import datetime, time
from enum import StrEnum
from functools import lru_cache
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    Engine,
    Enum,
    ForeignKey,
    String,
    UniqueConstraint,
    create_engine,
    func,
)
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


class WorkingHours(Base):
    """One range of open hours in a week. A day with a break has two rows (TUR-14)."""

    __tablename__ = "working_hours"
    __table_args__ = (
        CheckConstraint("weekday BETWEEN 1 AND 7", name="weekday_is_iso"),
        CheckConstraint("closes > opens", name="closes_after_it_opens"),
    )

    owner_id: Mapped[str] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    # 1 is Monday and 7 is Sunday, like isoweekday() in Python and DateTime.weekday in Dart.
    weekday: Mapped[int] = mapped_column(primary_key=True)
    opens: Mapped[time] = mapped_column(primary_key=True)
    closes: Mapped[time]


class Service(Base):
    """Something a customer can book, and its estimated duration (TUR-15)."""

    __tablename__ = "services"
    __table_args__ = (
        UniqueConstraint("owner_id", "name", name="service_name_once_per_owner"),
        CheckConstraint("duration_minutes > 0", name="duration_is_positive"),
    )

    # Its own id, so that an appointment still points to the service after a change of name.
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    owner_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    name: Mapped[str] = mapped_column(String(80))
    duration_minutes: Mapped[int]


@lru_cache
def get_engine() -> Engine:
    return create_engine(database_url(), pool_pre_ping=True)


def create_tables() -> None:
    """Create the tables that are missing. It does not change a table that already exists."""
    Base.metadata.create_all(get_engine())


def get_session() -> Iterator[Session]:
    with Session(get_engine()) as session:
        yield session
