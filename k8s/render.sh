#!/usr/bin/env bash
# Genera k8s/generated/*.yaml desde plantillas usando variables de .env en la raíz del repo.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${ROOT}/.env"
if [[ ! -f "${ENV_FILE}" ]]; then
  echo "No existe ${ENV_FILE}"
  exit 1
fi
set -a
# shellcheck disable=SC1091
source "${ENV_FILE}"
set +a

if [[ -z "${EXPEDIENTE:-}" ]]; then
  echo "ERROR: EXPEDIENTE vacío en .env. Los secretos los crea ./infrastructure/provision.sh con el nombre \"\${EXPEDIENTE}-examen2-*\" (p. ej. ...-examen2-sqs-queue-url)." >&2
  exit 1
fi

mkdir -p "${ROOT}/k8s/generated"

if ! command -v envsubst >/dev/null 2>&1; then
  echo "Falta el comando envsubst (paquete gettext). En Windows suele venir con Git Bash."
  exit 1
fi

: "${AWS_REGION:=us-east-1}"
: "${EKS_CLUSTER_NAME:=practica-k8s}"
export AWS_REGION EXPEDIENTE DOCKERHUB_USERNAME API_PUBLIC_BASE_URL AWS_ACCOUNT_ID EKS_CLUSTER_NAME

echo "Generando manifiestos con EXPEDIENTE=\"${EXPEDIENTE}\" (secretos esperados en AWS: \"${EXPEDIENTE}-examen2-*\")."
envsubst '${AWS_REGION} ${EXPEDIENTE} ${DOCKERHUB_USERNAME} ${API_PUBLIC_BASE_URL}' \
  < "${ROOT}/k8s/deploy.yaml.tpl" > "${ROOT}/k8s/generated/deploy.yaml"
envsubst '${AWS_REGION} ${AWS_ACCOUNT_ID} ${EKS_CLUSTER_NAME}' \
  < "${ROOT}/k8s/cluster.yaml.tpl" > "${ROOT}/k8s/generated/cluster.yaml"

# k3s en EC2 (./k3s-cluster): sin Amazon EKS; SG abre 30080 (NodePort del api).
if [[ "${K8S_TARGET:-eks}" == "k3s" ]]; then
  D="${ROOT}/k8s/generated/deploy.yaml"
  awk '
    /type: LoadBalancer/ && g == 0 { sub(/LoadBalancer/, "NodePort"); g = 1 }
    { print }
    /^      targetPort: 8000$/ && t == 0 { print "      nodePort: 30080"; t = 1 }
  ' "${D}" > "${D}.tmp" && mv "${D}.tmp" "${D}"
  echo "Nota: K8S_TARGET=k3s — Service api en NodePort 30080. API_PUBLIC_BASE_URL típico: http://<IP-publica-controller>:30080"
fi

echo "OK: k8s/generated/deploy.yaml y k8s/generated/cluster.yaml"
