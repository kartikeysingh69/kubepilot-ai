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

## Day 1 — Phase 2: Docker image, Compose, status page

**What I built:** containerized the FastAPI app with a multi-stage, slim, non-root `Dockerfile`,
added `docker-compose.yml` (local dev only: `api` + internal-only `mysql:8.4`), split test deps
into `requirements-dev.txt`, and added a clean HTML/CSS/JS status page at `/`.

**Key files:**
- `Dockerfile` — Stage 1 (`builder`) installs runtime packages into `/opt/venv`; Stage 2 (`runtime`) copies only `/opt/venv` + `app/`, runs as `appuser` (uid `10001`), and adds a Python `HEALTHCHECK` on `/health` (no `curl` in slim images).
- `.dockerignore` — keeps `.git`, `.venv`, `.env`, `_demo`, `docs`, and `app/test_*.py` out of the build context and runtime image.
- `docker-compose.yml` — local dev only (production runs on Kubernetes). `db` has NO host `ports:` so MySQL stays reachable only inside the Compose network. `api` waits for `db` to be healthy (`condition: service_healthy`). Both services use `restart: unless-stopped`.
- `app/static/` (`index.html`, `styles.css`, `app.js`) — served at `/`, calls `/health` and `/tasks` every 10s, uses `textContent` (safe from XSS).
- `app/main.py` — logs full DB error stack trace server-side in `/health` and returns a generic `{"status": "degraded", "db": "error"}` to clients instead of leaking internal exception names.

**Gotchas I hit:**
- When Docker Desktop restarted, `api` kept restarting with `Name or service not known` for `db` because `db` did not have `restart: unless-stopped`. Adding it fixed startup after restarts.
- Intentional wrong `DB_PASSWORD` test failed cleanly with MySQL error `1045 Access denied for user 'kubepilot'@...` in container logs.

**Day 1 teach-back questions (answer without looking):**
1. Docker kyun? (same image runs identically on laptop, CI, and EC2 — eliminates "works on my machine", plus image vs container, layers, multi-stage, non-root).
2. Compose production me kyun nahi? (single host only, no self-healing across nodes, no rolling updates with zero downtime, no HPA autoscaling — production uses Kubernetes).
3. Env variable se config kyun? (same image works in local/Compose/k3s/AWS, secrets never baked into Git or Docker images).
