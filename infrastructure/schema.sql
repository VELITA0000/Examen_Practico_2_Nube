-- PostgreSQL (Examen práctico 2). Ejecutar: psql "host=... dbname=... user=..." -f schema.sql

CREATE TABLE IF NOT EXISTS clientes (
    id SERIAL PRIMARY KEY,
    razon_social VARCHAR(255) NOT NULL,
    nombre_comercial VARCHAR(255),
    rfc VARCHAR(20) UNIQUE NOT NULL,
    email VARCHAR(255),
    telefono VARCHAR(20)
);

CREATE TABLE IF NOT EXISTS domicilios_clientes (
    id SERIAL PRIMARY KEY,
    cliente_id INT NOT NULL REFERENCES clientes(id),
    domicilio VARCHAR(255),
    colonia VARCHAR(100),
    municipio VARCHAR(100),
    estado VARCHAR(100),
    tipo_direccion VARCHAR(20) NOT NULL CHECK (tipo_direccion IN ('FACTURACION', 'ENVIO'))
);

CREATE TABLE IF NOT EXISTS productos (
    id SERIAL PRIMARY KEY,
    nombre VARCHAR(255) NOT NULL,
    unidad_medida VARCHAR(50),
    precio_base DECIMAL(12, 2)
);

CREATE TABLE IF NOT EXISTS notas_venta (
    id SERIAL PRIMARY KEY,
    folio VARCHAR(80) UNIQUE NOT NULL,
    cliente_id INT NOT NULL REFERENCES clientes(id),
    direccion_facturacion_id INT NOT NULL REFERENCES domicilios_clientes(id),
    direccion_envio_id INT NOT NULL REFERENCES domicilios_clientes(id),
    total_nota DECIMAL(12, 2) DEFAULT 0,
    fecha_creacion TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS contenido_nota (
    id SERIAL PRIMARY KEY,
    nota_id INT NOT NULL REFERENCES notas_venta(id) ON DELETE CASCADE,
    producto_id INT NOT NULL REFERENCES productos(id),
    cantidad INT NOT NULL,
    precio_unitario DECIMAL(12, 2) NOT NULL,
    importe DECIMAL(12, 2) NOT NULL
);
