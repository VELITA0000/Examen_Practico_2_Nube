"""Carga valores desde AWS Secrets Manager (sin credenciales en código ni manifiestos)."""
import json
import os
from functools import lru_cache

import boto3


def _client():
    region = os.environ.get("AWS_REGION") or os.environ.get("AWS_DEFAULT_REGION") or "us-east-1"
    return boto3.client("secretsmanager", region_name=region)


@lru_cache(maxsize=32)
def get_secret_string(secret_id: str) -> str:
    if not secret_id or secret_id.strip() == "":
        raise ValueError("secret_id vacío")
    resp = _client().get_secret_value(SecretId=secret_id)
    return resp["SecretString"]


def get_secret_json(secret_id: str) -> dict:
    return json.loads(get_secret_string(secret_id))
