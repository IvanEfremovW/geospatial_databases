# Учебный кадастр участков и прав

Курсовой проект по дисциплине «Геопространственные базы данных».

Команды, SQL-запросы и проверки включены в соответствующие подразделы
разделов 3 и 4.

Файлы сгруппированы: `data/` — исходные данные проекта; `sql/` — DDL,
проверки, запросы и представление; `scripts/` — загрузка данных;
`map/` — QGIS-проект и карта. Имена `project_schema.sql` и
`project_queries.sql` сохранены, поскольку они заданы требованиями курса;
остальные файлы не используют префикс `project_`.

## Содержание

1. Вопрос
2. Данные
3. Метод
   3.1. Схема
   3.2. Загрузка и проверки
   3.3. Запросы
   3.4. Карта
4. Результаты
   4.1. Результаты запросов
   4.2. Проверка качества
   4.3. Карта
5. Ограничения
6. Выводы

## 1. Вопрос

**Тема:** кадастровые участки и права (учебные данные): полнота прав и
качество геометрии.

**Проверяемый вопрос:** какие участки не имеют зарегистрированных прав и
как они распределены по категориям, статусам и пространственному
положению; согласуются ли заявленные площади участков с их геометрией.

Кадастровый учёт требует полноты зарегистрированных прав и достоверности
площади. Пропуск права искажает юридический статус участка, а расхождение
площади — пространственные и налоговые решения. В учебной постановке
проверяется, как геоБД выявляет оба типа проблем на ограниченном наборе.

## 2. Данные

- Источник: учебный синтетический набор Chapter 04 курса
  «Геопространственные базы данных».
- Файлы: `data/cadastral_parcels.geojson`,
  `data/cadastral_rights.csv`.
- Объём: 25 кадастровых участков и 19 записей о правах.
- Пространственные данные: полигоны участков, SRID 4326; площади заданы в
  квадратных метрах (`area_m2`).
- Характер данных: синтетическая сетка 5×5 участков около
  Санкт-Петербурга; это не реальный кадастр.
- Условия использования: учебные материалы курса; отдельная открытая
  лицензия не заявлена.

## 3. Метод

### 3.1. Схема

Файл [sql/project_schema.sql](sql/project_schema.sql) создаёт схему
`project` с двумя связанными таблицами:

- `project.parcel` — участок: `parcel_id` (PK), `cadastral_no` (UNIQUE),
  `category`, `status`, `area_m2`, `address`, `geom geometry(Polygon, 4326)`;
- `project.right_record` — право: `right_id` (PK), `parcel_id` (FK),
  `right_type`, `owner`, `registered_at`.

Связь: `parcel 1 — N right_record`. Права вынесены в отдельную таблицу,
чтобы не дублировать сведения о правообладателях. Ограничения проверяют
допустимые категории, статусы, право, положительную площадь и валидность
геометрии; для геометрии создан GiST-индекс, для ключей, категорий,
статусов, типов и дат — B-tree-индексы.

Применение схемы:

```bash
psql -d geo_lab -f sql/project_schema.sql
```

### 3.2. Загрузка и проверки

[scripts/load.sh](scripts/load.sh) загружает GeoJSON через `ogr2ogr`,
CSV через `\copy`, переносит данные в таблицы схемы `project` и запускает
[sql/checks.sql](sql/checks.sql). Запуск:

```bash
./scripts/load.sh
```

Для перезагрузки используется `RESET=1 ./scripts/load.sh`; при отсутствии
`ogr2ogr` в `PATH` задаётся переменная `OGR2OGR`. Проверяются количество
строк, ключи и дубликаты, пропуски, тип и SRID геометрии, её валидность,
внешние ключи-сироты, участки без прав и площади в квадратных метрах:

