#!/bin/bash
set -euxo pipefail

echo "==== user-data controller (k3s) ===="

if command -v sestatus >/dev/null 2>&1; then
  sudo setenforce 0 || true
  sudo sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config || true
fi

sudo systemctl stop apparmor || true
sudo systemctl disable apparmor || true

sudo apt-get update -y
sudo apt-get upgrade -y
sudo apt-get install -y curl ca-certificates gnupg lsb-release

TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/public-ipv4)

echo "[k3s] public ip $PUBLIC_IP"

curl -sfL https://get.k3s.io | \
INSTALL_K3S_EXEC="server --token ${cluster_token} --tls-san $PUBLIC_IP" \
bash

sleep 5
sudo systemctl status k3s --no-pager || true

mkdir -p /home/ubuntu/.kube
sudo cp /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
sudo chown -R ubuntu:ubuntu /home/ubuntu/.kube/config
chmod 600 /home/ubuntu/.kube/config

if ! grep -q 'KUBECONFIG=.*/.kube/config' /home/ubuntu/.bashrc 2>/dev/null; then
  echo 'export KUBECONFIG=$HOME/.kube/config' >> /home/ubuntu/.bashrc
fi

UBUNTU_HOME="/home/ubuntu"
PROFILE_FILE="$UBUNTU_HOME/.profile"
touch "$PROFILE_FILE"
chown ubuntu:ubuntu "$PROFILE_FILE"

if ! grep -q "Load bashrc if present" "$PROFILE_FILE" 2>/dev/null; then
  cat << 'PROFILEEOF' >> "$PROFILE_FILE"

# Load bashrc if present
if [ -f "$HOME/.bashrc" ]; then
  . "$HOME/.bashrc"
fi
PROFILEEOF
fi
chown ubuntu:ubuntu "$PROFILE_FILE"
