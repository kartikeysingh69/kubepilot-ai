# KubePilot AI — Setup Notes & Project Plan

KubePilot AI is a small Task API (FastAPI + MySQL) deployed the way a real company deploys
software: Docker, Kubernetes (Minikube locally, k3s on AWS EC2), Helm, Terraform, GitHub Actions
CI/CD with OIDC, monitoring, backups and one AI log-explainer feature.

The app is deliberately small. The main work is the DevOps around it, built honestly in
16 small phases — one commit + push per phase.

## Machine / tool versions

| Tool | Version | Notes |
|---|---|---|
| OS | Windows 11 | local dev machine |
| Python | 3.12.1 | `python --version` |
| pip | 23.2.1 | |
| Git | 2.49.0.windows.1 | |
| Docker | 29.6.1 | Docker Desktop, Linux containers |
| kubectl | v1.36.1 | |
| Minikube | v1.38.1 | Phase 3 |
| Terraform | v1.17.2 | Phase 8 |
| AWS CLI | 2.35.14 | Phase 8 |
| Helm | v4.3.3 | installed with `winget install Helm.Helm` in Phase 7 |
| GitHub CLI (`gh`) | not installed | repo will be created manually on github.com |

## Before Phase 1 checklist

- [x] Git, Python 3.11+, Docker Desktop, kubectl, Minikube, Terraform, AWS CLI installed
- [ ] GitHub: new **public** repo `kubepilot-ai` under `kartikeysingh69` — completely empty
      (no auto README, no .gitignore — first commit is ours)
- [ ] AWS account ready, region **ap-south-1 (Mumbai)**, billing alert email confirmed
      (nothing created yet — Terraform comes in Phase 8)
- [ ] Gemini API key ready (free tier) — stored only in local `.env` / Kubernetes Secret, never in Git

## Local database for development

This laptop already has other projects using host ports 3306-3309, so for local runs the
KubePilot MySQL container is exposed on host port **3310** (container port is still 3306):

```powershell
docker run -d --name kubepilot-mysql `
  -e MYSQL_DATABASE=kubepilot `
  -e MYSQL_USER=kubepilot `
  -e MYSQL_PASSWORD=kubepilot_dev_pw `
  -e MYSQL_ROOT_PASSWORD=root_dev_pw `
  -p 3310:3306 mysql:8.4
```

Local `.env` (gitignored) points the app at it. `.env.example` only holds dummy values.
Phase 2 replaces this manual container with `docker-compose.yml`.

## 16-phase plan (one commit + push per phase)

| Phase | What gets built | Commit message |
|---|---|---|
| 0 | Setup notes + .gitignore | `docs: add setup notes and project plan` |
| 1 | FastAPI Task API + MySQL CRUD + pytest | `feat: add FastAPI task API with MySQL CRUD and tests` |
| 2 | Dockerfile (multi-stage, non-root), Compose, status page | `feat: dockerize app with multi-stage build and compose for local dev` |
| 3 | Minikube + Deployment + Service | `feat(k8s): add namespace, deployment and service for Minikube` |
| 4 | ConfigMap, Secret template, probes, resources | `feat(k8s): add configmap, secret template, probes and resource limits` |
| 5 | Scale, rolling update, rollback, crash debug proof | `docs(k8s): add scaling, rolling update, rollback and crash debug proof` |
| 6 | CI: pytest + gitleaks + Trivy gates | `ci: add pytest, gitleaks and Trivy gates on every push` |
| 7 | Helm chart + SHA-tagged GHCR image | `feat(helm): package app as Helm chart with SHA-tagged GHCR image` |
| 8 | Terraform: Budget alert, VPC, subnets, security groups | `infra: add Terraform VPC with public/private subnets and security groups` |
| 9 | EC2, private RDS MySQL, S3, IAM | `infra: add EC2, private RDS MySQL, S3 backups bucket and least-privilege IAM` |
| 10 | k3s on EC2 via user_data | `infra: install k3s on EC2 via user_data and document EKS decision` |
| 11 | Helm deploy + Nginx + HTTPS live URL | `feat: deploy to k3s on AWS with Nginx reverse proxy and HTTPS` |
| 12 | GitHub Actions → AWS via OIDC (no static keys) | `ci: authenticate GitHub Actions to AWS with OIDC, no static keys` |
| 13 | Full CD: push = deploy, bad deploy rolls back | `ci: add full CD pipeline with health check and rollback proof` |
| 14 | CloudWatch alarm + SNS email + CronJob S3 backup/restore | `feat: add CloudWatch SNS alert and CronJob S3 backup with restore test` |
| 15 | HPA autoscaling + Gemini AI log explainer | `feat: add HPA autoscaling and Gemini AI log explainer` |
| 16 | README, diagram, demo, cost proof, destroy | `docs: complete README with architecture, decisions, screenshots and demo` |

## Hard rules (never break)

- No secrets in Git, ever: no AWS keys, no Gemini key, no DB password. Only `.env.example` with dummy values.
- GitHub Actions authenticates to AWS with **OIDC** — no static AWS access keys anywhere.
- Cost guardrails: AWS Budget alert first (Phase 8), no NAT Gateway, no EKS, EC2 `t3.small` minimum.
- SSH open only to Kartik's own IP. MySQL port 3306 never open to the internet.
- Honest history: small real commits, no backdated/fake commits, never one big upload.
- Stuck more than 45 minutes on one error → write it in `docs/troubleshooting.md`, commit, ask for help.

## Local preview demo

`_demo/` is a temporary interactive preview of the final system (kept **out** of Git via
`.gitignore`). It was only used to check the look & feel before Phase 1 started.
