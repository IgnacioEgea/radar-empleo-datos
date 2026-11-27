-- Consultas del análisis. Cada una empieza con "-- @nombre" y responde a una parte de la pregunta.
-- El script src/exportar.py las ejecuta todas y guarda cada resultado para la web y el dashboard.


-- @kpis
-- Cifras clave: cuántas ofertas hay, cuántas publican sueldo y cuántas permiten teletrabajo.
SELECT
    COUNT(*)                                                    AS ofertas,
    ROUND(100.0 * AVG(sueldo_min_anual IS NOT NULL), 1)         AS pct_con_sueldo,
    ROUND(100.0 * SUM(modalidad IN ('remoto', 'hibrido'))
          / NULLIF(SUM(modalidad IN ('remoto', 'hibrido', 'presencial')), 0), 1) AS pct_remoto_hibrido,
    ROUND(100.0 * AVG(nivel = 'junior'), 1)                     AS pct_junior,
    MAX(fecha_recogida)                                         AS ultima_recogida
FROM ofertas;


-- @sueldo_mediano_junior
-- SQLite no tiene MEDIAN: ordenamos los sueldos y nos quedamos con el del medio.
WITH sueldos AS (
    SELECT (sueldo_min_anual + sueldo_max_anual) / 2 AS medio,
           ROW_NUMBER() OVER (ORDER BY (sueldo_min_anual + sueldo_max_anual) / 2) AS fila,
           COUNT(*) OVER () AS n
    FROM ofertas
    WHERE nivel = 'junior' AND sueldo_min_anual IS NOT NULL
)
SELECT ROUND(AVG(medio)) AS mediana, MAX(n) AS ofertas_con_sueldo
FROM sueldos
WHERE fila IN ((n + 1) / 2, (n + 2) / 2);


-- @aptitudes_top
-- Las 20 aptitudes más pedidas y el % de ofertas analizadas que las menciona.
SELECT a.nombre, a.categoria,
       COUNT(*) AS ofertas,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM ofertas WHERE nivel IS NOT NULL), 1) AS pct
FROM oferta_aptitud oa
JOIN aptitudes a USING (id_aptitud)
GROUP BY a.id_aptitud
ORDER BY ofertas DESC
LIMIT 20;


-- @aptitudes_por_nivel
-- ¿Qué pesa más en junior y qué en senior? % de ofertas de cada nivel que pide cada aptitud.
WITH total AS (
    SELECT nivel, COUNT(*) AS n FROM ofertas WHERE nivel IN ('junior', 'senior') GROUP BY nivel
)
SELECT a.nombre, o.nivel, ROUND(100.0 * COUNT(*) / t.n, 1) AS pct
FROM oferta_aptitud oa
JOIN ofertas o   USING (id_oferta)
JOIN aptitudes a USING (id_aptitud)
JOIN total t     ON t.nivel = o.nivel
GROUP BY a.nombre, o.nivel
HAVING COUNT(*) >= 5          -- descartamos aptitudes con muy pocos casos
ORDER BY a.nombre, o.nivel;


-- @sueldos_por_puesto
-- Rango salarial por puesto: percentil 25, mediana y percentil 75 (bruto anual).
WITH s AS (
    SELECT busqueda AS puesto,
           (sueldo_min_anual + sueldo_max_anual) / 2 AS medio,
           ROW_NUMBER() OVER (PARTITION BY busqueda ORDER BY (sueldo_min_anual + sueldo_max_anual) / 2) AS fila,
           COUNT(*)     OVER (PARTITION BY busqueda) AS n
    FROM ofertas
    WHERE sueldo_min_anual IS NOT NULL
)
SELECT puesto,
       MAX(n)                                     AS ofertas_con_sueldo,
       MIN(CASE WHEN fila >= 0.25 * n THEN medio END) AS p25,
       MIN(CASE WHEN fila >= 0.50 * n THEN medio END) AS mediana,
       MIN(CASE WHEN fila >= 0.75 * n THEN medio END) AS p75
FROM s
GROUP BY puesto
HAVING MAX(n) >= 5
ORDER BY mediana DESC;


-- @modalidad_por_ciudad
-- Remoto, híbrido o presencial en las ciudades con más ofertas (solo donde la modalidad está clara).
SELECT ciudad,
       COUNT(*)                                   AS ofertas,
       ROUND(100.0 * AVG(modalidad = 'remoto'), 1)     AS remoto,
       ROUND(100.0 * AVG(modalidad = 'hibrido'), 1)    AS hibrido,
       ROUND(100.0 * AVG(modalidad = 'presencial'), 1) AS presencial
FROM ofertas
WHERE modalidad IN ('remoto', 'hibrido', 'presencial') AND ciudad IS NOT NULL
GROUP BY ciudad
HAVING COUNT(*) >= 10
ORDER BY ofertas DESC
LIMIT 12;


-- @evolucion_semanal
-- Ofertas publicadas cada semana y cuántas piden IA.
SELECT strftime('%Y-%W', o.fecha_publicacion) AS semana,
       COUNT(*) AS ofertas,
       SUM(EXISTS (SELECT 1 FROM oferta_aptitud oa JOIN aptitudes a USING (id_aptitud)
                   WHERE oa.id_oferta = o.id_oferta
                     AND a.nombre IN ('IA generativa', 'Machine Learning'))) AS piden_ia
FROM ofertas o
WHERE o.fecha_publicacion IS NOT NULL
GROUP BY semana
ORDER BY semana;


-- @empresas_top
-- Quién publica más ofertas y qué parte son para perfiles junior.
SELECT e.nombre AS empresa,
       COUNT(*) AS ofertas,
       ROUND(100.0 * AVG(o.nivel = 'junior'), 1) AS pct_junior
FROM ofertas o
JOIN empresas e USING (id_empresa)
WHERE e.nombre <> 'Sin especificar'
GROUP BY e.id_empresa
ORDER BY ofertas DESC
LIMIT 10;


-- @ofertas_recientes
-- Ofertas del último mes para el buscador de la web (sin el texto de la oferta, solo lo necesario).
SELECT o.id_oferta AS id, o.titulo, e.nombre AS empresa, o.ciudad,
       o.sueldo_min_anual AS sueldo_min, o.sueldo_max_anual AS sueldo_max,
       o.nivel, o.modalidad, o.busqueda, o.fecha_publicacion AS fecha, o.enlace,
       GROUP_CONCAT(a.nombre, '|') AS aptitudes
FROM ofertas o
JOIN empresas e            USING (id_empresa)
LEFT JOIN oferta_aptitud oa USING (id_oferta)
LEFT JOIN aptitudes a      USING (id_aptitud)
WHERE o.fecha_publicacion >= DATE('now', '-30 days')
GROUP BY o.id_oferta
ORDER BY o.fecha_publicacion DESC;
