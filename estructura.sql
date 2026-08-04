-- ============================================================================
-- CAPSTONE: Analisis Exploratorio de Datos en PostgreSQL
-- Archivo: estructura.sql
-- Contiene: creacion de la base de datos, tablas y carga de datos de prueba.
-- ============================================================================

-- Paso 0: crear y conectar a la base de datos.
-- CREATE DATABASE no puede correr dentro del mismo bloque que el resto del
-- script (Postgres no permite crear una base y usarla en la misma sesion),
-- asi que se ejecuta aparte. Si ya estas conectado a "capstone_project",
-- podes saltarte estas dos lineas.
--
--   CREATE DATABASE capstone_project;
--   \c capstone_project

-- Se dropean las tablas primero para que el script sea re-ejecutable sin
-- errores si ya corriste una version anterior (idempotencia).
DROP TABLE IF EXISTS detalle_pedidos CASCADE;
DROP TABLE IF EXISTS pedidos CASCADE;
DROP TABLE IF EXISTS productos CASCADE;
DROP TABLE IF EXISTS clientes CASCADE;

-- ----------------------------------------------------------------------------
-- Tabla: clientes
-- email queda nullable a proposito: en el mundo real no todos los registros
-- llegan completos (ej. alta rapida en checkout de invitado), y el analisis
-- necesita poder manejar ese caso en vez de asumir que nunca pasa.
-- ----------------------------------------------------------------------------
CREATE TABLE clientes (
    id              SERIAL PRIMARY KEY,
    nombre          TEXT NOT NULL,
    email           TEXT UNIQUE,
    ciudad          TEXT,
    fecha_registro  DATE NOT NULL
);

-- ----------------------------------------------------------------------------
-- Tabla: productos
-- precio es NUMERIC (no FLOAT/REAL) porque es dinero: NUMERIC guarda el valor
-- exacto, FLOAT puede introducir errores de redondeo en sumas acumuladas.
-- ----------------------------------------------------------------------------
CREATE TABLE productos (
    id          SERIAL PRIMARY KEY,
    nombre      TEXT NOT NULL,
    categoria   TEXT NOT NULL,
    precio      NUMERIC(10,2) NOT NULL CHECK (precio > 0),
    stock       INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0)
);

-- ----------------------------------------------------------------------------
-- Tabla: pedidos (cabecera de una compra)
-- estado tiene un CHECK: restringe los valores posibles directamente en la
-- base, para que "cancelado" no se convierta en "Cancelado" o "CANCELADO" en
-- distintas filas y rompa silenciosamente los filtros del analisis.
-- ----------------------------------------------------------------------------
CREATE TABLE pedidos (
    id          SERIAL PRIMARY KEY,
    cliente_id  INTEGER NOT NULL REFERENCES clientes(id),
    fecha       DATE NOT NULL,
    estado      TEXT NOT NULL DEFAULT 'completado'
                CHECK (estado IN ('completado', 'pendiente', 'cancelado'))
);

-- ----------------------------------------------------------------------------
-- Tabla: detalle_pedidos (lineas de cada pedido)
-- precio_unitario se guarda en la propia linea (y no se recalcula desde
-- productos.precio) porque el precio de un producto cambia con el tiempo;
-- la linea debe conservar el precio real que pago ese cliente ese dia.
-- Es NULLABLE a proposito: mas abajo simulamos filas donde ese dato no se
-- capturo bien, el caso tipico que se resuelve en la etapa de limpieza.
-- ----------------------------------------------------------------------------
CREATE TABLE detalle_pedidos (
    id                SERIAL PRIMARY KEY,
    pedido_id         INTEGER NOT NULL REFERENCES pedidos(id),
    producto_id       INTEGER NOT NULL REFERENCES productos(id),
    cantidad          INTEGER NOT NULL CHECK (cantidad > 0),
    precio_unitario   NUMERIC(10,2)
);

-- ============================================================================
-- Carga de datos de prueba
-- ============================================================================

INSERT INTO clientes (id, nombre, email, ciudad, fecha_registro) VALUES
 (1,'Ana Torres','ana.torres@mail.com','Madrid','2023-11-02'),
 (2,'Luis Gomez','luis.gomez@mail.com','Bogota','2023-11-15'),
 (3,'Marta Ruiz','marta.ruiz@mail.com','Madrid','2023-12-01'),
 (4,'Carlos Pino',NULL,'CDMX','2024-01-05'),
 (5,'Elena Vidal','elena.vidal@mail.com','Barcelona','2024-01-10'),
 (6,'Jorge Diaz','jorge.diaz@mail.com','Lima','2024-01-20'),
 (7,'Paula Nieto','paula.nieto@mail.com','Madrid','2024-02-02'),
 (8,'Diego Salas','diego.salas@mail.com','Bogota','2024-02-14'),
 (9,'Lucia Mena','lucia.mena@mail.com','CDMX','2024-02-20'),
 (10,'Ivan Rojas','ivan.rojas@mail.com','Lima','2024-03-01'),
 (11,'Nadia Fuentes','nadia.fuentes@mail.com','Barcelona','2024-03-05'),
 (12,'Ruben Castro','ruben.castro@mail.com','Madrid','2024-03-18');

