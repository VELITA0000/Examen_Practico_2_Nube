#!/usr/bin/env bash
# Crea RDS PostgreSQL, S3, SQS, SNS y secretos en Secrets Manager. Lee variables desde .env en la raíz del repo.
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
export AWS_DEFAULT_REGION="${AWS_REGION}"

PREFIX="${EXPEDIENTE}-examen2"
BUCKET="${EXPEDIENTE}-esi3898k-examen2"
QUEUE_NAME="${PREFIX}-receipts"
TOPIC_NAME="${PREFIX}-notas"

s3_bucket_accessible() {
  aws s3api head-bucket --bucket "${BUCKET}" --region "${AWS_REGION}" 2>/dev/null
}

# Reintentos por OperationAborted / propagación; tras mb exitoso, espera hasta que head-bucket responda.
ensure_s3_bucket() {
  if s3_bucket_accessible; then
    echo "Bucket ya existe: ${BUCKET}"
    return 0
  fi
  local i w
  for i in 1 2 3 4 5 6; do
    echo "S3: intento de creación ${i}/6 → aws s3 mb s3://${BUCKET}"
    if aws s3 mb "s3://${BUCKET}" --region "${AWS_REGION}"; then
      echo "S3: mb OK; esperando head-bucket (hasta ~30 s)..."
      for ((w = 1; w <= 15; w++)); do
        if s3_bucket_accessible; then
          echo "S3: bucket creado y confirmado."
          return 0
        fi
        sleep 2
      done
      echo "AVISO: mb devolvió éxito pero head-bucket no respondió a tiempo; puede ser latencia regional." >&2
      return 0
    fi
    if s3_bucket_accessible; then
      echo "S3: bucket ya accesible (propagación u operación concurrente)."
      return 0
    fi
    if [[ "${i}" -lt 6 ]]; then
      echo "S3: reintento en 8 s..." >&2
      sleep 8
    fi
  done
  echo "AVISO: no se pudo crear el bucket tras 6 intentos (permisos s3:CreateBucket, nombre global, etc.)." >&2
  return 1
}

put_secret() {
  local name="$1" val="$2"
  if aws secretsmanager describe-secret --secret-id "${name}" --region "${AWS_REGION}" >/dev/null 2>&1; then
    aws secretsmanager put-secret-value --secret-id "${name}" --secret-string "${val}" --region "${AWS_REGION}" >/dev/null
    echo "Secret actualizado: ${name}"
  else
    aws secretsmanager create-secret --name "${name}" --secret-string "${val}" --region "${AWS_REGION}" >/dev/null
    echo "Secret creado: ${name}"
  fi
}

echo "=== RDS PostgreSQL (${RDS_INSTANCE_ID}) ==="
if aws rds describe-db-instances \
  --db-instance-identifier "${RDS_INSTANCE_ID}" \
  --region "${AWS_REGION}" >/dev/null 2>&1; then
  echo "La instancia RDS ya existe; se espera a que esté available..."
else
  echo "Creando instancia RDS (si falla, revisa el mensaje de AWS abajo)..."
  if ! aws rds create-db-instance \
    --db-instance-identifier "${RDS_INSTANCE_ID}" \
    --db-instance-class db.t3.micro \
    --engine postgres \
    --master-username "${RDS_MASTER_USER}" \
    --master-user-password "${RDS_MASTER_PASSWORD}" \
    --allocated-storage 20 \
    --db-name "${RDS_DB_NAME}" \
    --publicly-accessible \
    --region "${AWS_REGION}"; then
    echo "ERROR: create-db-instance falló. No existe la instancia y no se pudo crear (permisos, cuota, contraseña RDS, etc.)." >&2
    exit 1
  fi
fi

if ! aws rds wait db-instance-available \
  --db-instance-identifier "${RDS_INSTANCE_ID}" \
  --region "${AWS_REGION}"; then
  echo "ERROR: la instancia ${RDS_INSTANCE_ID} no existe o no llegó a estado available." >&2
  exit 1
