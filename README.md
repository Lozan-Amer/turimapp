# TurimApp

[![CI](https://github.com/Lozan-Amer/turimapp/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Lozan-Amer/turimapp/actions/workflows/ci.yml)

Appointment booking for small businesses, such as barbershops, beauticians and garages. Customers book
by themselves, at any hour, and the owner sees everything in one diary. The app is in Hebrew and runs in
the browser.

**Try it: [turimapp.web.app](https://turimapp.web.app)**

Final project in a Software Engineering course, by Lozan Amer and Saeed Khoury.

| A customer chooses a time | A customer's appointments | The owner's diary |
|---|---|---|
| <img src="docs/images/choose-time.png" width="240" alt="Choosing a day and a time for a haircut"> | <img src="docs/images/my-appointments.png" width="240" alt="Two appointments, with buttons to move or cancel each one"> | <img src="docs/images/owner-diary.png" width="240" alt="Three appointments for tomorrow in the owner's diary"> |

## What it does

**A business owner**
- sets the working hours of the week, with breaks
- adds services and how long each one takes
- sees the appointments of today and the next 13 days

**A customer**
- chooses a business, a service and a free time, up to 13 days ahead
- moves or cancels an appointment until 10:00 on its day, or until it starts if that is earlier

**The system**
- never gives the same time to two customers, even if they book at the same moment
- emails both sides after a booking, a move or a cancellation
- emails the customer a reminder at 20:00 on the evening before

Not in this version: WhatsApp messages, appointments that the owner adds by hand, and extending an
appointment that takes longer than planned.

## How it is built

```mermaid
flowchart LR
    app["App<br>Flutter web, Firebase Hosting"] -->|requests with a signed token| server["Server<br>Python, FastAPI, Cloud Run"]
    app -->|email and password| auth["Firebase Authentication"]
    server --> db[("PostgreSQL<br>Neon")]
    server -->|emails| brevo["Brevo"]
    scheduler["Cloud Scheduler"] -->|every evening at 20:00| server
```

The server checks every request again and decides what is allowed, so changing the app in a browser does
not get around a rule. It never sees passwords: Firebase checks them, and the server checks the token
that Firebase signed.

| Folder | What is in it |
|---|---|
| [`client/`](client/README.md) | the app: screens, design and calls to the server |
| [`server/`](server/README.md) | the API, the booking rules, the emails, and a list of all the endpoints |
| [`e2e/`](e2e/README.md) | a test that books an appointment in a real browser, from sign-up to email |
| [`infra/`](infra/README.md) | the environments, the deployment and the setup of the cloud |

## Run it on your computer

You need Python 3.13, Flutter 3.50.4, a Firebase project and a PostgreSQL database. The first-time setup
of the two settings files, `server/.env` and `client/config/dev.json`, is in the
[server](server/README.md#first-time) and [client](client/README.md#first-time) guides. Then, in two
terminals:

    cd server
    pip install -r requirements-dev.txt
    uvicorn app.main:app --reload --env-file .env

    cd client
    flutter pub get
    flutter run -d chrome --web-port 8080 --dart-define-from-file=config/dev.json

The API can be seen and tried at http://localhost:8000/docs.

## Tests and deployment

Every Pull Request runs the [CI](.github/workflows/ci.yml):

- **Server:** linter and 196 tests, against a real PostgreSQL. They cover 99% of the code.
- **Client:** linter and 81 tests. They cover 95% of the code.
- **System:** one booking from beginning to end, in a browser.

The numbers are from December 30, 2026. Every CI run shows the present ones.

After a merge to `main` the same checks run again. Only if all of them pass, the new version
[goes to the site](.github/workflows/deploy.yml) by itself.

## How we work

- Every change goes through a Pull Request.
- Branch, commit and PR names start with the Jira key, e.g. TUR-4.
- The other team member reviews before merge.
- Files that were written with the help of AI say so at the top.
- This repository is public, so it holds no passwords or keys.