| Блок | Что проверяется | Как проверяется | Ожидание |
|---|---|---|---|
| 1 | Число строк в таблицах | `count(*)` для `project.parcel` и `project.right_record` | 25 участков, 19 прав |
| 2 | Ключи и дубликаты | `GROUP BY ... HAVING count(*) > 1` по `parcel_id`, `cadastral_no` и естественному ключу права `(parcel_id, right_type, owner, registered_at)` | 0, 0, 0 |
| 3 | Пропуски в обязательных полях | поиск `IS NULL` по всем обязательным полям участка и права | 0, 0 |
| 4 | Тип, SRID и валидность геометрии | `GeometryType(geom)`, `ST_SRID(geom)`, `count(*)`, `ST_IsValid(geom)` | `POLYGON`, `4326`, 25, 0 невалидных |
| 5 | Связи между таблицами | `LEFT JOIN` ищет права без участка и участки без прав; отдельный запрос выводит список последних | 0 сиротских FK, 6 участков без прав |
| 6 | Единицы измерения и площади | сравнение `area_m2` с `ST_Area(geom::geography)`; число расхождений больше 1%, минимумы, максимумы и максимальная разница | 0 расхождений, 7700.00 м² заявлено, 7701.87–7701.88 м² вычислено, разница 1.88 м² |
| 7 | Распределение данных | `GROUP BY` по `category`, `status` и `right_type` | `commercial=6`, `green=6`, `industrial=6`, `residential=7`; `active=24`, `blocked=1`; `lease=6`, `ownership=13` |

Отдельный запуск проверок:

```bash
psql -d geo_lab -f sql/checks.sql
```

Блок 5.1 выводит участки без зарегистрированных прав: `parcel_id` 3, 7,
11, 15, 19 и 23. Все они имеют категорию `green` и статус `active`.

### 3.3. Запросы

[sql/project_queries.sql](sql/project_queries.sql) содержит шесть
запросов: пять обязательных типов и собственный вопрос. `ST_Contains`
выбран для проверки принадлежности центральной точки участку; `ST_DWithin` с
`geography` — для расстояний в метрах; `ST_Area(geom::geography)` — для
площадей в квадратных метрах; `ST_IsValidReason` и `EXPLAIN` — для
контроля качества и плана; `LEFT JOIN` с `count(s.parcel_id)` сохраняет
нулевые группы.

Запуск:

```bash
psql -d geo_lab -f sql/project_queries.sql
```

#### 3.3.1. Фильтр и соединение

Участки с правом собственности и их правообладатели.

```sql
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
```

#### 3.3.2. Агрегат с GROUP BY

Участки, наличие прав и суммарная площадь по категориям. CTE
`secured_parcels` содержит один `parcel_id` на участок, поэтому участок с
несколькими правами не увеличивает число строк и площадь. Нулевые группы
сохраняются через `LEFT JOIN`; число участков с правами считается через
`count(s.parcel_id)`, а не через `count(*)`.

```sql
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
```

#### 3.3.3. Пространственный предикат ST_Contains

Участок, содержащий центр территории. Центр определён как центроид
коллекции геометрий всех участков (`ST_Collect`).

```sql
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
```

#### 3.3.4. Расстояние ST_DWithin

Участки в радиусе 150 м от участка 1. Используется `geography`, поэтому
число 150 задано в метрах, а не в градусах.

```sql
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
```

#### 3.3.5. Проверка качества и EXPLAIN

Запрос 5a проверяет невалидные геометрии; запрос 5b показывает план
запроса с фильтром по категории.

```sql
SELECT
    p.parcel_id,
    ST_IsValidReason(p.geom) AS reason
FROM project.parcel p
WHERE NOT ST_IsValid(p.geom);

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    p.parcel_id,
    p.cadastral_no
FROM project.parcel p
WHERE p.category = 'residential';
```

#### 3.3.6. Собственный вопрос

Участки без зарегистрированных прав, их площадь и удалённость от центра
территории. Центр тот же, что в запросе 3.3.3.

```sql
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
```

### 3.4. Карта

QGIS-проект [map/map.qgs](map/map.qgs) использует два слоя из
представления `project.parcel_map`: все 25 участков и участки с
`rights_count = 0` (6 красных участков). Слои читаются из PostGIS. Для
масштабной линейки в метрах карта отображается в EPSG:32636; исходные
слои хранятся в EPSG:4326. На макете есть заголовок, легенда, масштабная
линейка, указатель севера, подписи, источник и контрольные числа.

