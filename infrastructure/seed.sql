-- Datos de demostración (opcional).

INSERT INTO clientes (razon_social, nombre_comercial, rfc, email, telefono) VALUES
('Empresa ABC S.A. de C.V.', 'ABC Comercial', 'ABC123456789', 'contacto@abc.com', '5551234567'),
('Corporativo XYZ S.A.', 'XYZ', 'XYZ987654321', 'ventas@xyz.com', '5559876543')
ON CONFLICT (rfc) DO NOTHING;

INSERT INTO domicilios_clientes (cliente_id, domicilio, colonia, municipio, estado, tipo_direccion)
SELECT id, 'Av. Reforma 123', 'Centro', 'Ciudad de Mexico', 'CDMX', 'FACTURACION' FROM clientes WHERE rfc = 'ABC123456789'
UNION ALL
SELECT id, 'Insurgentes Sur 456', 'Del Valle', 'Ciudad de Mexico', 'CDMX', 'ENVIO' FROM clientes WHERE rfc = 'ABC123456789'
UNION ALL
SELECT id, 'Av. Universidad 789', 'Santa Fe', 'Ciudad de Mexico', 'CDMX', 'FACTURACION' FROM clientes WHERE rfc = 'XYZ987654321'
UNION ALL
SELECT id, 'Periferico 101', 'Interlomas', 'Ciudad de Mexico', 'CDMX', 'ENVIO' FROM clientes WHERE rfc = 'XYZ987654321';

INSERT INTO productos (nombre, unidad_medida, precio_base) VALUES
('Laptop HP', 'PIEZA', 15000.00),
('Monitor Samsung', 'PIEZA', 3500.00),
('Teclado Logitech', 'PIEZA', 850.00);
