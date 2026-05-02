#!/bin/bash
set -euxo pipefail

echo "==== user-data worker (k3s) ===="

sudo systemctl stop apparmor || true
sudo systemctl disable apparmor || true

sudo apt-get update -y
sudo apt-get upgrade -y
sudo apt-get install -y curl ca-certificates gnupg lsb-release

curl -sfL https://get.k3s.io | \
K3S_URL="https://${controller_ip}:6443" \
K3S_TOKEN="${cluster_token}" \
bash

sleep 5
sudo systemctl status k3s --no-pager || true
