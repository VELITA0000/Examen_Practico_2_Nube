import json
import logging
import os
import uuid
from datetime import datetime
from decimal import Decimal
from typing import Any, Optional

import boto3
from botocore.exceptions import ClientError
from fastapi import FastAPI, HTTPException, Response
from pydantic import BaseModel, Field

from app.db import get_conn
from app.secrets_helper import get_secret_string

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI(title="API Notas de Venta", version="2.0")

_sqs = None


def sqs_client():
    global _sqs
    if _sqs is None:
        _sqs = boto3.client(
            "sqs",
            region_name=os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION") or "us-east-1",
        )
    return _sqs


def queue_url() -> str:
    return get_secret_string(os.environ["SECRET_ID_SQS_QUEUE_URL"]).strip()


def bucket_name() -> str:
    return get_secret_string(os.environ["SECRET_ID_S3_BUCKET"]).strip()


def _jsonable(row: Any) -> Any:
    if isinstance(row, dict):
        return {k: _jsonable(v) for k, v in row.items()}
    if isinstance(row, list):
        return [_jsonable(x) for x in row]
    if isinstance(row, Decimal):
        return float(row)
    return row


# --- Pydantic ---


class ClienteIn(BaseModel):
    razon_social: str
    nombre_comercial: Optional[str] = None
    rfc: str
    email: Optional[str] = None
    telefono: Optional[str] = None


class DomicilioIn(BaseModel):
    cliente_id: int
    domicilio: Optional[str] = ""
    colonia: Optional[str] = ""
    municipio: Optional[str] = ""
    estado: Optional[str] = ""
    tipo_direccion: str  # FACTURACION | ENVIO (normalizado)


class ProductoIn(BaseModel):
    nombre: str
    unidad_medida: Optional[str] = ""
    precio_base: float


class ContenidoLinea(BaseModel):
    producto_id: int
    cantidad: int
    precio_unitario: float


class NotaVentaCreate(BaseModel):
    cliente_id: int
    direccion_facturacion_id: int
    direccion_envio_id: int
    contenido: list[ContenidoLinea] = Field(min_length=1)


class ContenidoNotaCreate(BaseModel):
    nota_id: int
    producto_id: int
    cantidad: int
    precio_unitario: float


def _norm_tipo(s: str) -> str:
    s = s.upper().replace("Ó", "O").replace("Á", "A").replace("Í", "I")
    if s in ("FACTURACION", "FACTURACIÓN"):
        return "FACTURACION"
    if s in ("ENVIO", "ENVÍO"):
        return "ENVIO"
    raise HTTPException(400, detail="tipo_direccion debe ser FACTURACION o ENVIO")


# --- Clientes ---


@app.get("/clientes")
def list_clientes():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM clientes ORDER BY id")
            return _jsonable(cur.fetchall())


@app.get("/clientes/{cid}")
def get_cliente(cid: int):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM clientes WHERE id = %s", (cid,))
            row = cur.fetchone()
            if not row:
                raise HTTPException(404, detail="Cliente no encontrado")
            return _jsonable(row)


@app.post("/clientes", status_code=201)
def create_cliente(body: ClienteIn):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """INSERT INTO clientes (razon_social, nombre_comercial, rfc, email, telefono)
                   VALUES (%s,%s,%s,%s,%s) RETURNING id""",
                (body.razon_social, body.nombre_comercial, body.rfc, body.email, body.telefono),
            )
            new_id = cur.fetchone()["id"]
            return {"id": new_id}


@app.put("/clientes/{cid}")
def update_cliente(cid: int, body: ClienteIn):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """UPDATE clientes SET razon_social=%s, nombre_comercial=%s, rfc=%s, email=%s, telefono=%s
                   WHERE id=%s""",
                (body.razon_social, body.nombre_comercial, body.rfc, body.email, body.telefono, cid),
            )
            if cur.rowcount == 0:
                raise HTTPException(404, detail="Cliente no encontrado")
            return {"updated": True}


@app.delete("/clientes/{cid}")
def delete_cliente(cid: int):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM clientes WHERE id = %s", (cid,))
            if cur.rowcount == 0:
                raise HTTPException(404, detail="Cliente no encontrado")
            return {"deleted": True}


# --- Domicilios ---


@app.get("/domicilios")
def list_domicilios():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM domicilios_clientes ORDER BY id")
            return _jsonable(cur.fetchall())


@app.get("/domicilios/cliente/{cliente_id}")
def list_domicilios_cliente(cliente_id: int):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM domicilios_clientes WHERE cliente_id = %s ORDER BY id", (cliente_id,))
            return _jsonable(cur.fetchall())


@app.post("/domicilios", status_code=201)
def create_domicilio(body: DomicilioIn):
    tipo = _norm_tipo(body.tipo_direccion)
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """INSERT INTO domicilios_clientes
                   (cliente_id, domicilio, colonia, municipio, estado, tipo_direccion)
                   VALUES (%s,%s,%s,%s,%s,%s) RETURNING id""",
                (body.cliente_id, body.domicilio, body.colonia, body.municipio, body.estado, tipo),
            )
            return {"id": cur.fetchone()["id"]}


@app.put("/domicilios/{did}")
def update_domicilio(did: int, body: DomicilioIn):
    tipo = _norm_tipo(body.tipo_direccion)
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """UPDATE domicilios_clientes SET domicilio=%s, colonia=%s, municipio=%s, estado=%s,
                   tipo_direccion=%s WHERE id=%s""",
                (body.domicilio, body.colonia, body.municipio, body.estado, tipo, did),
            )
            if cur.rowcount == 0:
                raise HTTPException(404, detail="Domicilio no encontrado")
            return {"updated": True}


