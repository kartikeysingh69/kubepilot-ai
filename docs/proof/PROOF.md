# KubePilot AI — Archived Live Deployment Proof

> **One-line summary:** KubePilot AI is a deliberately small Task/Notes API (FastAPI + MySQL) deployed with production-style DevOps: Docker, Kubernetes (Minikube & k3s on AWS), Helm, Terraform, GitHub Actions CI (with secret & vulnerability gates), private RDS MySQL, S3 backups, least-privilege IAM, Nginx reverse proxy, and Let's Encrypt HTTPS.

## Live URLs & Proof Dates

| Item | Value |
|---|---|
| **Live Status Page URL** | `https://13-127-2-174.sslip.io` |
| **Health Endpoint URL** | `https://13-127-2-174.sslip.io/health` |
| **Swagger API Docs URL** | `https://13-127-2-174.sslip.io/docs` |
| **Live proof captured** | `2026-12-31T19:26Z` (`2027-01-01 00:56 IST`) — screenshot & full networking proof |
| **Latest live `/health` check** | `2027-01-01T18:05:39Z` (`2027-01-01 23:35:39 IST`) — `{"status":"ok","db":"ok"}` |
| **Archive check date** | `2027-01-02 13:18 IST` — site **already unreachable** after AWS Free plan ended (`curl exit 28`, AWS CLI `AuthFailure`) |
| **AWS upgrade deadline** | **2 April 2027** (to decide between upgrading the account vs letting it close) |

> **Honesty note:** `live-status-page.png` and all `"ok"` responses in `health-check.txt` are genuine captures from **2026-12-31 / 2027-01-01** while the AWS deployment was live. When checked again on **2027-01-02 13:18 IST**, the live EC2/HTTPS endpoint had already stopped responding, so no new live AWS `/docs` screenshot could be captured (and no local screenshot was substituted). `terraform destroy` has **NOT** been run and nothing has been deleted.

## Files in `docs/proof/`

- [`health-check.txt`](health-check.txt) — last verified live `/health`, `/tasks`, HTTP `301` redirect, Let's Encrypt cert details, blocked port checks, plus the `2027-01-02` post-expiry status check.
- [`live-status-page.png`](live-status-page.png) — real Chrome screenshot of `https://13-127-2-174.sslip.io` (`API: OK`, `DATABASE: OK`, `TASKS TOTAL: 2` — `todo: 1`, `done: 1`), captured `2027-01-01 00:56 IST` (copy of [`docs/phase-11-live-https.png`](../phase-11-live-https.png)).

### Related Proof Already Saved in `docs/`

- [`docs/phase-6-blocked-pr.png`](../phase-6-blocked-pr.png) — GitHub PR #2 blocked by required `pytest` gate (`gitleaks` & `Trivy` passed).
- [`docs/phase-8-budget.png`](../phase-8-budget.png) — AWS Budgets alert (`kubepilot-monthly-budget`, `$5.00/mo`, Healthy).
- [`docs/phase-1-verify.txt`](../phase-1-verify.txt) through [`docs/phase-11-verify.txt`](../phase-11-verify.txt) — step-by-step verification logs for every completed phase.
- [`docs/decisions.md`](../decisions.md) — why k3s over EKS (~$73/mo saved), no NAT Gateway, immutable SHA tags, scope guardrails.

## HTTPS Certificate Details (Let's Encrypt)

- **Certificate Name:** `13-127-2-174.sslip.io`
- **Issuer:** Let's Encrypt (Certbot `2.9.0`, `nginx` plugin)
- **Domains:** `13-127-2-174.sslip.io`
- **Expiry Date:** `2027-03-31 18:27:01+00:00` (`VALID: 89 days` at issuance)
- **Auto-renewal:** `certbot.timer` systemd timer enabled
- **HTTP → HTTPS:** `HTTP/1.1 301 Moved Permanently` → `https://13-127-2-174.sslip.io/`

## What Was Built (Phases 0–11 Live + Phase 12 In Progress)

