import logging
import os
from datetime import datetime

import boto3
from botocore.exceptions import ClientError
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

from app.secrets_helper import get_secret_string

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("notifier")

app = FastAPI(title="Notifier SNS", version="2.0")


class NotifyRequest(BaseModel):
    s3_key: str
    rfc_cliente: str
    folio: str
    hora_envio: str | None = None
    email_cliente: str | None = None


def bucket_name() -> str:
    return get_secret_string(os.environ["SECRET_ID_S3_BUCKET"]).strip()


def topic_arn() -> str:
    return get_secret_string(os.environ["SECRET_ID_SNS_TOPIC_ARN"]).strip()


def public_api_base() -> str:
    return os.environ.get("API_PUBLIC_BASE_URL", "http://localhost:8000").rstrip("/")


@app.post("/notify")
def notify(req: NotifyRequest) -> dict:
    region = os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION") or "us-east-1"
    s3 = boto3.client("s3", region_name=region)
    sns = boto3.client("sns", region_name=region)
    b = bucket_name()
    key = req.s3_key
    try:
        head = s3.head_object(Bucket=b, Key=key)
        meta = dict(head.get("Metadata") or {})
        veces = int(meta.get("veces-enviado", "1"))
        veces += 1
        meta["veces-enviado"] = str(veces)
        nueva_hora = datetime.now().isoformat()
        meta["hora-envio"] = nueva_hora
        s3.copy_object(
            Bucket=b,
            CopySource={"Bucket": b, "Key": key},
            Key=key,
            Metadata=meta,
            MetadataDirective="REPLACE",
            ContentType="application/pdf",
        )
    except ClientError as e:
        if e.response.get("Error", {}).get("Code") in ("404", "NoSuchKey", "NotFound"):
            raise HTTPException(404, detail="PDF no encontrado en S3") from e
        raise HTTPException(500, detail=str(e)) from e

    download_url = f"{public_api_base()}/descargar-nota/{req.rfc_cliente}/{req.folio}"
    mensaje = (
        f"Se ha generado una nueva nota de venta con folio: {req.folio}\n\n"
        f"Para descargar la nota, use el siguiente enlace:\n{download_url}\n\n"
        f"Última notificación: {nueva_hora}\n"
    )
    if req.email_cliente:
        mensaje += f"Correo registrado del cliente: {req.email_cliente}\n"

    try:
        out = sns.publish(
            TopicArn=topic_arn(),
            Message=mensaje.strip(),
            Subject=f"Nueva Nota de Venta - {req.folio}",
        )
    except ClientError as e:
        logger.exception("SNS publish error")
        raise HTTPException(500, detail=str(e)) from e

    logger.info("SNS MessageId=%s", out.get("MessageId"))
    return {
        "status": "notificacion_enviada",
        "veces_enviado": veces,
        "message_id": out.get("MessageId"),
        "download_url": download_url,
    }


@app.get("/health")
def health():
    return {"status": "ok"}