@app.delete("/domicilios/{did}")
def delete_domicilio(did: int):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM domicilios_clientes WHERE id = %s", (did,))
            if cur.rowcount == 0:
                raise HTTPException(404, detail="Domicilio no encontrado")
            return {"deleted": True}


# --- Productos ---


@app.get("/productos")
def list_productos():
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM productos ORDER BY id")
            return _jsonable(cur.fetchall())


@app.get("/productos/{pid}")
def get_producto(pid: int):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM productos WHERE id = %s", (pid,))
            row = cur.fetchone()
            if not row:
                raise HTTPException(404, detail="Producto no encontrado")
            return _jsonable(row)


@app.post("/productos", status_code=201)
def create_producto(body: ProductoIn):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "INSERT INTO productos (nombre, unidad_medida, precio_base) VALUES (%s,%s,%s) RETURNING id",
                (body.nombre, body.unidad_medida, body.precio_base),
            )
            return {"id": cur.fetchone()["id"]}


@app.put("/productos/{pid}")
def update_producto(pid: int, body: ProductoIn):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                "UPDATE productos SET nombre=%s, unidad_medida=%s, precio_base=%s WHERE id=%s",
                (body.nombre, body.unidad_medida, body.precio_base, pid),
            )
            if cur.rowcount == 0:
                raise HTTPException(404, detail="Producto no encontrado")
            return {"updated": True}


@app.delete("/productos/{pid}")
def delete_producto(pid: int):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM productos WHERE id = %s", (pid,))
            if cur.rowcount == 0:
                raise HTTPException(404, detail="Producto no encontrado")
            return {"deleted": True}


# --- Notas ---


@app.post("/notas-venta/contenido", status_code=201)
def crear_contenido_nota(body: ContenidoNotaCreate):
    importe = body.cantidad * body.precio_unitario
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """INSERT INTO contenido_nota (nota_id, producto_id, cantidad, precio_unitario, importe)
                   VALUES (%s,%s,%s,%s,%s) RETURNING id""",
                (body.nota_id, body.producto_id, body.cantidad, body.precio_unitario, importe),
            )
            cid = cur.fetchone()["id"]
            cur.execute(
                "UPDATE notas_venta SET total_nota = total_nota + %s WHERE id = %s",
                (importe, body.nota_id),
            )
            return {"id": cid, "importe": float(importe)}


@app.get("/notas-venta/{nota_id}")
def leer_nota(nota_id: int):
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
                raise HTTPException(404, detail="Nota no encontrada")
            cur.execute(
                """SELECT cn.*, p.nombre AS producto_nombre FROM contenido_nota cn
                   JOIN productos p ON cn.producto_id = p.id WHERE cn.nota_id = %s""",
                (nota_id,),
            )
            contenido = cur.fetchall()
            d = dict(nota)
            d["contenido"] = [dict(r) for r in contenido]
            return _jsonable(d)


@app.post("/notas-venta", status_code=201)
def crear_nota_venta(body: NotaVentaCreate):
    folio = f"NV-{datetime.now().strftime('%Y%m%d')}-{str(uuid.uuid4())[:8]}"
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """INSERT INTO notas_venta (folio, cliente_id, direccion_facturacion_id, direccion_envio_id, total_nota)
                   VALUES (%s,%s,%s,%s,0) RETURNING id""",
                (folio, body.cliente_id, body.direccion_facturacion_id, body.direccion_envio_id),
            )
            nota_id = cur.fetchone()["id"]
            total = 0.0
            for linea in body.contenido:
                imp = linea.cantidad * linea.precio_unitario
                total += imp
                cur.execute(
                    """INSERT INTO contenido_nota (nota_id, producto_id, cantidad, precio_unitario, importe)
                       VALUES (%s,%s,%s,%s,%s)""",
                    (nota_id, linea.producto_id, linea.cantidad, linea.precio_unitario, imp),
                )
            cur.execute("UPDATE notas_venta SET total_nota = %s WHERE id = %s", (total, nota_id))

    msg = json.dumps({"nota_id": nota_id})
    sqs_client().send_message(QueueUrl=queue_url(), MessageBody=msg)
    logger.info("Mensaje SQS enviado nota_id=%s", nota_id)
    return {"id": nota_id, "folio": folio, "queued": True}


@app.get("/descargar-nota/{rfc}/{folio}")
def descargar_nota(rfc: str, folio: str):
    key = f"{rfc}/{folio}.pdf"
    s3 = boto3.client(
        "s3",
        region_name=os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION") or "us-east-1",
    )
    b = bucket_name()
    try:
        head = s3.head_object(Bucket=b, Key=key)
        meta = head.get("Metadata") or {}
        if meta.get("nota-descargada", "false").lower() == "false":
            meta["nota-descargada"] = "true"
            s3.copy_object(
                Bucket=b,
                CopySource={"Bucket": b, "Key": key},
                Key=key,
                Metadata=meta,
                MetadataDirective="REPLACE",
                ContentType="application/pdf",
            )
        obj = s3.get_object(Bucket=b, Key=key)
        data = obj["Body"].read()
        return Response(
            content=data,
            media_type="application/pdf",
            headers={"Content-Disposition": f'attachment; filename="{folio}.pdf"'},
        )
    except ClientError as e:
        code = e.response.get("Error", {}).get("Code", "")
        if code in ("404", "NoSuchKey", "NotFound"):
            raise HTTPException(404, detail="Nota no encontrada") from e
        raise HTTPException(500, detail=str(e)) from e


@app.get("/health")
def health():
    return {"status": "ok"}
