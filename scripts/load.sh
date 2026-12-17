#!/usr/bin/env bash
set -euo pipefail

# Загрузка учебного кадастра в PostgreSQL/PostGIS.
# Источник: учебный синтетический набор курса, Chapter 04
#   (cadastral_parcels.geojson, cadastral_rights.csv).
# Данные не являются реальным кадастром; используются в учебных целях.
# Источник и условия использования описаны в README.md.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DB="${PGDATABASE:-geo_lab}"
DATA_DIR="${DATA_DIR:-$ROOT_DIR/data}"
PSQL="${PSQL:-psql}"
OGR2OGR="${OGR2OGR:-ogr2ogr}"
PG_USER="${PGUSER:-$(id -un)}"

for file in cadastral_parcels.geojson cadastral_rights.csv; do
    if [[ ! -f "$DATA_DIR/$file" ]]; then
        echo "Не найден файл: $DATA_DIR/$file" >&2
        exit 1
    fi
done

if ! command -v "$PSQL" >/dev/null 2>&1; then
    echo "Не найден psql. Установите PostgreSQL или задайте PSQL." >&2
    exit 1
fi

if ! command -v "$OGR2OGR" >/dev/null 2>&1; then
    echo "Не найден ogr2ogr. Добавьте GDAL в PATH или задайте OGR2OGR." >&2
    exit 1
fi

if ! "$PSQL" -d "$DB" -Atc "SELECT 1 FROM project.parcel LIMIT 1" >/dev/null 2>&1; then
    echo "Схема project не найдена. Сначала примените sql/project_schema.sql." >&2
    exit 1
fi

if [[ "${RESET:-0}" == "1" ]]; then
    "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -c \
        "TRUNCATE project.right_record, project.parcel RESTART IDENTITY;"
else
    count="$("$PSQL" -d "$DB" -Atc "SELECT count(*) FROM project.parcel;")"
    if [[ "$count" != "0" ]]; then
        echo "Таблица project.parcel уже содержит $count строк." >&2
        echo "Для перезагрузки установите RESET=1." >&2
        exit 1
    fi
fi

"$PSQL" -d "$DB" -v ON_ERROR_STOP=1 <<'SQL'
DROP SCHEMA IF EXISTS staging CASCADE;
CREATE SCHEMA staging;
SQL

"$OGR2OGR" -f PostgreSQL "PG:dbname=$DB user=$PG_USER" \
    "$DATA_DIR/cadastral_parcels.geojson" \
    -nln staging.parcel -nlt POLYGON -lco GEOMETRY_NAME=geom

"$PSQL" -d "$DB" -v ON_ERROR_STOP=1 <<SQL
CREATE TABLE staging.right_record (
    parcel_id integer,
    right_type text,
    owner text,
    registered_at date
);
\copy staging.right_record FROM '$DATA_DIR/cadastral_rights.csv' CSV HEADER
SQL

"$PSQL" -d "$DB" -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;

INSERT INTO project.parcel
    (parcel_id, cadastral_no, category, status, area_m2, address, geom)
SELECT
    parcel_id, cadastral_no, category, status, area_m2, address, geom
FROM staging.parcel;

INSERT INTO project.right_record
    (parcel_id, right_type, owner, registered_at)
SELECT
    parcel_id, right_type, owner, registered_at
FROM staging.right_record;

COMMIT;
SQL

"$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -c \
    "DROP SCHEMA staging CASCADE; ANALYZE project.parcel; ANALYZE project.right_record;"

"$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -f "$ROOT_DIR/sql/checks.sql"
