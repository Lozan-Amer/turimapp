# TurimApp server (Python API)

FastAPI and PostgreSQL. Firebase Authentication keeps the emails and passwords. This server only
checks the signed token that Firebase gives to a signed-in user, so it needs no Firebase secret.

## First time

1. Install Python 3.13 and PostgreSQL.
2. Create two databases: `turimapp` for the app and `turimapp_test` for the tests, which delete their tables.
3. Copy `.env.example` to `.env` and fill it in. Never commit `.env`.
4. `pip install -r requirements-dev.txt`

## Run

    uvicorn app.main:app --reload --env-file .env

Open http://localhost:8000/docs to see and try the API. The tables are created at startup.

## Endpoints

| Endpoint | What it does | Answers |
|---|---|---|
| `GET /health` | says that the server is up | 200 |
| `GET /me` | my profile | 200, 401 not signed in, 404 no profile yet |
| `POST /me` | creates my profile: name, and `owner` or `customer` | 201, 401, 409 already exists, 422 wrong input |

To protect a new endpoint, take `UserId` (any signed-in user) or `require_role(Role.OWNER)` from
`app/auth.py`. A signed-in user with the wrong role gets 403.

## Checks

    ruff check .
    ruff format --check .
    pytest --cov=app

The tests connect to `postgres:postgres@localhost:5432/turimapp_test`. If your password is
different, set `TEST_DATABASE_URL`.
