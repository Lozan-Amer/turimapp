# AI-assisted (Claude), TUR-25 and TUR-26. Needs human review.
"""What the customer and the owner read when an appointment is booked, moved or cancelled,
and the reminder that the customer gets the evening before.

Code that changes an appointment calls write_emails before its commit, while everything about the
appointment is still there, and sends the result after the commit, when the change is certain.
"""

from datetime import date, time
from enum import Enum
from html import escape

from sqlalchemy.orm import Session

from app.database import Appointment, Business, Service, User
from app.emails import Email

# In the order of isoweekday(), which starts at 1 for Monday.
_WEEKDAYS = ("שני", "שלישי", "רביעי", "חמישי", "שישי", "שבת", "ראשון")


class Change(Enum):
    """What happened. The words are: a title for the customer, and a title for the owner."""

    BOOKED = ("התור שלך נקבע", "נקבע תור חדש")
    MOVED = ("מועד התור שלך השתנה", "מועד של תור השתנה")
    CANCELLED = ("התור שלך בוטל", "תור בוטל")


def _in_words(day: date, starts: time) -> str:
    return f"יום {_WEEKDAYS[day.weekday()]}, {day:%d.%m.%Y}, בשעה {starts:%H:%M}"


def _write(to: User, title: str, details: dict[str, str]) -> Email:
    # Names come from users. In HTML they are escaped, so nobody can put a link or a picture
    # into an email that we send, and the subject has none.
    hello = f"שלום {to.name},"
    footer = "זו הודעה אוטומטית מ-TurimApp."
    rows = "".join(
        f"<li>{escape(label)}: <strong>{escape(value)}</strong></li>"
        for label, value in details.items()
    )
    return Email(
        to=to.email,
        subject=f"{title}: {details['מועד']}",
        text="\n".join(
            [hello, "", f"{title}.", *(f"{k}: {v}" for k, v in details.items()), "", footer]
        ),
        html=(
            '<html lang="he" dir="rtl"><body dir="rtl" style="font-family: Arial, sans-serif">'
            f"<p>{escape(hello)}</p><p>{title}.</p><ul>{rows}</ul><p>{footer}</p></body></html>"
        ),
    )


def write_emails(
    change: Change,
    appointment: Appointment,
    session: Session,
    moved_from: tuple[date, time] | None = None,
) -> list[Email]:
    """One email for the customer and one for the owner.

    moved_from is the old day and time, for Change.MOVED. Someone whose email we do not know yet
    gets none (see User.email).
    """
    business = session.get_one(Business, appointment.business_id)
    service = session.get_one(Service, appointment.service_id)
    customer = session.get_one(User, appointment.customer_id)
    owner = session.get_one(User, business.owner_id)

    about = {"שירות": service.name, "מועד": _in_words(appointment.day, appointment.starts)}
    if moved_from is not None:
        about["המועד הקודם"] = _in_words(*moved_from)
    customer_title, owner_title = change.value
    letters = [
        (customer, customer_title, {"עסק": business.name} | about),
        (owner, owner_title, {"לקוח": customer.name} | about),
    ]
    return [_write(to, title, details) for to, title, details in letters if to.email]


def write_reminder(appointment: Appointment, session: Session) -> Email:
    """The email for the customer on the evening before. The customer has to have an email."""
    business = session.get_one(Business, appointment.business_id)
    service = session.get_one(Service, appointment.service_id)
    customer = session.get_one(User, appointment.customer_id)
    details = {
        "עסק": business.name,
        "שירות": service.name,
        "מועד": _in_words(appointment.day, appointment.starts),
    }
    return _write(customer, "תזכורת: יש לך תור מחר", details)
