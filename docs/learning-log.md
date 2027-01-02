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

## Day 2 — Phase 3: Minikube + Deployment + Service

**What I built:** the same Docker image, now running on a real Kubernetes cluster (Minikube, docker driver)
in its own namespace `kubepilot`: a Deployment with 2 replicas of `kubepilot-api`, a ClusterIP Service in
front of them, and — for local runs only — a MySQL 8.4 Deployment + Service so the API has a database.

**Key files (`k8s/`):**
- `k8s/namespace.yaml` — namespace `kubepilot`. Everything else is created inside it, so `kubectl -n kubepilot get all` shows exactly this project and `kubectl delete ns kubepilot` cleans up everything.
- `k8s/deployment.yaml` — `kubepilot-api`, `replicas: 2`, `imagePullPolicy: Never` (there is no registry yet, the image lives inside the Minikube node), `containerPort: 8000`, and env vars (`DB_HOST=mysql`, …) written inline **on purpose**.
- `k8s/service.yaml` — `kubepilot-api` ClusterIP Service: port 8000 → targetPort 8000, selector `app: kubepilot-api`. Pods come and go; the Service name is the stable address.
- `k8s/mysql-local.yaml` — local-only MySQL 8.4 Deployment + ClusterIP Service named `mysql` (that is why `DB_HOST=mysql`). On AWS this is replaced by private-subnet RDS in Phase 9.

**Why a Service when Pods already have IPs:** Pod IPs change on every restart/rollout. The Service gives one
stable DNS name (`kubepilot-api.kubepilot.svc.cluster.local`) and load-balances across whichever Pods are Ready.
Deployment (not a bare Pod) because we want 2 copies, self-healing and later zero-downtime rolling updates.

**How I reached it from my laptop:** the Service is `ClusterIP` (cluster-internal only), so
`kubectl -n kubepilot port-forward svc/kubepilot-api 8000:8000` tunnels a local port to it for testing.

**Gotchas I hit:**
- `minikube image build -t kubepilot-ai-api:latest .` failed on Windows/docker driver with
  `failed to read dockerfile: open Dockerfile: no such file or directory` — the Windows build-context path is not
  visible to the node's Docker daemon.
- `minikube image load kubepilot-ai-api:latest` (the copy-into-the-node workaround) ran for 13+ minutes and
  wedged the node: `kubectl` started returning `TLS handshake timeout` and even `docker exec minikube` hung.
  Fix: `docker restart minikube` then `minikube start --driver=docker` to re-create the apiserver tunnel.
- First `kubectl apply` right after `minikube start` failed with
  `error validating data: failed to download openapi … Client.Timeout exceeded` — the apiserver was still
  warming up. Waiting a few seconds and re-running the same `kubectl apply` worked (nothing was half-created).
- **What finally worked:** build inside the node's own Docker daemon — no image copy at all:
  ```powershell
  & minikube -p minikube docker-env --shell powershell | Invoke-Expression   # sets DOCKER_HOST=tcp://127.0.0.1:<port>
  docker build -t kubepilot-ai-api:latest .
  ```

**Interview questions this phase answers:**
1. Deployment vs Pod vs ReplicaSet? (Deployment = desired state + rollouts/rollbacks; it owns a ReplicaSet which owns Pods. Pods are disposable.)
2. Why a Service if Pods have IPs? (Pod IPs are ephemeral; the Service is a stable DNS name + load balancer over Ready Pods.)
3. Why `imagePullPolicy: Never` here? (no registry in Phase 3 — the image is built straight into the node. From Phase 7 the image comes from GHCR tagged with the git SHA, so the policy changes.)
4. Why 2 replicas? (self-healing + no downtime during rolling updates — proven in Phase 5.)

## Day 2 — Phase 4: ConfigMap, Secret, probes, resource limits

**What I built:** moved non-secret config into `k8s/configmap.yaml`, added a dummy-only template
`k8s/secret.example.yaml` (real Secret created imperatively with `kubectl create secret`, never
in Git), added readiness + liveness probes on `/health`, and set CPU/memory requests & limits on
both `kubepilot-api` and `mysql`.

