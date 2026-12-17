-- SQL-запросы курсового проекта.
-- Тема: кадастровые участки и права (учебные данные).
-- Запуск: psql -d geo_lab -f sql/project_queries.sql
--
-- Шесть запросов: пять обязательных типов и собственный вопрос.
-- Для расстояний и площадей используется geography: метры и квадратные метры.

\echo '1. Фильтр и соединение: участки с правом собственности'

SELECT
    p.parcel_id,
    p.cadastral_no,
    p.category,
    r.owner,
    r.registered_at
FROM project.parcel p
JOIN project.right_record r ON r.parcel_id = p.parcel_id
WHERE r.right_type = 'ownership'
ORDER BY p.parcel_id;

\echo '2. Агрегат с GROUP BY: участки, права и площадь по категориям'

WITH secured_parcels AS (
    SELECT DISTINCT parcel_id
    FROM project.right_record
)
SELECT
    p.category,
    count(p.parcel_id) AS parcels,
    count(s.parcel_id) AS parcels_with_rights,
    count(p.parcel_id) FILTER (WHERE s.parcel_id IS NULL) AS parcels_without_rights,
    round(sum(ST_Area(p.geom::geography))::numeric, 2) AS total_area_m2
FROM project.parcel p
LEFT JOIN secured_parcels s ON s.parcel_id = p.parcel_id
GROUP BY p.category
ORDER BY p.category;

\echo '3. Пространственный предикат ST_Contains: участок с центром территории'

WITH center AS (
    SELECT ST_Centroid(ST_Collect(geom)) AS geom
    FROM project.parcel
)
SELECT
    p.parcel_id,
    p.cadastral_no,
    p.category,
    p.status
FROM project.parcel p
CROSS JOIN center c
WHERE ST_Contains(p.geom, c.geom);

\echo '4. Расстояние ST_DWithin: участки в радиусе 150 м от участка 1'

SELECT
    p.parcel_id,
    p.cadastral_no,
    p.category,
    round(ST_Distance(p.geom::geography, q.geom::geography)) AS distance_m
FROM project.parcel p
JOIN project.parcel q ON q.parcel_id = 1
WHERE p.parcel_id <> q.parcel_id
  AND ST_DWithin(p.geom::geography, q.geom::geography, 150)
ORDER BY distance_m, p.parcel_id;

\echo '5a. Проверка качества: невалидные геометрии'

SELECT
    p.parcel_id,
    ST_IsValidReason(p.geom) AS reason
FROM project.parcel p
WHERE NOT ST_IsValid(p.geom);

\echo '5b. План запроса: фильтр по категории'

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    p.parcel_id,
    p.cadastral_no
FROM project.parcel p
WHERE p.category = 'residential';

\echo '6. Собственный вопрос: участки без прав, площадь и удалённость от центра'

WITH center AS (
    SELECT ST_Centroid(ST_Collect(geom)) AS geom
    FROM project.parcel
)
SELECT
    p.parcel_id,
    p.cadastral_no,
    p.category,
    p.status,
    round(ST_Area(p.geom::geography)::numeric, 2) AS area_m2,
    round(ST_Distance(p.geom::geography, c.geom::geography)) AS distance_to_center_m
FROM project.parcel p
CROSS JOIN center c
LEFT JOIN project.right_record r ON r.parcel_id = p.parcel_id
WHERE r.parcel_id IS NULL
ORDER BY distance_to_center_m, p.parcel_id;