Создание представления и открытие проекта:

```bash
psql -d geo_lab -f sql/map_view.sql
qgis map/map.qgs
```

Проект QGIS запрашивает пароль PostgreSQL для роли `nixosuser`; пароль в
файл проекта не записывается.

| Файл | Назначение |
|---|---|
| [data/cadastral_parcels.geojson](data/cadastral_parcels.geojson) | Исходные кадастровые участки |
| [data/cadastral_rights.csv](data/cadastral_rights.csv) | Исходные записи о правах |
| [sql/project_schema.sql](sql/project_schema.sql) | DDL: таблицы, ключи, ограничения, индексы |
| [scripts/load.sh](scripts/load.sh) | Загрузка GeoJSON и CSV, запуск проверок |
| [sql/checks.sql](sql/checks.sql) | Проверки качества данных |
| [sql/project_queries.sql](sql/project_queries.sql) | Шесть SQL-запросов |
| [sql/map_view.sql](sql/map_view.sql) | Представление `project.parcel_map` |
| [map/map.qgs](map/map.qgs), [map/map_attachments.zip](map/map_attachments.zip) | QGIS-проект и его стили |
| [map/map.png](map/map.png), [map/map.pdf](map/map.pdf) | Карта в PNG и PDF |

`map/map_attachments.zip` должен лежать рядом с `map/map.qgs`.

## 4. Результаты

### 4.1. Результаты запросов

Из 25 участков 19 имеют зарегистрированные права: 13 — `ownership`,
6 — `lease`. Шесть участков без прав (`parcel_id` 3, 7, 11, 15, 19, 23)
имеют категорию `green` и статус `active`; они находятся в 74–177 м от
центра территории. Центр территории расположен в участке 13.

#### 4.1.1. Фильтр и соединение

Результат — 13 строк:

| parcel_id | cadastral_no | category | owner | registered_at |
|---:|---|---|---|---|
| 1 | 78:31:1001:1 | residential | ООО «Учебный кадастр» | 2019-01-01 |
| 2 | 78:31:1002:2 | commercial | ООО «Учебный кадастр» | 2019-01-01 |
| 5 | 78:31:1005:5 | residential | ООО «Учебный кадастр» | 2019-01-01 |
| 6 | 78:31:1006:6 | commercial | ООО «Учебный кадастр» | 2019-01-01 |
| 9 | 78:31:1009:9 | residential | ООО «Учебный кадастр» | 2019-01-01 |
| 10 | 78:31:1010:10 | commercial | ООО «Учебный кадастр» | 2019-01-01 |
| 13 | 78:31:1013:13 | residential | ООО «Учебный кадастр» | 2019-01-01 |
| 14 | 78:31:1014:14 | commercial | ООО «Учебный кадастр» | 2019-01-01 |
| 17 | 78:31:1017:17 | residential | ООО «Учебный кадастр» | 2019-01-01 |
| 18 | 78:31:1018:18 | commercial | ООО «Учебный кадастр» | 2019-01-01 |
| 21 | 78:31:1021:21 | residential | ООО «Учебный кадастр» | 2019-01-01 |
| 22 | 78:31:1022:22 | commercial | ООО «Учебный кадастр» | 2019-01-01 |
| 25 | 78:31:1025:25 | residential | ООО «Учебный кадастр» | 2019-01-01 |

#### 4.1.2. Агрегат с GROUP BY

| category | parcels | parcels_with_rights | parcels_without_rights | total_area_m2 |
|---|---:|---:|---:|---:|
| commercial | 6 | 6 | 0 | 46211.24 |
| green | 6 | 0 | 6 | 46211.24 |
| industrial | 6 | 6 | 0 | 46211.25 |
| residential | 7 | 7 | 0 | 53913.12 |

#### 4.1.3. Пространственный предикат ST_Contains

| parcel_id | cadastral_no | category | status |
|---:|---|---|---|
| 13 | 78:31:1013:13 | residential | active |

