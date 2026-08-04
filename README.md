# Capstone: Análisis Exploratorio de Datos (EDA) en PostgreSQL

Proyecto final del módulo de bases de datos: simula el flujo de trabajo completo de un/a analista de datos sobre una tienda online — modelar, limpiar, consultar e **interpretar** resultados como si se presentaran a un equipo directivo.

## 1. Problema de negocio

El equipo de dirección de una tienda online necesita responder cinco preguntas antes de definir el presupuesto de marketing e inventario del próximo trimestre:

1. ¿Quiénes son los clientes que más ingresos generan, para priorizarlos en un programa de fidelización?
2. ¿La facturación crece mes a mes o hay estacionalidad que deberíamos anticipar?
3. ¿Qué productos tienen rotación tan baja que son candidatos a promoción, bundle o directamente a discontinuar?
4. ¿Cuál es el producto "estrella" dentro de cada categoría, para destacarlo en campañas de esa categoría específica?
5. ¿Cómo se agrupan los clientes activos por nivel de gasto, para diseñar beneficios diferenciados por segmento?

Este repositorio responde esas cinco preguntas con SQL sobre un dataset de ejemplo con la misma complejidad relacional que tendría el caso real (clientes, productos, pedidos y líneas de pedido), incluyendo datos "sucios" a propósito para practicar la etapa de limpieza.

## 2. Dataset

Se optó por generar un dataset propio (en vez de uno de Kaggle) para poder controlar con precisión los casos de datos faltantes y así demostrar la limpieza de forma verificable. Cuatro tablas:

| Tabla | Filas | Descripción |
|---|---|---|
| `clientes` | 12 | Compradores de la tienda |
| `productos` | 10 | Catálogo, repartido en 4 categorías (Electrónica, Hogar, Ropa, Deportes) |
| `pedidos` | 25 | Cabecera de cada compra (23 completados, 2 cancelados) |
| `detalle_pedidos` | 30 | Líneas de producto dentro de cada pedido |

Incluye a propósito: 1 cliente sin email, 3 líneas de pedido sin `precio_unitario` capturado, y 1 producto con stock 0 sin ninguna venta — los tres casos que se resuelven explícitamente en la etapa de limpieza.

## 3. Estructura del repositorio

```
capstone-sql-ecommerce/
├── estructura.sql   # creación de tablas + carga de datos de prueba
├── analisis.sql      # limpieza de datos + 5 consultas de negocio comentadas
└── README.md
```

## 4. Cómo ejecutar

Con `psql` instalado y apuntando a un servidor PostgreSQL local:

```bash
createdb capstone_project
psql -d capstone_project -f estructura.sql
psql -d capstone_project -f analisis.sql
```

O, dentro de una sesión de `psql` ya abierta:

```sql
CREATE DATABASE capstone_project;
\c capstone_project
\i estructura.sql
\i analisis.sql
```

`estructura.sql` es idempotente (empieza con `DROP TABLE IF EXISTS ... CASCADE`), así que se puede volver a correr sin errores si se necesita reiniciar los datos.

## 5. Etapa de limpieza de datos

Antes de cualquier cálculo se midió cuántos datos faltaban en las columnas críticas:

- **3 líneas de pedido sin `precio_unitario`** → no se descartaron (perder ventas reales subestimaría los ingresos). Se reconstruyeron con `COALESCE(d.precio_unitario, p.precio)` tomando el precio actual del producto como mejor estimación disponible, encapsulado en la vista `detalle_pedidos_limpio` para no modificar el dato crudo original.
- **1 cliente sin email** → se conservó tal cual; el email no es una columna crítica para las cinco preguntas de este análisis, así que no se completó con un valor inventado.
- **2 pedidos cancelados** → excluidos de todo cálculo de ingresos (`WHERE estado <> 'cancelado'`), porque un pedido cancelado no es una venta real y lo contrario infla artificialmente la facturación.

## 6. Hallazgos principales

**Los 5 mejores clientes concentran gran parte del gasto, y el top 1 destaca con claridad.** Ana Torres lidera con **$409.30**, un 49% más que el segundo puesto (Jorge Díaz, $274.80). Recomendación: empezar el programa de fidelización por estos cinco nombres — el retorno de retenerlos es desproporcionadamente alto frente al resto de la base.

**La facturación mensual crece de forma sostenida de enero a abril** ($189.40 → $260.20 → $328.60 → $402.60), más que duplicándose en cuatro meses. Mayo cierra más bajo ($292.30), pero coincide con el corte de datos de este dataset de ejemplo a mitad de mes — no alcanza para leerlo como una caída real de demanda; en un dataset de producción habría que comparar meses completos entre sí.

**"Balón de Fútbol" es el producto más urgente a atender: 0 unidades vendidas y 0 de stock.** Le siguen "Mochila Urbana" (1 unidad) y "Set de Sábanas" (2 unidades). Recomendación: antes de reponer stock del balón, validar si el problema es de demanda (descontinuar) o de visibilidad (nunca se mostró bien en el catálogo); los otros dos son candidatos claros a bundle con productos de alta rotación de su misma categoría.

**Cada categoría tiene un líder claro de ingresos:** Auriculares Bluetooth en Electrónica, Cafetera Espresso en Hogar, Camiseta Básica en Ropa y Zapatillas Running en Deportes. Estos cuatro productos son los que deberían protagonizar la portada de cada categoría, en vez de rotar el destacado al azar.

**La segmentación por gasto muestra una base angosta de clientes VIP:** 3 de 12 clientes (25%) superan los $150 de gasto total y concentran una porción desproporcionada de los ingresos, frente a 7 clientes "ocasionales" por debajo de los $80. Recomendación: el programa de fidelización no debería ser plano — el beneficio para el segmento VIP debería ser sensiblemente mayor al del segmento ocasional, dado lo que cada grupo aporta hoy.

## 7. Próximos pasos

- Repetir el análisis con datos reales de producción (o un dataset de Kaggle de e-commerce/taxis) para validar si las mismas conclusiones se sostienen a mayor escala.
- Agregar una tabla de historial de precios, para que la limpieza de `precio_unitario` en la Sección 1 de `analisis.sql` deje de depender del precio *actual* del producto como aproximación.
- Sumar una consulta de cohortes (clientes por mes de primer pedido) para medir retención, no solo gasto acumulado.
