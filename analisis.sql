-- ============================================================================
-- CAPSTONE: Analisis Exploratorio de Datos en PostgreSQL
-- Archivo: analisis.sql
-- Requiere haber corrido estructura.sql antes sobre la misma base.
-- ============================================================================


-- ============================================================================
-- SECCION 0 -- Verificacion de calidad de datos
-- Antes de calcular nada hay que saber que tan "sucios" estan los datos:
-- si no medis los nulos primero, un COALESCE puesto a ciegas puede tapar un
-- problema mas grande sin que te des cuenta.
-- ============================================================================

-- Cuantas lineas de pedido no tienen precio capturado (columna critica para
-- cualquier calculo de ingresos).
SELECT COUNT(*) AS lineas_sin_precio
FROM detalle_pedidos
WHERE precio_unitario IS NULL;
-- Resultado esperado: 3

-- Cuantos clientes no tienen email (columna critica si se quisiera lanzar
-- una campana de marketing por correo).
SELECT COUNT(*) AS clientes_sin_email
FROM clientes
WHERE email IS NULL;
-- Resultado esperado: 1


-- ============================================================================
-- SECCION 1 -- Limpieza de datos
-- ============================================================================

-- Las 3 lineas con precio_unitario NULL no se descartan (perder ventas reales
-- del analisis subestimaria los ingresos); se reconstruyen con COALESCE
-- tomando el precio actual del producto como mejor estimacion disponible,
-- ya que en este dataset no hay un historial de precios al que recurrir.
-- Se resuelve como VIEW, no como UPDATE, para no pisar el dato crudo original
-- en detalle_pedidos -- si mas adelante aparece una fuente mejor (ej. un
-- historial de precios), la limpieza se ajusta en un solo lugar sin tocar
-- la tabla fuente.
CREATE OR REPLACE VIEW detalle_pedidos_limpio AS
SELECT
    d.id,
    d.pedido_id,
    d.producto_id,
    d.cantidad,
    COALESCE(d.precio_unitario, p.precio) AS precio_unitario
FROM detalle_pedidos d
JOIN productos p ON p.id = d.producto_id;

-- Los clientes con email NULL se conservan tal cual (no se inventa un email
-- falso): para los analisis de esta seccion el email no es una columna
-- critica, asi que no hace falta un COALESCE ahi. Se documenta la decision
-- para que quede explicita, en vez de dejarla implicita en el codigo.

-- Los pedidos en estado 'cancelado' se excluyen de todo calculo de ingresos
-- en las consultas de esta seccion (ver filtros "estado <> 'cancelado'" mas
-- abajo): un pedido cancelado no representa una venta real, incluirlo
-- inflaria artificialmente la facturacion.


-- ============================================================================
-- SECCION 2 -- Top 5 clientes por gasto total
-- Pregunta de negocio: ¿quienes son los clientes que mas ingresos generan,
-- para priorizarlos en un programa de fidelizacion?
-- ============================================================================
SELECT
    c.id,
    c.nombre,
    ROUND(SUM(dl.cantidad * dl.precio_unitario), 2) AS gasto_total
FROM clientes c
JOIN pedidos pe
    ON pe.cliente_id = c.id
    AND pe.estado <> 'cancelado'
JOIN detalle_pedidos_limpio dl
    ON dl.pedido_id = pe.id
GROUP BY c.id, c.nombre
ORDER BY gasto_total DESC
LIMIT 5;


-- ============================================================================
-- SECCION 3 -- Ventas totales por mes
-- Pregunta de negocio: ¿la facturacion viene creciendo mes a mes o hay
-- estacionalidad que deberiamos anticipar en el planeamiento de stock?
-- ============================================================================
SELECT
    TO_CHAR(pe.fecha, 'YYYY-MM') AS mes,
    ROUND(SUM(dl.cantidad * dl.precio_unitario), 2) AS ventas_totales
FROM pedidos pe
JOIN detalle_pedidos_limpio dl
    ON dl.pedido_id = pe.id