- **FastAPI App + MySQL CRUD (`app/`):** `/health`, `/`, `/docs` (Swagger UI), `POST/GET/PUT/DELETE /tasks`, 6 `pytest` tests, env-based config.
- **Docker (`Dockerfile`, `docker-compose.yml`):** multi-stage slim `python:3.12-slim` image, non-root user (`appuser`, UID `10001`), Python `HEALTHCHECK`, Compose for local dev only.
- **GitHub Actions CI (`.github/workflows/ci.yml`):** runs `pytest`, `gitleaks` (full Git history, `fetch-depth: 0`), Docker build, and `Trivy` vulnerability scan (`CRITICAL,HIGH`, `aquasecurity/trivy-action@v0.36.0`) with branch protection on `main` (PR #2 blocked proof saved).
- **Helm Chart (`helm/kubepilot/`):** templated Deployment, Service (`ClusterIP` locally / `NodePort 30080` on EC2), ConfigMap, Secret reference, probes, CPU/memory limits, `helm upgrade` & `helm rollback` tested on Minikube.
- **GHCR Image:** immutable commit-SHA-tagged image published by CI (`ghcr.io/kartikeysingh69/kubepilot-ai:sha-9913e9d`, public package).
- **Terraform AWS Infrastructure (`terraform/`, `ap-south-1`):**
  - AWS Budget alert (`$5.00/mo`, early alert at `$1`) + hardened S3 remote state backend (`use_lockfile = true`).
  - VPC (`10.0.0.0/16`), 1 public subnet, 2 private subnets across 2 AZs, Internet Gateway, route tables (**no NAT Gateway**), Security Groups.
  - EC2 `t3.small` (Ubuntu 24.04 LTS, `20 GB gp3` encrypted, IMDSv2 required, **2 GB `/swapfile`**).
  - Private RDS MySQL `8.4.13` (`db.t3.micro`, `publicly_accessible = false`, encrypted).
  - S3 backups bucket (private, versioned, AES256, 14-day expiry) + least-privilege IAM role (`kubepilot-ec2-role`).
- **k3s Kubernetes on EC2 (`terraform/user_data.sh`):** single-node k3s `v1.37.4+k3s1` installed automatically via `user_data` (`--disable=traefik`, built-in `metrics-server`, `chmod 600` kubeconfig), running 2/2 healthy API replicas.
- **Nginx Reverse Proxy + Let's Encrypt HTTPS:** proxies `443` TLS → `http://127.0.0.1:30080` with `301` redirect from port `80`.
- **Phase 12 (In Progress — not yet verified green):** Terraform created the GitHub OIDC provider & role (`kubepilot-github-actions-deploy`); CloudTrail caught GitHub's numeric-ID `sub` claim format, and the fix is pending re-apply once AWS access is active again. (Phases 13–15 not started yet.)

## Security Highlights

- **Private Database:** RDS MySQL has `publicly_accessible = false` and lives in two private subnets with no route to `0.0.0.0/0` and no NAT Gateway.
- **Blocked Ports (verified from public internet):**
  - TCP **`3306`** (RDS MySQL): **BLOCKED** (`TimeoutError`) — allowed only from the EC2 Security Group (`10.0.11.162:3306`).
  - TCP **`30080`** (k3s NodePort): **BLOCKED** (`TimeoutError`) — reachable only via localhost Nginx on EC2.
- **Public Surface:** Only ports **`80`** (301 redirect to HTTPS) and **`443`** (Let's Encrypt TLS) are open publicly; SSH **`22`** is restricted to the owner's `/32` IP only.
- **Zero Secrets in Git:** `.env`, `terraform.tfvars`, `backend.hcl`, `*.tfstate*`, `k8s/secret.yaml`, and SSH private keys are excluded from Git. `gitleaks` scans full repository history.
- **Least-Privilege IAM + IMDSv2:** EC2 enforces IMDSv2 and its IAM role allows access only to the single KubePilot backups S3 bucket.

## Architecture Diagram

```text
  User / Browser / curl
           |
           |  HTTPS :443 (TLS via Let's Encrypt; HTTP :80 -> 301 redirect)
           v
  +-------------------------------------------------------------------+
  | AWS VPC (10.0.0.0/16, ap-south-1) — Terraform, NO NAT Gateway     |
  |                                                                   |
  |  [Public Subnet: 10.0.1.0/24]            [2 Private Subnets]      |
  |  +----------------------------------+    10.0.11.0/24 (1a)        |
  |  | EC2 t3.small + 2 GB swap         |    10.0.12.0/24 (1b)        |
  |  | SG: 80/443 open, 22 owner /32    |    +---------------------+  |
  |  |   (30080 NOT open externally!)   |    | RDS MySQL 8.4.13    |  |
  |  |                                  |    | db.t3.micro         |  |
  |  |  Nginx (443 TLS -> :30080)       |    | publicly_accessible |  |
  |  |          |                       |    |   = false           |  |
  |  |          v                       |    | SG: 3306 ONLY from  |  |
  |  |  k3s Kubernetes (v1.37.4)        |    |     EC2 SG          |  |
  |  |  Helm release: kubepilot         |--->| (3306 BLOCKED from  |  |
  |  |  Service NodePort :30080         |    |  the internet!)     |  |
  |  |  Deployment: 2/2 API pods        |    +---------------------+  |
  |  |  (FastAPI + probes + limits)     |                             |
  |  +----------------------------------+    [S3 Backups Bucket]      |
  |       |                                  Private, AES256,         |
  |       +--- IMDSv2 IAM Role ------------> versioned, 14d expiry    |
  +-------------------------------------------------------------------+

  GitHub Actions CI (pytest + gitleaks + Docker build + Trivy scan)
           |
           v
  GHCR (ghcr.io/kartikeysingh69/kubepilot-ai:sha-9913e9d, public)
           |
           +--> pulled by k3s Deployment via Helm
```
