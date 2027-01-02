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
| 3 | Minikube + Deployment + Service | ✅ done |
| 4 | ConfigMap, Secret, probes, resource limits | ✅ done |
| 5 | Scale, rolling update, rollback, crash debug | ✅ done |
| 6 | CI: pytest + gitleaks + Trivy | ✅ done |
| 7 | Helm chart + SHA-tagged GHCR image | ✅ done |
| 8 | Terraform: Budget alert, VPC, subnets, SGs | ✅ done |
| 9 | Terraform: EC2, private RDS MySQL, S3, IAM | ✅ done |
| 10 | k3s on EC2 via user_data | ✅ done |
| 11 | Helm deploy + Nginx + HTTPS live URL | ✅ done |
| 12 | GitHub Actions → AWS via OIDC | ⏸️ fix committed (awaiting AWS reactivation to re-apply & verify) |
| 13 | Full CD: push = deploy, rollback proof | ⏳ next |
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

## Run on Kubernetes with Minikube (Phase 3)

> Same manifests later go to k3s on AWS EC2 (Phases 10–11) — only the cluster changes.

```powershell
# 1) start the single-node local cluster (docker driver)
minikube start --driver=docker

# 2) build straight inside Minikube's Docker daemon (faster & more reliable on Windows
#    than copying the image with `minikube image load`; Phase 3 has no registry yet,
#    so the Deployment uses imagePullPolicy: Never)
& minikube -p minikube docker-env --shell powershell | Invoke-Expression
docker build -t kubepilot-ai-api:latest .

# 3) create the real local Secret (never commit secrets!), then apply manifests
kubectl apply -f k8s/namespace.yaml
kubectl -n kubepilot create secret generic kubepilot-db-secret --from-literal=DB_PASSWORD=<your-local-password>
kubectl apply -f k8s/configmap.yaml -f k8s/mysql-local.yaml -f k8s/deployment.yaml -f k8s/service.yaml

# 4) wait for 2 api pods + 1 mysql pod to become Ready
kubectl -n kubepilot rollout status deployment/kubepilot-api
kubectl -n kubepilot get pods -o wide

# 5) reach the ClusterIP Service from the laptop (use 8001 if Compose uses 8000)
kubectl -n kubepilot port-forward svc/kubepilot-api 8001:8000
# status page: http://127.0.0.1:8001/   Swagger UI: http://127.0.0.1:8001/docs
```

| File | What it does |
|---|---|
| `k8s/namespace.yaml` | namespace `kubepilot` — everything else lives inside it |
| `k8s/mysql-local.yaml` | local-only MySQL 8.4 Deployment + ClusterIP Service `mysql:3306` (AWS gets private RDS in Phase 9) |
| `k8s/configmap.yaml` | non-secret app config (`APP_ENV`, `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_NAME`) |
| `k8s/secret.example.yaml` | Secret template with dummy values only (real Secret created in-cluster) |
| `k8s/deployment.yaml` | `kubepilot-api` — 2 replicas, ConfigMap + Secret env, `/health` probes, CPU/memory limits |
| `k8s/service.yaml` | `kubepilot-api` — ClusterIP Service on port 8000, stable in-cluster DNS |

After changing a ConfigMap value used as an env var, run `kubectl -n kubepilot rollout restart deployment/kubepilot-api` so new pods load it.

## Deploy with Helm (Phase 7 — the real deploy path)

`k8s/` holds the raw manifests (learning proof). Real deploys use the Helm chart in
`helm/kubepilot/`, where the image tag and replica count are **values**, not hand-edited YAML —
so one command deploys any version and one command rolls it back.

```powershell
# 0) one-time: the chart replaces the raw app manifests, so remove them from the cluster
kubectl -n kubepilot delete deployment/kubepilot-api svc/kubepilot-api configmap/kubepilot-config

# 1) lint + render the chart locally (no cluster needed)
helm lint ./helm/kubepilot
helm template kubepilot ./helm/kubepilot --set image.tag=<git-sha>

# 2) install release "kubepilot" with an immutable SHA-tagged image
#    (on Minikube the image is built into the node, so pullPolicy=Never)
& minikube -p minikube docker-env --shell powershell | Invoke-Expression
docker build -t ghcr.io/kartikeysingh69/kubepilot-ai:sha-$(git rev-parse --short=7 HEAD) .
helm upgrade --install kubepilot ./helm/kubepilot -n kubepilot --create-namespace `
  --set image.tag=sha-$(git rev-parse --short=7 HEAD) --set image.pullPolicy=Never --wait

# 3) ship a new version, then roll it back
helm upgrade kubepilot ./helm/kubepilot -n kubepilot --set image.tag=sha-<new-sha> --set image.pullPolicy=Never --wait
helm history kubepilot -n kubepilot
helm rollback kubepilot 1 -n kubepilot --wait
```

| File | What it does |
|---|---|
| `helm/kubepilot/Chart.yaml` | chart metadata; `appVersion` is only a fallback for the image tag |
| `helm/kubepilot/values.yaml` | `replicaCount`, `image.repository`/`image.tag`, service, config, probes, resources |
| `helm/kubepilot/templates/_helpers.tpl` | name/label helpers + `kubepilot.image` (repository:tag, falls back to `appVersion`) |
| `helm/kubepilot/templates/deployment.yaml` | API Deployment — image, ConfigMap env, Secret ref, probes, resources |
| `helm/kubepilot/templates/service.yaml` | ClusterIP Service on port 8000 |
| `helm/kubepilot/templates/configmap.yaml` | non-secret config (`APP_ENV`, `DB_*`) — secrets stay in the cluster Secret |
| `helm/kubepilot/templates/NOTES.txt` | post-install hints (port-forward, upgrade, rollback) |

**Images:** CI (`.github/workflows/ci.yml` → job `push-ghcr`) publishes every green commit on `main` to
GHCR as `ghcr.io/kartikeysingh69/kubepilot-ai:<full-git-sha>` (plus `sha-<short>` and `latest` for humans).
Deploys always pin the SHA tag — never `latest`, because an immutable tag is what makes rollback exact.

Proof: [`docs/phase-7-verify.txt`](docs/phase-7-verify.txt) ·
[`docs/phase-8-verify.txt`](docs/phase-8-verify.txt) ·
[`docs/phase-8-budget.png`](docs/phase-8-budget.png) ·
[`docs/phase-9-verify.txt`](docs/phase-9-verify.txt) ·
[`docs/phase-10-verify.txt`](docs/phase-10-verify.txt) ·
[`docs/phase-11-verify.txt`](docs/phase-11-verify.txt) ·
[`docs/phase-11-live-https.png`](docs/phase-11-live-https.png) ·
[`docs/proof/PROOF.md`](docs/proof/PROOF.md) ·
[`docs/phase-12-verify.txt`](docs/phase-12-verify.txt) ·
[`docs/decisions.md`](docs/decisions.md)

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
[`docs/phase-3-verify.txt`](docs/phase-3-verify.txt) ·
[`docs/phase-4-verify.txt`](docs/phase-4-verify.txt) ·
[`docs/phase-5-verify.txt`](docs/phase-5-verify.txt) ·
[`docs/phase-6-verify.txt`](docs/phase-6-verify.txt) ·
[`docs/phase-6-blocked-pr.png`](docs/phase-6-blocked-pr.png) ·
[`docs/troubleshooting.md`](docs/troubleshooting.md) ·
notes: [`docs/learning-log.md`](docs/learning-log.md)
