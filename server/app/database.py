# AI-assisted (Claude), TUR-13. Needs human review.
"""The connection to PostgreSQL and the tables."""

from collections.abc import Iterator
from datetime import date, datetime, time
from enum import StrEnum
from functools import lru_cache
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    Connection,
    DateTime,
    Engine,
    Enum,
    ForeignKey,
    Index,
    String,
    create_engine,
    false,
    func,
    inspect,
    text,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, Session, mapped_column, relationship

from app.config import database_url


class Base(DeclarativeBase):
    pass


class Role(StrEnum):
    OWNER = "owner"
    CUSTOMER = "customer"


class User(Base):
    """What TurimApp knows about a person. The password stays in Firebase."""

    __tablename__ = "users"

    # The user id that Firebase gave. As the primary key, it allows one profile per account.
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    name: Mapped[str] = mapped_column(String(80))
    # A copy from Firebase, because an owner gets an email when a customer books, and only the
    # customer is signed in at that moment (TUR-25). Missing until someone who signed up before
    # TUR-25 opens the app again.
    email: Mapped[str | None] = mapped_column(String(320))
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
    # Only for an owner. Missing when the owner signed up before TUR-34 and gave no name yet.
    business: Mapped["Business | None"] = relationship()

    @property
    def business_name(self) -> str | None:
        return self.business.name if self.business else None


class Business(Base):
    """The business of an owner, as customers see it (TUR-34)."""

    __tablename__ = "businesses"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    # Unique, so an owner has one business.
    owner_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), unique=True)
    # Not unique: two businesses may have the same name.
    name: Mapped[str] = mapped_column(String(80))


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
        # A hidden service does not count, so its name can be used again.
        Index(
            "service_name_once_per_owner",
            "owner_id",
            "name",
            unique=True,
            postgresql_where=text("NOT hidden"),
        ),
        CheckConstraint("duration_minutes > 0", name="duration_is_positive"),
    )

    # Its own id, so that an appointment still points to the service after a change of name.
    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    owner_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    name: Mapped[str] = mapped_column(String(80))
    duration_minutes: Mapped[int]
    # The owner deleted it. The row stays, because appointments still point to it (TUR-17).
    hidden: Mapped[bool] = mapped_column(default=False, server_default=false())


class Appointment(Base):
    """A time that a customer booked (TUR-17). It starts and ends on the same day."""

    __tablename__ = "appointments"
    __table_args__ = (
        CheckConstraint("ends > starts", name="ends_after_it_starts"),
        Index("appointments_of_a_business_by_day", "business_id", "day"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    business_id: Mapped[UUID] = mapped_column(ForeignKey("businesses.id", ondelete="CASCADE"))
    # No cascade: the database refuses to delete a service that has appointments.
    service_id: Mapped[UUID] = mapped_column(ForeignKey("services.id"))
    customer_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    # The clock on the wall of the business, like the working hours.
    day: Mapped[date]
    starts: Mapped[time]
    # Saved and not calculated, so a new duration of the service does not move old appointments.
    ends: Mapped[time]
    # The day that the customer got a reminder of (TUR-26). Missing until the first reminder.
    reminded_for: Mapped[date | None]
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


@lru_cache
def get_engine() -> Engine:
    return create_engine(database_url(), pool_pre_ping=True)


def create_tables() -> None:
    """Create the tables that are missing, and update tables that are older than the code."""
    with get_engine().begin() as connection:
        # Two servers that start together wait for each other here. The number is only a name.
        connection.execute(text("SELECT pg_advisory_xact_lock(17)"))
        _let_services_be_hidden(connection)
        _let_users_have_an_email(connection)
        _let_appointments_have_a_reminder(connection)
        Base.metadata.create_all(connection)


def _let_services_be_hidden(connection: Connection) -> None:
    """Add the hidden column. create_all only adds tables, and never changes an existing one."""
    inspector = inspect(connection)
    if not inspector.has_table("services") or any(
        column["name"] == "hidden" for column in inspector.get_columns("services")
    ):
        return
    connection.execute(
        text(
            "ALTER TABLE services"
            " ADD COLUMN hidden BOOLEAN NOT NULL DEFAULT false,"
            " DROP CONSTRAINT service_name_once_per_owner"
        )
    )
    [name_index] = [i for i in Service.__table__.indexes if i.name == "service_name_once_per_owner"]
    name_index.create(connection)


def _let_users_have_an_email(connection: Connection) -> None:
    if inspect(connection).has_table("users"):
        connection.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS email VARCHAR(320)"))


def _let_appointments_have_a_reminder(connection: Connection) -> None:
    if inspect(connection).has_table("appointments"):
        connection.execute(
            text("ALTER TABLE appointments ADD COLUMN IF NOT EXISTS reminded_for DATE")
        )


def get_session() -> Iterator[Session]:
    with Session(get_engine()) as session:
        yield session
