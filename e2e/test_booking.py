# AI-assisted (Claude), TUR-29. Needs human review.
"""Booking an appointment from beginning to end, like two real people do it in the app."""

import re

from playwright.sync_api import Page, expect

BUSINESS, SERVICE = "המספרה של דנה", "תספורת"
WHEN = "יום שלישי 29.12 בשעה 10:00"  # today, on the simulated clock


def tap(page: Page, name: str, exact: bool = True) -> None:
    page.get_by_role("button", name=name, exact=exact).click()


def fill(page: Page, field: str, text: str) -> None:
    # A field that is in use also says its example, such as "למשל: תספורת".
    box = page.get_by_role("textbox", name=re.compile(f"^{field}( למשל:.*)?$"))
    box.click()
    # Flutter sets the font at the moment it starts to listen. Text that comes earlier gets lost.
    expect(box).to_have_attribute("style", re.compile("font:"))
    box.fill(text)


def sees(page: Page, text: str) -> None:
    # Flutter describes some of the texts as the label of a group, for example in a card.
    expect(page.get_by_text(text).or_(page.get_by_label(text)).first).to_be_visible()


def sign_up(page: Page, name: str, email: str, business: str | None = None) -> None:
    tap(page, "אין לי חשבון, להרשמה")
    if business:
        tap(page, "בעל/ת עסק")
        fill(page, "שם העסק", business)
    fill(page, "שם", name)
    fill(page, "מייל", email)
    fill(page, "סיסמה", "long-enough-password")
    tap(page, "הרשמה")
    sees(page, f"שלום {name}")


def open_free_times(customer: Page) -> None:
    tap(customer, "קביעת תור", exact=False)
    tap(customer, BUSINESS, exact=False)
    tap(customer, SERVICE, exact=False)
    sees(customer, "באיזו שעה?")


def test_customer_books_and_owner_sees_it(open_app, sent_emails):
    # The owner prepares the business.
    owner = open_app("owner")
    sign_up(owner, "דנה", "dana@example.com", business=BUSINESS)

    tap(owner, "שעות עבודה", exact=False)
    owner.get_by_role("switch", name="יום שלישי").click()  # opens the day, 09:00 to 17:00
    tap(owner, "שמירה")
    sees(owner, "שעות העבודה נשמרו.")
    tap(owner, "Back")

    tap(owner, "שירותים", exact=False)
    tap(owner, "הוספת שירות")
    fill(owner, "שם השירות", SERVICE)  # the app suggests 30 minutes
    tap(owner, "שמירה")
    sees(owner, SERVICE)
    tap(owner, "Back")

    # The customer finds the business and books.
    customer = open_app("customer")
    sign_up(customer, "נועה", "noa@example.com")
    open_free_times(customer)
    customer.get_by_role("checkbox", name="10:00").click()
    sees(customer, f"בחרת: {WHEN}.")
    tap(customer, "קביעת התור")
    sees(customer, "התור נקבע!")
    sees(customer, WHEN)
    tap(customer, "חזרה למסך הראשי")

    # The appointment is saved: the customer and the owner both see it.
    tap(customer, "התורים שלי", exact=False)
    sees(customer, BUSINESS)
    sees(customer, WHEN)
    tap(customer, "Back")
    tap(owner, "התורים של היום", exact=False)
    for detail in ("תור אחד", "10:00", "נועה", f"{SERVICE}, עד 10:30"):
        sees(owner, detail)

    # Nobody else can take this half hour, and the times next to it are still free.
    open_free_times(customer)
    for time, free in {"09:30": 1, "09:45": 0, "10:00": 0, "10:15": 0, "10:30": 1}.items():
        expect(customer.get_by_role("checkbox", name=time)).to_have_count(free)

    # Both of them got an email.
    assert {(email.to, email.subject) for email in sent_emails} == {
        ("noa@example.com", "התור שלך נקבע: יום שלישי, 29.12.2026, בשעה 10:00"),
        ("dana@example.com", "נקבע תור חדש: יום שלישי, 29.12.2026, בשעה 10:00"),
    }
