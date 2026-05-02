#!/usr/bin/env bash
# Enlaza kubectl a tu EKS (nombre en EKS_CLUSTER_NAME del .env). El usuario voclabs suele NO poder
# eks:DescribeCluster ni sts:AssumeRole(LabRole). Revisa GUIA.md si falla.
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

if [[ "${K8S_TARGET:-eks}" == "k3s" ]]; then
  echo "K8S_TARGET=k3s: no aplica EKS. Configura kubectl como en GUIA.md sección 6 (k3s-cluster)."
  exit 0
fi

CLUSTER="${EKS_CLUSTER_NAME:-practica-k8s}"
export AWS_DEFAULT_REGION="${AWS_REGION}"

CURRENT_ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
echo "Cuenta AWS de esta sesión: ${CURRENT_ACCOUNT}"

# Aviso: kubeconfig mezclado con cuenta de ejemplo 304450075728 (tutoriales viejos)
KCFG="${KUBECONFIG:-${HOME}/.kube/config}"
if [[ -f "${KCFG}" ]] && grep -q '304450075728' "${KCFG}" 2>/dev/null && [[ "${CURRENT_ACCOUNT}" != "304450075728" ]]; then
  echo "" >&2
  echo ">>> AVISO: ${KCFG} contiene ARNs de la cuenta de EJEMPLO 304450075728 (no es tu lab)." >&2
  echo ">>> Tu sesión es ${CURRENT_ACCOUNT}. Ese cluster NO es el tuyo: borra esos bloques o haz backup y" >&2
  echo ">>> deja solo un contexto del cluster creado en TU cuenta (${CURRENT_ACCOUNT})." >&2
  echo "" >&2
fi

# Opción 1: kubeconfig explícito (archivo solo con TU cluster)
if [[ -n "${KUBECONFIG_FILE:-}" && -f "${KUBECONFIG_FILE}" ]]; then
  export KUBECONFIG="${KUBECONFIG_FILE}"
  echo "Usando KUBECONFIG=${KUBECONFIG}"
  kubectl get nodes
  echo "Contexto: $(kubectl config current-context)"
  exit 0
fi

# Opción 2: asumir LabRole (muchas veces el lab lo deniega)
if [[ "${EKS_ASSUME_LAB_ROLE:-0}" == "1" ]]; then
  ACCT="${AWS_ACCOUNT_ID:-}"
  if [[ ! "${ACCT}" =~ ^[0-9]{12}$ ]]; then
    ACCT="${CURRENT_ACCOUNT}"
    echo "Usando Account desde STS: ${ACCT}"
  fi
  ROLE_ARN="arn:aws:iam::${ACCT}:role/LabRole"
  echo "Intentando sts:AssumeRole -> ${ROLE_ARN} ..."
  set +e
  LINE="$(aws sts assume-role \
    --role-arn "${ROLE_ARN}" \
    --role-session-name "examen-kubeconfig" \
    --duration-seconds 3600 \
    --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' \
    --output text 2>/dev/null)"
  AR=$?
  set -e
  if [[ "${AR}" -ne 0 || -z "${LINE}" ]]; then
    echo "" >&2
    echo "AssumeRole falló (el lab suele denegar sts:AssumeRole sobre LabRole desde voclabs)." >&2
    echo "Pon EKS_ASSUME_LAB_ROLE=0 en .env y sigue GUIA.md (consola EKS / YAML / otra máquina donde sí funcionara update-kubeconfig)." >&2
    exit 1
  fi
  IFS=$'\t' read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN <<< "${LINE}"
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
fi

echo "Conectando kubectl a cluster: ${CLUSTER} (region ${AWS_REGION})"
if ! aws eks update-kubeconfig --region "${AWS_REGION}" --name "${CLUSTER}"; then
  echo "" >&2
  echo "update-kubeconfig necesita eks:DescribeCluster. Si voclabs no lo tiene:" >&2
  echo "  1) Consola AWS → EKS → ${CLUSTER} → copia API server endpoint y CA (base64)." >&2
  echo "  2) cp k8s/.kube-console.env.example k8s/.kube-console.env  # edita valores" >&2
  echo "  3) ./k8s/build_kubeconfig_console.sh  # genera k8s/generated/kubeconfig-from-console.yaml" >&2
  echo "  4) export KUBECONFIG=\"\$(pwd)/k8s/generated/kubeconfig-from-console.yaml\" && kubectl get nodes" >&2
  echo "     o KUBECONFIG_FILE=... en .env y vuelve a ./k8s/kubeconfig.sh" >&2
  exit 1
fi

kubectl get nodes
echo "Contexto actual: $(kubectl config current-context)"
