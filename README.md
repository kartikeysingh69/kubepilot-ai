# KubePilot AI

A deliberately small **Task API (FastAPI + MySQL)** deployed the way a real company deploys
software — Docker, Kubernetes (Minikube locally, k3s on AWS EC2), Helm, Terraform, GitHub Actions
CI/CD with OIDC, monitoring, backups and an AI log-explainer.

The app is small on purpose. The main work is the DevOps around it.

> Built step by step in 16 small phases — one commit + push per phase.
> The plan and environment notes live in [`docs/setup.md`](docs/setup.md).

## Progress

| Phase | What | Status |
|---|---|---|
| 0 | Setup notes + `.gitignore` | ✅ done |
| 1 | FastAPI Task API + MySQL CRUD + tests | ✅ done |
| 2 | Docker image, Compose, status page | ✅ done |
| 3 | Minikube + Deployment + Service | ⏳ next |
| 4 | ConfigMap, Secret, probes, resource limits | ⬜ |
| 5 | Scale, rolling update, rollback, crash debug | ⬜ |
| 6 | CI: pytest + gitleaks + Trivy | ⬜ |
| 7 | Helm chart + SHA-tagged GHCR image | ⬜ |
| 8 | Terraform: Budget alert, VPC, subnets, SGs | ⬜ |
| 9 | Terraform: EC2, private RDS MySQL, S3, IAM | ⬜ |
| 10 | k3s on EC2 via user_data | ⬜ |
| 11 | Helm deploy + Nginx + HTTPS live URL | ⬜ |
| 12 | GitHub Actions → AWS via OIDC | ⬜ |
| 13 | Full CD: push = deploy, rollback proof | ⬜ |
| 14 | CloudWatch alarm + SNS + S3 backup/restore | ⬜ |
| 15 | HPA autoscaling + Gemini AI log explainer | ⬜ |
| 16 | README, demo video, cost proof, destroy | ⬜ |

## API

| Method | Path | Description |
|---|---|---|
| GET | `/` | Status page (API health, DB health, task counts) |
| GET | `/health` | Health probe — also checks DB connectivity |
| POST | `/tasks` | Create a task `{ "title": "...", "status": "todo" }` → 201 |
| GET | `/tasks` | List tasks (optional `?status=todo\|in_progress\|done`) |
| GET | `/tasks/{id}` | Single task (404 if missing) |
| PUT | `/tasks/{id}` | Update `title` and/or `status` |
| DELETE | `/tasks/{id}` | Delete a task |

`status` must be one of `todo`, `in_progress`, `done` — anything else returns 422.
Interactive docs (Swagger UI): `http://127.0.0.1:8000/docs`

## Run with Docker Compose (Phase 2 — local dev only)

> Production runs on Kubernetes (Minikube in Phase 3, k3s on AWS EC2 in Phases 10–11), not Docker Compose.

```powershell
# builds multi-stage non-root image, starts MySQL (internal network only) + API
docker compose up -d --build --wait
docker compose ps
```

- Status page: `http://127.0.0.1:8000/`
- Swagger UI: `http://127.0.0.1:8000/docs`
- Local test dependencies live in `requirements-dev.txt` (kept out of the Docker image).

## Run locally without Docker for the API (Phase 1)

```powershell
# 1) virtualenv + dev/test dependencies
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt

# 2) local MySQL in Docker (host port 3310 - 3306-3309 may be used by other projects)
docker run -d --name kubepilot-mysql `
  -e MYSQL_DATABASE=kubepilot `
  -e MYSQL_USER=kubepilot `
  -e MYSQL_PASSWORD=kubepilot_dev_pw `
  -e MYSQL_ROOT_PASSWORD=root_dev_pw `
  -p 3310:3306 mysql:8.4

# 3) local config (never committed)
Copy-Item .env.example .env    # then set DB_PORT=3310 in .env

# 4) tests
.\.venv\Scripts\python.exe -m pytest -v

# 5) run the API
.\.venv\Scripts\python.exe -m uvicorn app.main:app --port 8000
```

Tests run against in-memory SQLite (set via `DATABASE_URL` in `app/test_main.py`) so
`pytest` needs no MySQL. The real app always talks to MySQL using the `DB_*` env vars.

Proof: [`docs/phase-1-verify.txt`](docs/phase-1-verify.txt) ·
[`docs/phase-2-verify.txt`](docs/phase-2-verify.txt) ·
notes: [`docs/learning-log.md`](docs/learning-log.md)