fi

RDS_ENDPOINT="$(aws rds describe-db-instances \
  --db-instance-identifier "${RDS_INSTANCE_ID}" \
  --region "${AWS_REGION}" \
  --query 'DBInstances[0].Endpoint.Address' --output text)"
RDS_SG="$(aws rds describe-db-instances \
  --db-instance-identifier "${RDS_INSTANCE_ID}" \
  --region "${AWS_REGION}" \
  --query 'DBInstances[0].VpcSecurityGroups[0].VpcSecurityGroupId' --output text)"

aws ec2 authorize-security-group-ingress \
  --group-id "${RDS_SG}" --protocol tcp --port 5432 \
  --cidr "${RDS_INGRESS_CIDR}" --region "${AWS_REGION}" 2>/dev/null || true

echo "RDS endpoint: ${RDS_ENDPOINT}"

echo "=== S3 bucket ${BUCKET} ==="
ensure_s3_bucket || true

echo "=== SQS ${QUEUE_NAME} ==="
QUEUE_URL="$(aws sqs get-queue-url --queue-name "${QUEUE_NAME}" --region "${AWS_REGION}" --query QueueUrl --output text 2>/dev/null || true)"
if [[ -z "${QUEUE_URL}" || "${QUEUE_URL}" == "None" ]]; then
  QUEUE_URL="$(aws sqs create-queue --queue-name "${QUEUE_NAME}" --region "${AWS_REGION}" \
    --attributes VisibilityTimeout=300,ReceiveMessageWaitTimeSeconds=20 --query QueueUrl --output text)"
fi
echo "SQS: ${QUEUE_URL}"

echo "=== SNS ${TOPIC_NAME} ==="
TOPIC_ARN="$(aws sns create-topic --name "${TOPIC_NAME}" --region "${AWS_REGION}" --query TopicArn --output text)"
SUBS="$(aws sns list-subscriptions-by-topic --topic-arn "${TOPIC_ARN}" --region "${AWS_REGION}" --query 'Subscriptions[].Endpoint' --output text)"
if [[ "${SUBS}" != *"${SNS_NOTIFY_EMAIL}"* ]]; then
  aws sns subscribe --topic-arn "${TOPIC_ARN}" --protocol email \
    --notification-endpoint "${SNS_NOTIFY_EMAIL}" --region "${AWS_REGION}" >/dev/null || true
  echo "Revisa el correo para confirmar la suscripción SNS."
fi
echo "SNS ARN: ${TOPIC_ARN}"

echo "=== Secrets Manager (${PREFIX}-*) ==="
put_secret "${PREFIX}-db-host" "${RDS_ENDPOINT}"
put_secret "${PREFIX}-db-user" "${RDS_MASTER_USER}"
put_secret "${PREFIX}-db-password" "${RDS_MASTER_PASSWORD}"
put_secret "${PREFIX}-db-name" "${RDS_DB_NAME}"
put_secret "${PREFIX}-s3-bucket" "${BUCKET}"
put_secret "${PREFIX}-sqs-queue-url" "${QUEUE_URL}"
put_secret "${PREFIX}-sns-topic-arn" "${TOPIC_ARN}"

if ! aws s3api head-bucket --bucket "${BUCKET}" --region "${AWS_REGION}" 2>/dev/null; then
  echo "" >&2
  echo "ERROR: el bucket S3 «${BUCKET}» no existe (o no es accesible con tu sesión AWS)." >&2
  echo "Sin él, pdf-generator responde 500 con NoSuchBucket. Terraform de k3s-cluster NO crea este bucket." >&2
  echo "Créalo y vuelve a ejecutar este script (actualiza secretos y valida al final):" >&2
  echo "  aws s3 mb s3://${BUCKET} --region ${AWS_REGION}" >&2
  exit 1
fi

echo ""
echo "Listo. Siguiente: ./infrastructure/db.sh schema   (requiere psql)"
echo "Opcional:     ./infrastructure/db.sh seed"
