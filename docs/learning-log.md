# Learning Log

My own notes, phase by phase — written in my words so I can explain everything in an
interview without looking at the code.

## Day 1 — Phase 1: FastAPI Task API + MySQL + tests

**What I built:** a small Task API (`/health`, `POST/GET/PUT/DELETE /tasks`) on FastAPI.
Data goes into a real MySQL 8.4 table `tasks(id, title, status, created_at)`.
DB host/port/user/password/name come only from environment variables (`.env` locally, gitignored).

**Files I understand:**
- `app/config.py` — settings loaded from env vars (pydantic-settings). `DATABASE_URL` can override the `DB_*` fields (used by tests).
- `app/database.py` — SQLAlchemy engine + session. MySQL URL is built with `URL.create` (safe for special chars in passwords). SQLite (tests) uses a single shared connection (`StaticPool`).
- `app/models.py` — `Task` table: `id` PK auto-increment, `title` varchar(160), `status` varchar(20) default `todo`, `created_at` datetime default now().
- `app/schemas.py` — Pydantic input/output models. `status` is a `Literal["todo", "in_progress", "done"]`, so a wrong status gets HTTP 422 automatically. Title is stripped and cannot be empty.
- `app/main.py` — the routes. `get_db` dependency gives one DB session per request; missing task → 404.
- `app/test_main.py` — 5 tests. `DATABASE_URL=sqlite+pysqlite:///:memory:` is set BEFORE importing the app, so pytest needs no MySQL.

**Why tests use SQLite but the app uses MySQL:** tests stay fast and need no server; the ORM code path is the same. MySQL behaviour is verified separately with curl + `docker exec ... mysql` (see `docs/phase-1-verify.txt`).

**Interview questions this phase answers:**
1. What is REST and how did you map CRUD to HTTP methods/status codes? (POST 201, GET 200, PUT 200, DELETE 200, missing → 404, bad input → 422)
2. Why keep DB credentials in environment variables instead of code? (12-factor config, same image/config works locally, in Kubernetes, on AWS; secrets never in Git)
3. Why is the DB session a FastAPI dependency (`get_db`)? (one session per request, auto-closed, easy to override in tests)

**Gotchas I hit:**
- Host ports 3306–3309 were already used by other local projects → KubePilot MySQL container runs on host port **3310**.
- `pytest` warning about httpx/starlette TestClient — harmless notice, tests still pass.
