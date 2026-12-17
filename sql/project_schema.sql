-- Курсовой проект: учебный кадастр участков и прав.
--
-- Тема: кадастровые участки и права (учебные данные).
-- Проверяемый вопрос: какие участки не имеют зарегистрированных прав
-- и как они распределены по категориям, статусам и пространственному положению;
-- согласуются ли заявленные площади участков с их геометрией?
--
-- Источник данных: учебный синтетический набор Chapter 04
-- (data/cadastral_parcels.geojson, data/cadastral_rights.csv),
-- не реальный кадастр.
-- СУБД: PostgreSQL 18 + PostGIS 3.6.4. Геометрия: EPSG:4326.
-- parcel_id — ключ исходного набора; right_id — суррогатный ключ.
--
-- Применение:
--   psql -d geo_lab -v ON_ERROR_STOP=1 -f sql/project_schema.sql

CREATE SCHEMA IF NOT EXISTS project;
SET search_path = project, public;

CREATE TABLE project.parcel (
    parcel_id integer PRIMARY KEY,
    cadastral_no text NOT NULL UNIQUE,
    category text NOT NULL
        CHECK (category IN ('residential', 'commercial', 'industrial', 'green')),
    status text NOT NULL DEFAULT 'active'
        CHECK (status IN ('active', 'blocked', 'archived')),
    area_m2 numeric(12, 2) NOT NULL CHECK (area_m2 > 0),
    address text NOT NULL,
    geom geometry(Polygon, 4326) NOT NULL,
    CONSTRAINT parcel_geom_valid CHECK (ST_IsValid(geom))
);

CREATE TABLE project.right_record (
    right_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parcel_id integer NOT NULL
        REFERENCES project.parcel (parcel_id) ON DELETE RESTRICT,
    right_type text NOT NULL
        CHECK (right_type IN ('ownership', 'lease')),
    owner text NOT NULL,
    registered_at date NOT NULL,
    CONSTRAINT right_record_unique
        UNIQUE (parcel_id, right_type, owner, registered_at)
);

CREATE INDEX parcel_geom_gix ON project.parcel USING GIST (geom);
CREATE INDEX parcel_category_status_idx ON project.parcel (category, status);
CREATE INDEX right_record_parcel_idx ON project.right_record (parcel_id);
CREATE INDEX right_record_type_idx ON project.right_record (right_type);
CREATE INDEX right_record_registered_at_idx ON project.right_record (registered_at);

COMMENT ON SCHEMA project IS
    'Схема курсового проекта: учебный кадастр участков и прав.';

COMMENT ON TABLE project.parcel IS
    'Учебные кадастровые участки (синтетические данные).';
COMMENT ON COLUMN project.parcel.parcel_id IS
    'Идентификатор участка; совпадает с parcel_id исходного набора.';
COMMENT ON COLUMN project.parcel.cadastral_no IS
    'Учебный кадастровый номер; уникальный.';
COMMENT ON COLUMN project.parcel.category IS
    'Категория участка: residential, commercial, industrial, green.';
COMMENT ON COLUMN project.parcel.status IS
    'Статус участка: active, blocked, archived.';
COMMENT ON COLUMN project.parcel.area_m2 IS
    'Заявленная площадь, кв. м; проверяется по геометрии.';
COMMENT ON COLUMN project.parcel.address IS
    'Учебный адрес участка.';
COMMENT ON COLUMN project.parcel.geom IS
    'Граница участка, Polygon, EPSG:4326.';

COMMENT ON TABLE project.right_record IS
    'Записи о правах на участки; связь с parcel по parcel_id.';
COMMENT ON COLUMN project.right_record.right_id IS
    'Идентификатор записи о праве.';
COMMENT ON COLUMN project.right_record.parcel_id IS
    'Ссылка на участок.';
COMMENT ON COLUMN project.right_record.right_type IS
    'Тип права: ownership или lease.';
COMMENT ON COLUMN project.right_record.owner IS
    'Правообладатель.';
COMMENT ON COLUMN project.right_record.registered_at IS
    'Дата регистрации права.';
