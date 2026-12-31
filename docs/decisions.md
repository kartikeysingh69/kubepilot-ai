# Architecture Decisions — KubePilot AI

Real engineering trade-offs behind this project, explained simply so every choice is defensible in interviews.

## 1. Why k3s on EC2 instead of Amazon EKS?
- **Cost:** Amazon EKS charges **~$73/month just for the control plane** before running a single worker node. Single-node **k3s** on EC2 `t3.small` runs real, CNCF-conformant Kubernetes (Deployments, Services, Probes, HPA, CronJobs, Helm releases, built-in `metrics-server`) with **$0 control-plane fee**.
- **Portability:** Because our app uses standard Kubernetes manifests (`k8s/`) and a standard Helm chart (`helm/kubepilot/`), **the exact same chart runs on EKS later** — only the cluster endpoint/storage class changes.
- **Disabled Traefik (`--disable=traefik`):** Frees RAM and leaves host ports `80`/`443` clean for host Nginx + Let's Encrypt TLS (Phase 11).

## 2. Why `t3.small` + 2 GB swap instead of `t2.micro`?
- `t2.micro` only has `1 GiB` RAM, which gets OOM-killed running k3s + CoreDNS + `metrics-server` + app pods.
- `t3.small` (`2 GiB` RAM) + `2 GiB` persistent `/swapfile` stays stable and responsive, and `terraform destroy` stops billing whenever paused.

## 3. Why private-subnet RDS MySQL and NO NAT Gateway?
- RDS sits across two private subnets (`ap-south-1a` + `ap-south-1b`) with `publicly_accessible = false`. Its Security Group accepts TCP `3306` **only from the EC2 Security Group** — proven blocked from the public internet.
- A NAT Gateway costs **~$32+/month** plus data charges even when idle. Our single-EC2 architecture has no private-subnet workloads that need outbound internet access, so skipping NAT keeps cost near zero.

## 4. Why S3 native lockfile (`use_lockfile = true`) instead of DynamoDB?
- On Terraform `>= 1.10` (`v1.17.2` here), S3 supports native state locking via `.tflock` objects directly inside the encrypted versioned state bucket — zero extra DynamoDB table to manage or pay for.

## 5. Why SHA-tagged GHCR images and Helm (never only `latest`)?
- `latest` is mutable — rollbacks become guesswork and you cannot tell which commit is running.
- Every green `main` push publishes an immutable commit-SHA tag (`ghcr.io/kartikeysingh69/kubepilot-ai:<git-sha>`); Helm tracks every release revision so `helm rollback` restores the exact previous code and config.

## 6. Why GitHub Actions OIDC instead of static AWS keys? *(Phase 12)*
- Static `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` secrets never expire and leak permanently if exposed.
- OIDC issues short-lived STS tokens scoped strictly to this repo's `main` branch.

## 7. Deliberately NOT included (scope guardrail)
- EKS, ArgoCD/GitOps, service mesh (Istio/Linkerd), Kafka, multi-node HA, cert-manager, and a full Prometheus/Grafana stack on EC2.
- These are overkill for a focused 8-day portfolio build on a small EC2 instance and would add cost/complexity without strengthening core understanding. Next step for real production scale: move the exact same Helm chart onto multi-AZ EKS with managed Prometheus/Grafana and ArgoCD.
