import io
import logging
import os
from datetime import datetime
from typing import Any, Optional

import boto3
from botocore.exceptions import ClientError
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

from app.secrets_helper import get_secret_string

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("pdf-generator")

app = FastAPI(title="PDF Generator", version="2.0")


class Linea(BaseModel):
    producto_nombre: str
    cantidad: int
    precio_unitario: float
    importe: float


class GenerateRequest(BaseModel):
    folio: str
    rfc: str
    razon_social: str
    nombre_comercial: Optional[str] = ""
    email: Optional[str] = ""
    telefono: Optional[str] = ""
    domicilio_facturacion: str
    domicilio_envio: str
    total_nota: Optional[float] = None
    lineas: list[Linea] = Field(min_length=1)


def bucket_name() -> str:
    return get_secret_string(os.environ["SECRET_ID_S3_BUCKET"]).strip()


def build_pdf(req: GenerateRequest) -> bytes:
    from reportlab.lib.pagesizes import letter
    from reportlab.pdfgen import canvas

    buffer = io.BytesIO()
    c = canvas.Canvas(buffer, pagesize=letter)
    y = 750
    c.setFont("Helvetica-Bold", 16)
    c.drawString(50, y, f"NOTA DE VENTA: {req.folio}")
    y -= 30
    c.setFont("Helvetica-Bold", 12)
    c.drawString(50, y, "DATOS DEL CLIENTE:")
    y -= 20
    c.setFont("Helvetica", 10)
    c.drawString(50, y, f"Razón Social: {req.razon_social}")
    y -= 15
    c.drawString(50, y, f"Nombre Comercial: {req.nombre_comercial or ''}")
    y -= 15
    c.drawString(50, y, f"RFC: {req.rfc}")
    y -= 15
    c.drawString(50, y, f"Email: {req.email or ''}")
    y -= 15
    c.drawString(50, y, f"Teléfono: {req.telefono or ''}")
    y -= 25
    c.setFont("Helvetica-Bold", 12)
    c.drawString(50, y, "DIRECCIONES:")
    y -= 20
    c.setFont("Helvetica", 10)
    c.drawString(50, y, f"Facturación: {req.domicilio_facturacion}")
    y -= 15
    c.drawString(50, y, f"Envío: {req.domicilio_envio}")
    y -= 25
    c.setFont("Helvetica-Bold", 12)
    c.drawString(50, y, "CONTENIDO:")
    y -= 20
    c.setFont("Helvetica-Bold", 10)
    c.drawString(50, y, "Producto")
    c.drawString(250, y, "Cantidad")
    c.drawString(350, y, "P. Unitario")
    c.drawString(450, y, "Importe")
    y -= 15
    c.setFont("Helvetica", 10)
    total = 0.0
    for item in req.lineas:
        c.drawString(50, y, item.producto_nombre[:30])
        c.drawString(250, y, str(item.cantidad))
        c.drawString(350, y, f"${item.precio_unitario:.2f}")
        c.drawString(450, y, f"${item.importe:.2f}")
        total += item.importe
        y -= 15
        if y < 50:
            c.showPage()
            y = 750
            c.setFont("Helvetica", 10)
    if req.total_nota is not None:
        total = float(req.total_nota)
    y -= 10
    c.setFont("Helvetica-Bold", 12)
    c.drawString(350, y, f"TOTAL: ${total:.2f}")
    c.save()
    buffer.seek(0)
    return buffer.read()


@app.post("/generate")
def generate(req: GenerateRequest) -> dict[str, Any]:
    region = os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION") or "us-east-1"
    s3 = boto3.client("s3", region_name=region)
    b = bucket_name()
    key = f"{req.rfc}/{req.folio}.pdf"
    hora_envio = datetime.now().isoformat()
    try:
        pdf_bytes = build_pdf(req)
        s3.put_object(
            Bucket=b,
            Key=key,
            Body=pdf_bytes,
            ContentType="application/pdf",
            Metadata={
                "hora-envio": hora_envio,
                "nota-descargada": "false",
                "veces-enviado": "1",
            },
        )
    except ClientError as e:
        logger.exception("S3 error")
        raise HTTPException(500, detail=str(e)) from e

    url = f"https://{b}.s3.{region}.amazonaws.com/{key}"
    return {"s3_key": key, "public_url": url, "hora_envio": hora_envio, "bucket": b}


@app.get("/health")
def health():
    return {"status": "ok"}
