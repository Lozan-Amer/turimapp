# TurimApp server (Python API)

FastAPI and PostgreSQL. Firebase Authentication keeps the passwords. This server only
checks the signed token that Firebase gives to a signed-in user, so it needs no Firebase secret.

## First time

1. Install Python 3.13.
2. Copy `.env.example` to `.env` and fill it in: the Firebase project ID, and the connection string
   of the `dev` branch in Neon. Never commit `.env`.
3. `pip install -r requirements-dev.txt`

## Run

    uvicorn app.main:app --reload --env-file .env

Open http://localhost:8000/docs to see and try the API. The tables are created at startup, and
columns that are missing in older `services`, `users` and `appointments` tables are added there too.

## Endpoints

| Endpoint | What it does | Answers |
|---|---|---|
| `GET /health` | says that the server is up | 200 |
| `GET /me` | my profile | 200, 401 not signed in, 404 no profile yet |
| `POST /me` | creates my profile: name, `owner` or `customer`, and for an owner `business_name` | 201, 401, 409 already exists, 422 wrong input |
| `GET /me/working-hours` | the weekly hours of my business | 200, 401, 403 not an owner |
| `PUT /me/working-hours` | replaces my whole week | 200, 401, 403, 422 wrong input |
| `GET /me/services` | the services of my business, by name | 200, 401, 403 not an owner |
| `POST /me/services` | adds a service | 201, 401, 403, 409 name already in use, 422 wrong input |
| `PUT /me/services/{id}` | changes its name and duration | 200, 401, 403, 404 not mine or missing, 409, 422 |
| `DELETE /me/services/{id}` | deletes it. Appointments that were already booked for it stay | 204, 401, 403, 404 |
| `PUT /me/business` | sets the name of my business | 200, 401, 403 not an owner, 422 wrong input |
| `GET /me/appointments/days` | the appointments in my business, for today and the next 13 days | 200, 401, 403 not an owner |
| `GET /me/appointments/today` | today's appointments in my business, by time | 200, 401, 403 not an owner |
| `GET /me/appointments` | the appointments I booked and that did not end yet, the nearest first | 200, 401, 403 not a customer |
| `GET /me/appointments/{id}/free-times` | where my appointment can move, for today and the next 13 days | 200, 401, 403 not a customer, too late or a deleted service, 404 not mine or missing |
| `PUT /me/appointments/{id}` | moves my appointment to one of these times | 200, 401, 403 like above, 404, 409 this time is not free, 422 wrong input |
| `DELETE /me/appointments/{id}` | cancels an appointment that I booked | 204, 401, 403 not a customer, 404 not mine or missing, 409 too late |
| `GET /businesses` | all the businesses, by name | 200, 401, 403 not a customer |
| `GET /businesses/{id}/services` | the services of a business, by name | 200, 401, 403 not a customer, 404 no such business |
| `GET /businesses/{id}/services/{id}/free-times` | when the service can start, for today and the next 13 days | 200, 401, 403 not a customer, 404 no such business or service |
| `POST /businesses/{id}/services/{id}/appointments` | books one of the free times for me | 201, 401, 403 not a customer, 404 no such business or service, 409 this time is not free, 422 wrong input |
| `POST /reminders` | emails everyone who has an appointment tomorrow | 200, 401 not our scheduler, 503 some emails failed |

`business_name` in `GET /me` is null for a customer, and for an owner who signed up before the field
existed. The app asks such an owner for the name, and only then does the business join the list.

Working hours are a list of ranges: `{"weekday": 7, "opens": "09:00", "closes": "13:00"}`. Day 1 is
Monday and day 7 is Sunday. A day with a break has two ranges, and a closed day has none. Times are
quarters of an hour, in the local time of the business, and a range ends on the day it started.

A service is `{"name": "תספורת", "duration_minutes": 45}`. The duration is an estimate, in quarters
of an hour, from 15 minutes to 8 hours.

Free times are a list of days: `{"day": "2026-12-29", "times": ["09:00", "09:15"]}`. A day without
free times has an empty list. The whole service has to fit inside the working hours, and today's
list starts from the present time in Israel. Hours that are taken by an appointment, for any
service of the business, are not free. The calculation is in `app/free_times.py`.

To book, send one of the free times: `{"day": "2026-12-29", "starts": "09:15"}`. The answer also has
the `id` of the appointment and when it `ends`. The end is saved with the appointment, so changing
the duration of a service later does not move it. When two customers book at the very same moment,
the server handles them one after the other: the first gets the time and the second gets 409.

The list of a customer has one item for each appointment, in any business:
`{"id": ..., "day": "2026-12-29", "starts": "09:15", "ends": "10:00", "business": {"id": ..., "name":
...}, "service": {"id": ..., "name": ...}, "can_change": true,
"can_move": true}`. An appointment leaves the list when it ends. The ones of a deleted service stay,
but that service has no free times anymore.

A customer can cancel or move until 10:00 on the day of the appointment, or until it starts if that
is earlier. `can_change` says if that is still possible, by the clock in Israel. The rule is in
`app/my_appointments.py`. Cancelling deletes the appointment, so its time is free again.

To move an appointment, send one of its free times, like in a booking (TUR-20). The appointment
itself does not block these times, so it can also move by a quarter of an hour. It changes in one
step, together with the check that the new time is free, so after any refusal it stays where it was.
The new end follows the present duration of the service. `can_move` is false when `can_change` is,
and also when the owner deleted the service. Then the customer can only cancel or keep it.

The diary is a list of days: `{"day": "2026-12-29", "appointments": [...]}`. A day without
appointments has an empty list. It goes as far ahead as a customer can book, so no future appointment
is missing (TUR-36). `/today` gives only the first day, for an app that was opened before that. Each appointment has `starts`, `ends`,
`service_name` and `customer_name`. Today is the present day in Israel. Appointments that already
ended stay until the end of the day, and so do the ones of a deleted service.

After a booking, a move or a cancellation, the customer and the owner get an email (TUR-25). The texts
are in `app/appointment_emails.py`, and `app/emails.py` sends them through Brevo. The change is saved first,
so it stays valid if an email fails, and the reason goes to the log. The email address is copied from
the Firebase token on `POST /me` and `GET /me`.
Without `BREVO_API_KEY` and `MAIL_FROM` nothing is sent.

Every evening at 20:00 in Israel, Google Cloud Scheduler calls `POST /reminders`, and each customer who
has an appointment tomorrow gets an email (TUR-26). The code is in `app/reminders.py`. The scheduler
proves who it is with a token that Google signs, so nobody else can call it. The day that a customer
was reminded of is saved with the appointment. So a second call sends nothing twice, a call after an
error sends what is missing, and an appointment that moves to another day gets a new reminder. An
appointment for tomorrow that was booked after 20:00 gets no reminder, only the email about the booking.

To protect a new endpoint, take `UserId` (any signed-in user) or `require_role(Role.OWNER)` from
`app/auth.py`. A signed-in user with the wrong role gets 403.

## Checks

    ruff check .
    ruff format --check .
    pytest --cov=app

The tests delete their tables, so they never use `DATABASE_URL`. They connect to
`postgres:postgres@localhost:5432/turimapp_test`, or to `TEST_DATABASE_URL` if it is set. CI starts
such a database by itself, so you need a local PostgreSQL only to run the tests on your computer.
