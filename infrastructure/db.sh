#!/usr/bin/env bash
# Aplica esquema o semilla en RDS usando .env (endpoint vía AWS CLI).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a
# shellcheck disable=SC1091
source "${ROOT}/.env"
set +a
export AWS_DEFAULT_REGION="${AWS_REGION}"
export PGPASSWORD="${RDS_MASTER_PASSWORD}"

ENDPOINT="$(aws rds describe-db-instances \
  --db-instance-identifier "${RDS_INSTANCE_ID}" \
  --region "${AWS_REGION}" \
  --query 'DBInstances[0].Endpoint.Address' --output text)"

cmd="${1:-}"
case "${cmd}" in
  schema)
    psql -h "${ENDPOINT}" -U "${RDS_MASTER_USER}" -d "${RDS_DB_NAME}" -f "${ROOT}/infrastructure/schema.sql"
    echo "Esquema aplicado."
    ;;
  seed)
    psql -h "${ENDPOINT}" -U "${RDS_MASTER_USER}" -d "${RDS_DB_NAME}" -f "${ROOT}/infrastructure/seed.sql"
    echo "Semilla aplicada."
    ;;
  *)
    echo "Uso: $0 schema|seed"
    exit 1
    ;;
esac
