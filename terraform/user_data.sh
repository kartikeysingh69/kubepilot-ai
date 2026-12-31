#!/usr/bin/env bash
set -euxo pipefail

# 1) 2 GB persistent swapfile (prevents OOM pressure on EC2 t3.small)
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# 2) Basic diagnostic tools (mysql-client to verify private RDS connectivity)
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y mysql-client netcat-openbsd curl jq

# 3) Install single-node k3s (lightweight real Kubernetes, built-in metrics-server).
#    --disable=traefik frees ports 80/443 and RAM because Phase 11 uses host Nginx + Let's Encrypt.
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --disable=traefik" sh -

# Wait until kubeconfig exists and the local node registers
until [ -f /etc/rancher/k3s/k3s.yaml ]; do sleep 2; done
until /usr/local/bin/k3s kubectl get nodes >/dev/null 2>&1; do sleep 2; done

# 4) Secure kubeconfig for ubuntu user (keep /etc/rancher/k3s/k3s.yaml mode 600, NOT world-readable 644)
mkdir -p /home/ubuntu/.kube
cp /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
chown -R ubuntu:ubuntu /home/ubuntu/.kube
chmod 600 /home/ubuntu/.kube/config
if ! grep -q 'KUBECONFIG=' /home/ubuntu/.bashrc; then
  echo 'export KUBECONFIG=/home/ubuntu/.kube/config' >> /home/ubuntu/.bashrc
fi

# Note: k3s systemd unit runs automatically on every reboot.
