#!/usr/bin/env bash
# Genera k8s/generated/cluster.yaml desde .env. Opcionalmente ejecuta eksctl (muchas cuentas
# tipo voclabs deniegan eks:DescribeClusterVersions y eksctl falla en tu laptop).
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

if ! [[ "${AWS_ACCOUNT_ID:-}" =~ ^[0-9]{12}$ ]]; then
  echo "En .env define AWS_ACCOUNT_ID (12 dígitos), p. ej.:"
  echo "  aws sts get-caller-identity --query Account --output text"
  exit 1
fi

"${ROOT}/k8s/render.sh"
YAML="${ROOT}/k8s/generated/cluster.yaml"
echo "YAML del cluster: ${YAML}"

if [[ "${RUN_EKSCTL_CREATE:-0}" != "1" ]]; then
  echo ""
  echo "No se ejecutó eksctl (RUN_EKSCTL_CREATE distinto de 1 en .env)."
  echo ""
  echo "Con usuario voclabs del Learner Lab, la política IAM suele tener DENY explícito a"
  echo "eks:DescribeClusterVersions (y otras APIs EKS). eksctl create NO funcionará en tu"
  echo "PC con esas credenciales; no es un error del YAML del repo."
  echo ""
  echo "Qué hacer: que el profesor/tecnología del curso te indique cómo obtener un cluster"
  echo "EKS (otra sesión, consola, cuenta distinta) o usa el que ya exista. Este YAML sirve"
  echo "solo si en algún entorno SÍ tengas permiso EKS."
  echo ""
  echo "NO uses en Git Bash de Windows:  eksctl ... -f ~/cluster.yaml"
  echo "  (~ apunta a C:/Users/<tu_usuario>, no a CloudShell). En la nube, abre CloudShell en"
  echo "  el navegador, sube el archivo allí y entonces ~/cluster.yaml sí es válido allí."
  echo ""
  echo "Sin APIs de EKS: K8S_TARGET=k3s en .env y Terraform en ./k3s-cluster/ (ver GUIA.md)."
  echo "  (Kubernetes ligero en EC2; ver GUIA.md)."
  exit 0
fi

if ! command -v eksctl >/dev/null 2>&1; then
  echo "RUN_EKSCTL_CREATE=1 pero falta eksctl en PATH."
  exit 1
fi

echo "Creando cluster con eksctl (varios minutos)..."
eksctl create cluster -f "${YAML}"
echo "Listo. Conecta kubectl: ./k8s/kubeconfig.sh"