**Key concepts:**
- **ConfigMap vs Secret:** ConfigMap = non-secret settings (`APP_ENV`, `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_NAME`). Secret = sensitive values (`DB_PASSWORD`, later `GEMINI_API_KEY`). Real Secrets live only in the cluster (and `k8s/secret.yaml` is gitignored).
- **Env var ConfigMap reload:** patching a ConfigMap does NOT change env vars inside an already-running pod — verified `OLD_POD` stayed `minikube` until `kubectl rollout restart`, after which `NEW_POD` printed `minikube-v2`.
- **Readiness vs Liveness probe:** Readiness controls **traffic** (Service won't route requests to an unready pod). Liveness controls **restarts** (kubelet kills & restarts a stuck container).
- **Requests vs Limits:** Requests = guaranteed minimum for scheduling. Limits = hard ceiling (exceeding memory limit triggers `OOMKilled`).

**Gotchas I hit:**
- When `mysql-local.yaml` restarted with limits, the new API pod failed startup with `Connection refused` until MySQL finished initializing; readiness kept old API pods serving traffic safely.
- Under laptop CPU/RAM load, tight `timeoutSeconds: 3` on `livenessProbe` hit `context deadline exceeded`, and kubelet killed + restarted the container automatically. Good interview point: keep liveness lightweight in large prod clusters.

**Day 2 teach-back questions (answer without looking):**
1. Pod delete karne par wapas kyun aaya?
2. Liveness aur readiness probe me farak kya hai?
3. Secret Git me kyun nahi rakhte?

## Day 3 — Phase 5: Scale, rolling update, rollback, crash debug

**What I practiced:** operated Kubernetes instead of just installing it — scaled `2 → 4 → 2`,
did a zero-downtime rolling update (`latest → v2`) while polling `/health` continuously,
intentionally deployed a crashing image (`:broken`), diagnosed `CrashLoopBackOff` from logs +
describe, and rolled back cleanly with `kubectl rollout undo`.

**Proof highlights (`docs/phase-5-verify.txt`):**
- **Scale `2 → 4 → 2`:** `4/4 Running` in 14s, back to `2/2 Running` in 5s.
- **Rolling update zero-downtime:** `63/63` requests returned `200 OK` (`failed=0`) during the rollout.
- **`CrashLoopBackOff` debug:** old healthy `v2` pods kept serving traffic while the broken pod hit `Exit Code: 1` (`BackOff`). `kubectl logs <pod> --previous` showed `FATAL: simulated crash - missing required startup config`.
- **Rollback:** `kubectl rollout undo deployment/kubepilot-api` immediately restored `kubepilot-ai-api:v2` and terminated the broken pod. `rollout history` showed revisions `1–9`.

**Gotchas I hit:**
- Minikube's default **2 GiB** container limit hit `96.33%` RAM and `210%` CPU during 4-replica scaling (`NodeNotReady`, `etcdserver: request timed out`). Stopping KubePilot Compose + `docker update --memory 3584m --memory-swap 4608m minikube` + restarting dropped RAM to `54.8%` and CPU to `49%`. Same lesson as EC2 `t2.micro` vs `t3.small`!

**Interview questions this phase answers:**
1. Rolling update vs recreate? (Rolling replaces pods gradually so healthy old pods stay up — zero downtime; recreate kills everything first.)
2. How do you debug `CrashLoopBackOff`? (`kubectl get pods`, `kubectl logs <pod> --previous`, `kubectl describe pod <pod>` for Exit Code + Events, check ConfigMap/Secret/image tag.)
3. What if a bad image deploys in prod? (Readiness keeps old pods serving; run `kubectl rollout undo` — or `helm rollback` once packaged in Phase 7.)

## Day 3 — Phase 6: CI pipeline (pytest + gitleaks + Trivy)

**What I built:** `.github/workflows/ci.yml` on branch `feature/ci`, opened PR #1 and merged to `main` (`815ea91`).
Three parallel gates:
- `pytest` — Python 3.12, installs `requirements-dev.txt`, runs `pytest -v`.
- `gitleaks` — `fetch-depth: 0` to scan **full Git history** (not just the latest commit).
- `docker-build-and-trivy` — builds SHA-tagged image `kubepilot-ai-api:${{ github.sha }}` and scans with Trivy (`CRITICAL,HIGH`, `ignore-unfixed: true`, `exit-code: 1`).

**Security detail:** pinned `aquasecurity/trivy-action@v0.36.0` (clean release after the March 2026 `CVE-2026-33634` supply-chain incident that affected tags `<= v0.34.2`), and Node 24 actions (`checkout@v6`, `setup-python@v7`, `gitleaks-action@v3`).

**Local verification (`docs/phase-6-verify.txt`):**
- `pytest -v`: 6/6 passed.
- `gitleaks` (Docker): 14 commits scanned, `no leaks found`.
- `trivy` (Docker): Debian 13.8 (87 pkgs) = 0, Python packages = 0 fixable `CRITICAL/HIGH`.

**Gotcha (logged in `docs/troubleshooting.md`):**
- GitHub Actions runs #1–#3 queued briefly (`Waiting for a runner`). Pinning `ubuntu-24.04` cleared on `CI #4` (`e55105f`) — all 3 jobs (`pytest`, `gitleaks`, `docker-build-and-trivy`) passed **GREEN**!

**Blocked PR gate proof:**
- Enabled classic Branch Protection on `main` requiring `pytest`, `gitleaks`, and `docker-build-and-trivy`.
- Opened PR #2 (`test/ci-gate-proof` → `main`) with an intentional `assert 1 == 2` failure: `gitleaks` (13s) and `docker-build-and-trivy` (49s) passed, `pytest` (22s) **FAILED**, and **Merge pull request** was disabled! Screenshot saved in `docs/phase-6-blocked-pr.png`.

**Interview questions this phase answers:**
1. CI vs CD? (CI = automatic test + secret scan + build + vulnerability scan on every push/PR; CD = automatic deploy + health check + rollback, built in Phases 12–13.)
2. Why `fetch-depth: 0` for gitleaks? (Without full history, gitleaks only scans the latest commit and misses secrets leaked in older commits.)
3. Why branch protection + required status checks? (Prevents broken/vulnerable code or leaked secrets from ever reaching `main`.)

## Day 3 — Phase 7: Helm chart + versioned image on GHCR

**What I built:** packaged the app as a real Helm chart (`helm/kubepilot/`) and taught CI to publish a
SHA-tagged image to GHCR (`ghcr.io/kartikeysingh69/kubepilot-ai:<git-sha>`), so a deploy is one command
with an explicit version, and going back is one command too.

**Chart layout:**
- `Chart.yaml` — `version: 0.1.0` (the packaging) and `appVersion: "1.0.0"` (the app). CI overrides the image tag, so `appVersion` is only a fallback.
- `values.yaml` — everything that changes per environment: `replicaCount`, `image.repository` / `image.tag` / `pullPolicy`, `service`, `config` (ConfigMap data), `existingSecret`, probes, resources.
- `templates/_helpers.tpl` — `kubepilot.fullname`, `kubepilot.labels`, `kubepilot.selectorLabels`, `kubepilot.image` (prints `repository:tag`, tag falls back to `.Chart.AppVersion`).
- `templates/deployment.yaml` / `service.yaml` / `configmap.yaml` — the same objects as `k8s/`, but templated from values instead of copy-pasted YAML.
- `templates/NOTES.txt` — printed after `helm install/upgrade`: port-forward, upgrade and rollback commands, plus a warning if the DB Secret is missing (uses `lookup` to check the cluster).

**Why Helm instead of raw manifests:** raw YAML means editing the image tag by hand in Git, no record of what was deployed, and rollback = editing files again. Helm keeps every release as a numbered **revision** (values + rendered manifests) in cluster Secrets, so `helm history` is the audit trail and `helm rollback <n>` re-applies an old revision exactly.

**Image tagging:** the workflow job `push-ghcr` runs only on `push` to `main` and only after `pytest`, `gitleaks`, `docker-build-and-trivy` pass. It pushes `:<full-sha>`, `:sha-<short>` and `:latest` — but deploys always pin the SHA tag, because an immutable tag is what makes a rollback land on exactly the same code.

**Key concepts I can now explain:**
- **Template + values** — `helm template` renders plain YAML locally, so you can read exactly what will be applied (`--set image.tag=...` overrides `values.yaml`).
- **Release vs revision** — the release is the named install (`kubepilot`); each install/upgrade/rollback adds a revision.
- **`helm rollback` vs `kubectl rollout undo`** — `rollout undo` only rewinds a Deployment's pod template; `helm rollback` restores the whole release (Deployment + Service + ConfigMap + values) to a previous revision.
- **`imagePullPolicy`** — `Never` on Minikube (image built into the node's Docker daemon), `IfNotPresent` with the GHCR SHA tag everywhere else.

**Local verification (`docs/phase-7-verify.txt`):** `helm lint` clean, `helm template` renders, `helm install` → revision 1 (`sha-7eacd1b`), `helm upgrade` → revision 2 (`sha-7eacd1b-v2`), `helm rollback kubepilot 1` → revision 3 (`Rollback to 1`), pods 2/2 Running and `/health` = `ok` after the rollback.

**Gotchas I hit:**
- Helm was not installed yet — `winget install Helm.Helm` gave **Helm v4.3.3**, and the PATH change only applies to a **new shell** (the current terminal kept saying `helm: not recognized`).
- The raw manifests (`deployment/kubepilot-api`, `svc/kubepilot-api`, `configmap/kubepilot-config`) already owned those objects in the namespace; the chart's ConfigMap is also named `kubepilot-config`, so I deleted the raw objects first — a chart must own what it manages.
- Release name `kubepilot` + chart name `kubepilot` → the `kubepilot.fullname` helper collapses to just `kubepilot`, so `helm history kubepilot` and `kubectl -n kubepilot get deploy kubepilot` line up.
- `helm rollback --wait` sits in `pending-rollback` until the replacement pods pass their readiness probe (the old pods keep serving meanwhile — same safety net as Phase 5).

**Interview questions this phase answers:**
1. Why Helm instead of `kubectl apply`? (parameterised + versioned releases: one command per version, `helm history` audit trail, `helm rollback` restores the whole release, values per environment — dev/Minikube vs k3s/AWS.)
2. Why tag images with the git SHA and never deploy `latest`? (`latest` is mutable — you cannot tell what code is running and a rollback becomes a guess; a SHA tag is immutable and traceable to one commit.)
3. Helm vs `kubectl rollout undo`? (rollout undo rewinds one Deployment's pod template; Helm tracks the entire release — Deployment + Service + ConfigMap + values — across revisions.)

## Day 4 — Phase 8: AWS Budget alert + Terraform VPC networking

**What I built:** created the AWS Budget alert **first** (`kubepilot-monthly-budget`, `$5/mo`, email
alerts at `$1` / `$4` actual and `$5` forecasted), bootstrapped a hardened private S3 bucket for
Terraform state with **native S3 lockfile (`use_lockfile = true`)**, and applied a FREE network-only
VPC stack in `ap-south-1` (Mumbai):
- VPC `10.0.0.0/16` (`vpc-0ed751fb903dc8020`) + Internet Gateway
- 1 public subnet (`10.0.1.0/24`, `ap-south-1a`) for EC2 k3s host
- 2 private subnets (`10.0.11.0/24`, `ap-south-1a`; `10.0.12.0/24`, `ap-south-1b`) for RDS (needs >= 2 AZs), **no route to 0.0.0.0/0, no NAT Gateway**
- Security groups: `ec2-sg` (SSH 22 only from owner `/32` IP, HTTP 80, HTTPS 443) and `rds-sg` (MySQL 3306 **only from `ec2-sg`**)

**Safety hygiene:** `terraform.tfvars` (owner IP), `backend.hcl` (bucket name with account ID), and `*.tfstate*` are all gitignored. `variables.tf` validates `my_ip_cidr` must end in `/32` and cannot be `0.0.0.0/0`.

**Gotcha I hit:**
- AWS Security Group descriptions reject `>` and `'` characters — fixed `"->"` to `"to"` and `"Kartik's"` to `"owner"`.
- Security reminder: local AWS CLI was configured with `:root` keys; production best practice is an IAM admin user with MFA and deleting root access keys.

**Interview questions this phase answers:**
1. Public vs private subnet? (Public routes `0.0.0.0/0` to an Internet Gateway; private has only the local VPC route — RDS stays unreachable from the internet.)
2. Why no NAT Gateway? (NAT costs ~$32+/month plus data charges even when idle; not needed for our single-EC2 k3s + private RDS setup.)
3. What is Terraform state & why lock it? (State maps Terraform code to real AWS resource IDs; locking with `use_lockfile = true` stops two concurrent runs from corrupting state — no DynamoDB table needed on Terraform >= 1.10.)

## Day 4 — Phase 9: EC2, private RDS MySQL, S3 backups, least-privilege IAM

**What I built:** full cloud stack as code in `ap-south-1` (Mumbai):
- `terraform/ec2.tf` — Ubuntu 24.04 LTS `t3.small` in the public subnet, `20 GB gp3` encrypted disk, **IMDSv2 required**, **2 GB persistent `/swapfile`** (`t2.micro` would OOM with k3s), Ed25519 key pair (private key outside repo).
- `terraform/rds.tf` — private RDS MySQL `8.4.13` (`db.t3.micro`, matching local Compose/Minikube 8.4!), `publicly_accessible = false`, encrypted, across both private subnets (`ap-south-1a` + `ap-south-1b`), password via sensitive var in gitignored `terraform.tfvars`.
- `terraform/s3_iam.tf` — private encrypted versioned S3 backups bucket (14-day expiry) + **least-privilege IAM role `kubepilot-ec2-role`** allowing ONLY `ListBucket`/`GetObject`/`PutObject`/`DeleteObject` on that single backups bucket.

**Isolation proof (`docs/phase-9-verify.txt`):**
- From laptop (internet): port `3306` → **`TimeoutError timed out` (BLOCKED)**.
- From EC2 (`ec2-sg`): port `3306` → **`10.0.11.162:3306 succeeded!`** + authenticated MySQL `8.4.13` (`active_db: kubepilot`).
- Swap verified (`2.0Gi /swapfile`), IMDSv2 IAM role verified (`kubepilot-ec2-role`).

**Interview questions this phase answers:**
1. Why keep the DB in a private subnet? (Even if a password leaks, attackers on the internet cannot reach TCP 3306 — defense in depth.)
2. IAM Role vs IAM User/access keys on EC2? (Roles deliver short-lived auto-rotated credentials via IMDSv2 — zero static keys stored on disk!)
3. Why `t3.small` + 2 GB swap instead of `t2.micro`? (k3s + system pods + app pods exceed 1 GiB RAM and get OOM-killed.)

## Day 5 — Phase 10: k3s cluster on EC2 via `user_data` + EKS decision

**What I built:** extracted EC2 bootstrap into `terraform/user_data.sh` (swap + diagnostic tools +
k3s with `--disable=traefik` + secure `chmod 600` kubeconfig for `ubuntu`), replaced only the EC2
instance (`i-0ccdc315bd7e7703e`, `13.127.2.174`; RDS untouched), and wrote `docs/decisions.md`.

**Proof highlights (`docs/phase-10-verify.txt`):**
- `cloud-init status: done` (100% automated on boot).
- Node `ip-10-0-1-236` **`Ready`** (`v1.37.4+k3s1`, Ubuntu 24.04.5 LTS).
- All `kube-system` pods Running (`coredns`, `local-path-provisioner`, `metrics-server` — 0 restarts).
- `kubectl top nodes`: `52m CPU (2%)`, `899Mi / 1.9Gi RAM (47%)` + `2.0Gi` swap!
- Ports `80`/`443` free for host Nginx (Phase 11); new EC2 reaches private RDS `10.0.11.162:3306`.

**Interview questions this phase answers:**
1. Why k3s instead of EKS? (Saves ~$73/mo control-plane fee; same Helm chart & manifests run on EKS later.)
2. Minikube vs k3s vs EKS? (Minikube = laptop learning cluster; k3s = lightweight real single/multi-node k8s binary; EKS = AWS managed HA control plane.)
3. Why `--disable=traefik`? (Saves RAM and keeps ports 80/443 free for host Nginx + Let's Encrypt TLS.)

## Day 5 — Phase 11: Helm deploy to k3s + Nginx + HTTPS live URL

**What I built:** deployed `helm/kubepilot/` with `values-prod.yaml` onto EC2 k3s pulling the real
public GHCR image `ghcr.io/kartikeysingh69/kubepilot-ai:sha-9913e9d`, configured host Nginx as a
reverse proxy to `127.0.0.1:30080` (`NodePort`, blocked externally by EC2 SG), and issued a real
**Let's Encrypt TLS certificate** for **`https://13-127-2-174.sslip.io`** with automatic HTTP→HTTPS `301` redirect.

*(Used free `sslip.io` DNS pointing to `13.127.2.174` because DuckDNS logged out at CAPTCHA; identical Nginx/certbot config works with DuckDNS or any custom domain.)*

**Proof highlights (`docs/phase-11-verify.txt`, `docs/phase-11-live-https.png`):**
- `kubepilot` pods **`2/2 Running`** (`0` restarts), `GET /health` returns `{"status":"ok","db":"ok"}`.
- `dig +short 13-127-2-174.sslip.io` → `13.127.2.174`; `http://` → `301` to `https://`.
- Real HTTPS CRUD wrote 2 tasks straight into private RDS MySQL `8.4.13`.
- Laptop external probes: **RDS `3306` BLOCKED**, **EC2 `30080` BLOCKED** — only Nginx `80`/`443` are public!

**Day 5 teach-back questions (answer without looking):**
1. EKS kyun nahi liya?
2. Request browser se pod tak kaise jaati hai? (DNS → HTTPS 443 Nginx TLS → `127.0.0.1:30080` NodePort → k3s Service → Ready Pod → private RDS `10.0.11.162:3306`!)
3. DB internet se kyun nahi khulta?

## Day 6 — Phase 12: GitHub Actions OIDC (no static AWS keys)

**What I built:** Terraform `github_oidc.tf` (GitHub OIDC provider + IAM role
`kubepilot-github-actions-deploy` with read-only EC2/STS policy and trust restricted to `main`
branch ONLY) + `.github/workflows/oidc-check.yml` (`aws-actions/configure-aws-credentials@v6`).

**Best real-world debugging catch of the project:**
- Initial OIDC run (`53180634561`) failed with `Not authorized to perform sts:AssumeRoleWithWebIdentity`.
- AWS **CloudTrail (`ap-south-1`)** revealed GitHub's **immutable numeric-ID `sub` claim**:
  `repo:kartikeysingh69@299786174/kubepilot-ai@1513494822:ref:refs/heads/main`.
- Fixed the trust policy to pin that exact ID string with `StringEquals` (stronger against rename-hijacking!). Pending `terraform apply` + green workflow re-run once AWS access resumes (account Free plan ended `2027-01-02`).

**Interview questions this phase answers:**
1. Why are static AWS access keys dangerous? (They never expire; one leak compromises the account permanently until rotated.)
2. How does OIDC federation work? (GitHub mints a short-lived signed JWT → AWS STS validates it against the OIDC provider + trust policy `aud`/`sub` → returns temporary credentials that expire in 1 hour.)
3. What did you lock down in the trust policy? (`aud = sts.amazonaws.com` and exact `sub` pinned to this repo's numeric IDs + `refs/heads/main` — PRs, forks, and other branches are denied.)

## Day 3 — Git identity fix

Confirmed local git config: `user.name = Kartikey Singh`, `user.email = mrkartikeysingh69@gmail.com`. Remote is `https://github.com/kartikeysingh69/kubepilot-ai.git`. Stored Git credential is for `kartikeysingh69`. No commits rewritten; old commits keep their previous author.