WHERE pe.estado <> 'cancelado'
GROUP BY TO_CHAR(pe.fecha, 'YYYY-MM')
ORDER BY mes;


-- ============================================================================
-- SECCION 4 -- 3 productos menos vendidos
-- Pregunta de negocio: ¿que productos son candidatos a promocion, bundle
-- o directamente a discontinuar por bajo movimiento?
--
-- Se usa LEFT JOIN desde productos (no INNER JOIN desde detalle_pedidos):
-- un producto sin ninguna venta debe aparecer con 0, no desaparecer del
-- reporte -- que es justamente el caso mas urgente para el negocio.
-- El filtro de pedidos cancelados se mueve DENTRO del CASE (en vez de un
-- WHERE externo) para no convertir el LEFT JOIN en un INNER JOIN implicito:
-- un WHERE sobre pe.estado descartaria tambien los productos sin ventas,
-- porque su pe.estado es NULL.
-- ============================================================================
SELECT
    p.id,
    p.nombre,
    p.categoria,
    COALESCE(SUM(CASE WHEN pe.estado <> 'cancelado' THEN dl.cantidad END), 0) AS unidades_vendidas
FROM productos p
LEFT JOIN detalle_pedidos_limpio dl ON dl.producto_id = p.id
LEFT JOIN pedidos pe ON pe.id = dl.pedido_id
GROUP BY p.id, p.nombre, p.categoria
ORDER BY unidades_vendidas ASC
LIMIT 3;


-- ============================================================================
-- SECCION 5 -- Ranking de productos por ingresos dentro de cada categoria
-- (Window Function: RANK())
-- Pregunta de negocio: ¿cual es el producto "estrella" de cada categoria,
-- para destacarlo en la home o en la proxima campana de esa categoria?
--
-- Se usa RANK() en vez de ROW_NUMBER() a proposito: si dos productos
-- empataran en ingresos dentro de la misma categoria, queremos que ambos
-- queden marcados como #1, no que el orden de insercion decida cual gana
-- arbitrariamente.
-- ============================================================================
SELECT
    categoria,
    nombre,
    ingresos,
    RANK() OVER (PARTITION BY categoria ORDER BY ingresos DESC) AS ranking_en_categoria
FROM (
    SELECT
        p.categoria,
        p.nombre,
        ROUND(SUM(dl.cantidad * dl.precio_unitario), 2) AS ingresos
    FROM productos p
    JOIN detalle_pedidos_limpio dl ON dl.producto_id = p.id
    JOIN pedidos pe
        ON pe.id = dl.pedido_id
        AND pe.estado <> 'cancelado'
    GROUP BY p.categoria, p.nombre
) ingresos_por_producto
ORDER BY categoria, ranking_en_categoria;


-- ============================================================================
-- SECCION 6 (bonus) -- Segmentacion de clientes por gasto (CASE)
-- Pregunta de negocio: mas alla del ranking top-5, ¿en que "liga" cae cada
-- cliente activo, para decidir a que segmento darle que beneficio?
-- Los umbrales (150 / 80) surgen de mirar la distribucion real del gasto
-- total en este dataset: separan aproximadamente el 25% superior (VIP) del
-- resto, no son un numero arbitrario.
-- ============================================================================
SELECT
    c.nombre,
    ROUND(SUM(dl.cantidad * dl.precio_unitario), 2) AS gasto_total,
    CASE
        WHEN SUM(dl.cantidad * dl.precio_unitario) >= 150 THEN 'Cliente VIP'
        WHEN SUM(dl.cantidad * dl.precio_unitario) >= 80  THEN 'Cliente frecuente'
        ELSE 'Cliente ocasional'
    END AS segmento
FROM clientes c
JOIN pedidos pe
    ON pe.cliente_id = c.id
    AND pe.estado <> 'cancelado'
JOIN detalle_pedidos_limpio dl
    ON dl.pedido_id = pe.id
GROUP BY c.id, c.nombre
ORDER BY gasto_total DESC;
