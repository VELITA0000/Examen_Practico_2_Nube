import json
import logging
import os
import time
from decimal import Decimal

import boto3
import httpx

from app.db import get_conn
from app.secrets_helper import get_secret_string

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("receipt-worker")

REGION = os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION") or "us-east-1"


def queue_url() -> str:
    return get_secret_string(os.environ["SECRET_ID_SQS_QUEUE_URL"]).strip()


def pdf_service_url() -> str:
    return os.environ["PDF_GENERATOR_URL"].rstrip("/")


def notifier_url() -> str:
    return os.environ["NOTIFIER_URL"].rstrip("/")


def fetch_nota_payload(nota_id: int) -> dict:
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """SELECT n.*, c.razon_social, c.nombre_comercial, c.rfc, c.email, c.telefono,
                   df.domicilio AS domicilio_facturacion, de.domicilio AS domicilio_envio
                   FROM notas_venta n
                   JOIN clientes c ON n.cliente_id = c.id
                   JOIN domicilios_clientes df ON n.direccion_facturacion_id = df.id
                   JOIN domicilios_clientes de ON n.direccion_envio_id = de.id
                   WHERE n.id = %s""",
                (nota_id,),
            )
            nota = cur.fetchone()
            if not nota:
                raise ValueError(f"Nota {nota_id} no encontrada")
            cur.execute(
                """SELECT cn.cantidad, cn.precio_unitario, cn.importe, p.nombre AS producto_nombre
                   FROM contenido_nota cn JOIN productos p ON cn.producto_id = p.id
                   WHERE cn.nota_id = %s ORDER BY cn.id""",
                (nota_id,),
            )
            lineas = cur.fetchall()
    n = dict(nota)

    def dec(x):
        if isinstance(x, Decimal):
            return float(x)
        return x

    payload = {
        "folio": n["folio"],
        "rfc": n["rfc"],
        "razon_social": n["razon_social"],
        "nombre_comercial": n.get("nombre_comercial") or "",
        "email": n.get("email") or "",
        "telefono": n.get("telefono") or "",
        "domicilio_facturacion": n["domicilio_facturacion"],
        "domicilio_envio": n["domicilio_envio"],
        "total_nota": dec(n.get("total_nota")),
        "lineas": [
            {
                "producto_nombre": str(l["producto_nombre"]),
                "cantidad": int(l["cantidad"]),
                "precio_unitario": dec(l["precio_unitario"]),
                "importe": dec(l["importe"]),
            }
            for l in lineas
        ],
    }
    return payload


def process_message(body: str) -> None:
    data = json.loads(body)
    nota_id = int(data["nota_id"])
    logger.info("Procesando nota_id=%s", nota_id)
    payload = fetch_nota_payload(nota_id)
    with httpx.Client(timeout=120.0) as client:
        r = client.post(f"{pdf_service_url()}/generate", json=payload)
        r.raise_for_status()
        pdf_resp = r.json()
    s3_key = pdf_resp["s3_key"]
    hora_envio = pdf_resp["hora_envio"]
    rfc = payload["rfc"]
    folio = payload["folio"]
    email = payload.get("email") or ""
    notify_body = {
        "s3_key": s3_key,
        "rfc_cliente": rfc,
        "folio": folio,
        "hora_envio": hora_envio,
        "email_cliente": email,
    }
    with httpx.Client(timeout=60.0) as client:
        r2 = client.post(f"{notifier_url()}/notify", json=notify_body)
        r2.raise_for_status()
    logger.info("Flujo completado nota_id=%s", nota_id)


def run_loop() -> None:
    logger.info("Arranque worker region=%s", REGION)
    sqs = boto3.client("sqs", region_name=REGION)
    q = queue_url()
    logger.info("Escuchando cola SQS")
    while True:
        resp = sqs.receive_message(
            QueueUrl=q,
            MaxNumberOfMessages=1,
            WaitTimeSeconds=20,
            VisibilityTimeout=300,
        )
        for msg in resp.get("Messages", []):
            receipt = msg["ReceiptHandle"]
            try:
                process_message(msg["Body"])
                sqs.delete_message(QueueUrl=q, ReceiptHandle=receipt)
            except Exception as e:
                logger.exception("Error procesando mensaje: %s", e)
        time.sleep(0.5)


if __name__ == "__main__":
    run_loop()
