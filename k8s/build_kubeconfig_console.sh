#!/usr/bin/env bash
# Construye k8s/generated/kubeconfig-from-console.yaml sin llamar a eks:DescribeCluster.
# Requiere endpoint y CA copiados de la consola AWS → EKS → tu cluster.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_ENV="${ROOT}/k8s/.kube-console.env"
EXAMPLE="${ROOT}/k8s/.kube-console.env.example"

if [[ ! -f "${SRC_ENV}" ]]; then
  echo "Falta ${SRC_ENV}"
  echo "Copia: cp \"${EXAMPLE}\" \"${SRC_ENV}\""
  echo "Edita EKS_API_SERVER y EKS_CLUSTER_CA_DATA (consola EKS → pestaña del cluster)."
  exit 1
fi

set -a
# shellcheck disable=SC1091
source "${ROOT}/.env"
# shellcheck disable=SC1091
source "${SRC_ENV}"
set +a

if [[ -z "${EKS_API_SERVER:-}" || -z "${EKS_CLUSTER_CA_DATA:-}" ]]; then
  echo "EKS_API_SERVER y EKS_CLUSTER_CA_DATA deben estar definidos en ${SRC_ENV}"
  exit 1
fi

export CONTEXT_NAME="${EKS_CLUSTER_NAME:-practica-k8s}-console"
mkdir -p "${ROOT}/k8s/generated"

if ! command -v envsubst >/dev/null 2>&1; then
  echo "Falta envsubst (gettext)."
  exit 1
fi

export EKS_CLUSTER_NAME="${EKS_CLUSTER_NAME:-practica-k8s}"
export AWS_REGION="${AWS_REGION}"

envsubst '${EKS_API_SERVER}${EKS_CLUSTER_CA_DATA}${EKS_CLUSTER_NAME}${AWS_REGION}${CONTEXT_NAME}' \
  < "${ROOT}/k8s/kubeconfig.console.yaml.tpl" > "${ROOT}/k8s/generated/kubeconfig-from-console.yaml"

OUT="${ROOT}/k8s/generated/kubeconfig-from-console.yaml"
echo "OK: ${OUT}"
echo "Prueba:"
echo "  export KUBECONFIG=\"${OUT}\""
echo "  kubectl get nodes"
echo "En .env (entre comillas si la ruta tiene espacios):"
echo "  KUBECONFIG_FILE=\"${OUT}\""
