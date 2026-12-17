-- Проверки качества данных курсового проекта.
-- Запуск: psql -d geo_lab -f sql/checks.sql
-- Файл только читает данные и ничего не изменяет.
-- Ожидаемые значения для учебного набора: 25 участков, 19 прав.

\echo '1. Количество строк'

SELECT
    (SELECT count(*) FROM project.parcel)       AS parcels,
    (SELECT count(*) FROM project.right_record) AS rights;

\echo '2. Ключи и дубликаты'

SELECT
    (SELECT count(*)
       FROM (
           SELECT parcel_id
           FROM project.parcel
           GROUP BY parcel_id
           HAVING count(*) > 1
       ) d) AS duplicate_parcel_ids,
    (SELECT count(*)
       FROM (
           SELECT cadastral_no
           FROM project.parcel
           GROUP BY cadastral_no
           HAVING count(*) > 1
       ) d) AS duplicate_cadastral_nos,
    (SELECT count(*)
       FROM (
           SELECT parcel_id, right_type, owner, registered_at
           FROM project.right_record
           GROUP BY parcel_id, right_type, owner, registered_at
           HAVING count(*) > 1
       ) d) AS duplicate_right_keys;

\echo '3. Пропуски (NULL) в обязательных полях'

SELECT
    (SELECT count(*)
       FROM project.parcel
      WHERE cadastral_no IS NULL
         OR category IS NULL
         OR status IS NULL
         OR area_m2 IS NULL
         OR address IS NULL
         OR geom IS NULL) AS null_parcel_fields,
    (SELECT count(*)
       FROM project.right_record
      WHERE parcel_id IS NULL
         OR right_type IS NULL
         OR owner IS NULL
         OR registered_at IS NULL) AS null_right_fields;

\echo '4. Геометрия: тип, SRID и валидность'

SELECT
    GeometryType(geom) AS geometry_type,
    ST_SRID(geom)      AS srid,
    count(*)           AS parcels,
    count(*) FILTER (WHERE NOT ST_IsValid(geom)) AS invalid
FROM project.parcel
GROUP BY GeometryType(geom), ST_SRID(geom);

\echo '5. Связи'

SELECT
    (SELECT count(*)
       FROM project.right_record r
       LEFT JOIN project.parcel p ON p.parcel_id = r.parcel_id
      WHERE p.parcel_id IS NULL) AS fk_orphans,
    (SELECT count(*)
       FROM project.parcel p
       LEFT JOIN project.right_record r ON r.parcel_id = p.parcel_id
      WHERE r.parcel_id IS NULL) AS parcels_without_rights;

\echo '5.1. Участки без зарегистрированных прав'

SELECT
    p.parcel_id,
    p.cadastral_no,
    p.category,
    p.status
FROM project.parcel p
LEFT JOIN project.right_record r ON r.parcel_id = p.parcel_id
WHERE r.parcel_id IS NULL
ORDER BY p.parcel_id;

\echo '6. Единицы измерения и площади'

SELECT
    count(*) FILTER (
        WHERE abs(ST_Area(geom::geography) - area_m2) > area_m2 * 0.01
    ) AS area_mismatch_gt_1pct,
    min(area_m2) AS min_declared_m2,
    max(area_m2) AS max_declared_m2,
    round(min(ST_Area(geom::geography))::numeric, 2) AS min_computed_m2,
    round(max(ST_Area(geom::geography))::numeric, 2) AS max_computed_m2,
    round(max(abs(ST_Area(geom::geography) - area_m2))::numeric, 2)
        AS max_difference_m2
FROM project.parcel;

\echo '7. Распределение по категориям, статусам и типам прав'

SELECT 'category' AS dimension, category AS value, count(*) AS n
FROM project.parcel
GROUP BY category
UNION ALL
SELECT 'status', status, count(*)
FROM project.parcel
GROUP BY status
UNION ALL
SELECT 'right_type', right_type, count(*)
FROM project.right_record
GROUP BY right_type
ORDER BY dimension, value;
