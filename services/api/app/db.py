import os
from contextlib import contextmanager
from typing import Generator

import psycopg2
from psycopg2.extras import RealDictCursor

from app.secrets_helper import get_secret_string


def _dsn() -> str:
    host = get_secret_string(os.environ["SECRET_ID_DB_HOST"]).strip()
    user = get_secret_string(os.environ["SECRET_ID_DB_USER"]).strip()
    password = get_secret_string(os.environ["SECRET_ID_DB_PASSWORD"]).strip()
    dbname = get_secret_string(os.environ["SECRET_ID_DB_NAME"]).strip()
    port = os.environ.get("DB_PORT", "5432")
    return f"host={host} port={port} dbname={dbname} user={user} password={password}"


@contextmanager
def get_conn() -> Generator:
    conn = psycopg2.connect(_dsn(), cursor_factory=RealDictCursor)
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()