INSERT INTO productos (id, nombre, categoria, precio, stock) VALUES
 (1,'Auriculares Bluetooth','Electronica',39.90,50),
 (2,'Cafetera Espresso','Hogar',59.00,20),
 (3,'Camiseta Basica','Ropa',15.00,100),
 (4,'Teclado Mecanico','Electronica',45.50,30),
 (5,'Lampara LED','Hogar',25.00,40),
 (6,'Zapatillas Running','Deportes',65.00,25),
 (7,'Mochila Urbana','Ropa',34.00,15),
 (8,'Mouse Inalambrico','Electronica',19.90,60),
 (9,'Set de Sabanas','Hogar',28.50,10),
 (10,'Balon de Futbol','Deportes',22.00,0);

INSERT INTO pedidos (id, cliente_id, fecha, estado) VALUES
 (1,1,'2024-01-08','completado'),
 (2,2,'2024-01-12','completado'),
 (3,1,'2024-01-25','completado'),
 (4,3,'2024-02-02','completado'),
 (5,4,'2024-02-05','completado'),
 (6,5,'2024-02-10','cancelado'),
 (7,6,'2024-02-14','completado'),
 (8,1,'2024-02-20','completado'),
 (9,7,'2024-03-01','completado'),
 (10,8,'2024-03-03','completado'),
 (11,2,'2024-03-09','completado'),
 (12,9,'2024-03-15','completado'),
 (13,3,'2024-03-20','cancelado'),
 (14,10,'2024-03-22','completado'),
 (15,1,'2024-04-01','completado'),
 (16,11,'2024-04-04','completado'),
 (17,6,'2024-04-10','completado'),
 (18,12,'2024-04-15','completado'),
 (19,2,'2024-04-20','completado'),
 (20,7,'2024-04-25','completado'),
 (21,1,'2024-05-02','completado'),
 (22,5,'2024-05-06','completado'),
 (23,9,'2024-05-11','completado'),
 (24,6,'2024-05-18','completado'),
 (25,3,'2024-05-25','completado');

-- Tres lineas quedan con precio_unitario en NULL a proposito (ids 4, 10, 23):
-- simulan errores reales de captura en el checkout. Se resuelven en
-- analisis.sql con COALESCE, tomando el precio vigente del producto.
INSERT INTO detalle_pedidos (id, pedido_id, producto_id, cantidad, precio_unitario) VALUES
 (1,1,1,1,39.90),
 (2,1,4,1,45.50),
 (3,2,3,3,15.00),
 (4,3,2,1,NULL),
 (5,4,5,2,25.00),
 (6,5,6,1,65.00),
 (7,6,9,1,28.50),
 (8,7,1,2,39.90),
 (9,8,8,1,19.90),
 (10,8,4,1,NULL),
 (11,9,3,5,15.00),
 (12,10,6,1,65.00),
 (13,11,1,1,39.90),
 (14,11,8,2,19.90),
 (15,12,2,1,59.00),
 (16,13,7,1,34.00),
 (17,14,3,2,15.00),
 (18,15,1,3,39.90),
 (19,16,9,1,28.50),
 (20,17,6,2,65.00),
 (21,18,5,1,25.00),
 (22,19,4,1,45.50),
 (23,19,8,1,NULL),
 (24,20,7,1,34.00),
 (25,21,1,2,39.90),
 (26,22,2,1,59.00),
 (27,23,3,4,15.00),
 (28,24,6,1,65.00),
 (29,25,9,1,28.50),
 (30,9,8,1,19.90);

-- Sincroniza las secuencias de SERIAL con el maximo id insertado a mano,
-- para que un futuro INSERT sin id explicito no choque con estos ids fijos.
SELECT setval('clientes_id_seq', (SELECT MAX(id) FROM clientes));
SELECT setval('productos_id_seq', (SELECT MAX(id) FROM productos));
SELECT setval('pedidos_id_seq', (SELECT MAX(id) FROM pedidos));
SELECT setval('detalle_pedidos_id_seq', (SELECT MAX(id) FROM detalle_pedidos));
