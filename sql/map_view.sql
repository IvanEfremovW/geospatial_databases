-- Слой для карты курсового проекта.
-- Представление соединяет участок с фактом наличия прав и сохраняет
-- геометрию в EPSG:4326. Используется в QGIS-проекте map.qgs.
--
-- Запуск: psql -d geo_lab -f sql/map_view.sql

CREATE OR REPLACE VIEW project.parcel_map AS
SELECT
    p.parcel_id,
    p.cadastral_no,
    p.category,
    p.status,
    p.area_m2,
    p.address,
    p.geom,
    count(r.parcel_id)::integer AS rights_count,
    (count(r.parcel_id) > 0) AS has_rights
FROM project.parcel p
LEFT JOIN project.right_record r ON r.parcel_id = p.parcel_id
GROUP BY p.parcel_id;

COMMENT ON VIEW project.parcel_map IS
    'Участки с признаком наличия прав для карты QGIS.';
