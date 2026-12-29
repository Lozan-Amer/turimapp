# System test: booking from beginning to end (TUR-29)

One test, `test_booking.py`, uses the app like two real people do:

1. The owner signs up, opens the business on Tuesday and adds a service.
2. The customer signs up, chooses the business, the service and a time, and books.
3. The customer sees the appointment in "התורים שלי", and the owner sees it in "התורים של היום".
4. The time is not offered anymore, also not the times that overlap it.
5. Both of them get an email.

The app in Chromium, the server and PostgreSQL are real. Firebase, the email service and the clock are
simulated, so the test needs no secret, sends no email and never touches the real site. The start of
`conftest.py` explains how.

It runs in the CI on every Pull Request, next to the other tests. If it fails there, the pictures of
both screens are at the bottom of the run's page, under Artifacts.

## Run it on your computer

It needs Python 3.13, Flutter, and a PostgreSQL with an empty database for tests, like the server tests.
**The test deletes the tables in this database.** The address is in `TEST_DATABASE_URL`, and without it
the test uses `postgresql+psycopg://postgres:postgres@localhost:5432/turimapp_test`.
Ports 8000 and 8080 have to be free, so stop the server and the app first.

    cd client
    flutter build web --no-web-resources-cdn --dart-define-from-file=../e2e/app-config.json
    cd ../e2e
    pip install -r requirements.txt
    playwright install chromium
    pytest

Build again after every change in `client/`, because the test uses the built app.
