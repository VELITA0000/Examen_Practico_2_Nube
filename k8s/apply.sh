#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"${ROOT}/k8s/render.sh"
kubectl apply -f "${ROOT}/k8s/generated/deploy.yaml"
echo "kubectl get svc -n examen2 api"