#### 4.1.4. Расстояние ST_DWithin

Результат — 8 участков:

| parcel_id | cadastral_no | category | distance_m |
|---:|---|---|---:|
| 2 | 78:31:1002:2 | commercial | 6 |
| 6 | 78:31:1006:6 | commercial | 6 |
| 7 | 78:31:1007:7 | green | 8 |
| 3 | 78:31:1003:3 | green | 82 |
| 8 | 78:31:1008:8 | industrial | 82 |
| 11 | 78:31:1011:11 | green | 122 |
| 12 | 78:31:1012:12 | industrial | 122 |
| 13 | 78:31:1013:13 | residential | 147 |

#### 4.1.5. Проверка качества и EXPLAIN

Результат 5a — 0 строк: невалидных геометрий нет. Это согласуется с
ограничением `parcel_geom_valid`, которое проверяет `ST_IsValid(geom)`.

План 5b:

```text
Seq Scan on parcel p
  Filter: (category = 'residential'::text)
  Rows Removed by Filter: 18
  Buffers: shared hit=1
```

Планировщик выбрал `Seq Scan`: таблица содержит всего 25 строк, поэтому
полный проход дешевле индексного поиска. GiST-индекс по геометрии и
B-tree-индексы по атрибутам нужны для больших объёмов; это согласуется с
замечанием лекции, что `Seq Scan` не всегда плох, а `Index Scan` не всегда
хорош.

#### 4.1.6. Собственный вопрос

Результат — 6 участков:

| parcel_id | cadastral_no | category | status | area_m2 | distance_to_center_m |
|---:|---|---|---|---:|---:|
| 7 | 78:31:1007:7 | green | active | 7701.87 | 74 |
| 19 | 78:31:1019:19 | green | active | 7701.88 | 74 |
| 11 | 78:31:1011:11 | green | active | 7701.87 | 117 |
| 15 | 78:31:1015:15 | green | active | 7701.88 | 117 |
| 3 | 78:31:1003:3 | green | active | 7701.87 | 177 |
| 23 | 78:31:1023:23 | green | active | 7701.87 | 177 |

### 4.2. Проверка качества

Проверки из раздела 3.2 дали ожидаемые значения: 25 участков и 19 прав;
дубликатов, пропусков, невалидных геометрий и внешних ключей-сирот — 0;
тип геометрии — `POLYGON`, SRID 4326; участков без прав — 6.

Заявленная площадь всех участков — 7700.00 м²; площадь, вычисленная по
геометрии, — 7701.87–7701.88 м². Максимальная разница составляет 1.88 м²,
то есть около 0,024%, что меньше принятого порога 1%.

### 4.3. Карта

![Карта участков без зарегистрированных прав](map/map.png)

*Рисунок 1. Участки без прав выделены красным; подписи — `parcel_id`.
Источник и контрольные числа указаны на макете.*

## 5. Ограничения

- На участок приходится не более одного права; истории и множественных
  прав данные не демонстрируют.
- Участки не пересекаются и не касаются друг друга; все 25 находятся
  внутри AOI. Пространственный предикат `ST_Contains` возвращает все
  участки и не выполняет содержательную фильтрацию.
- Участки расположены компактно; для расстояний выбран порог 150 м,
  поскольку большие пороги включают все пары.
- Заявленные площади в исходных данных округлены; расхождение с
  вычисленной площадью учтено допуском 1% (раздел 4.2).
- Нет внешней валидации, реальной кадастровой истории и базовой
  топоосновы; карта является тематической.

## 6. Выводы

Основной результат: 6 из 25 участков не имеют зарегистрированных прав;
все они относятся к категории `green` и статусу `active`. Остальные 19
участков обеспечены правами. Заявленные площади согласуются с
геометрией в пределах 1%, что подтверждает внутреннюю согласованность
набора.

Проект демонстрирует воспроизводимый цикл «схема → данные → проверки →
SQL → карта». Для реального кадастрового применения требуются реальные
данные, история прав, множественные правообладатели и внешняя проверка.
