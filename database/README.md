# PostgreSQL-часть SkyRoute

Рабочая область участника, отвечающего за PostgreSQL.

- `sql/001_schema.sql` — схема для чистого развёртывания.
- `sql/migrations/` — SQL-миграции для уже существующей БД.
- `sql/analytics/` — аналитические запросы и отчёты.
- `sql/routines/` — функции и процедуры.
- `sql/triggers/` — триггеры бизнес-правил и аудит.
- `sql/transactions/` — составные операции и конкурентные сценарии.
- `sql/indexes/` — оптимизация и измерения.
- `sql/tests/` — smoke-тесты ограничений, routines и аудита.
- `seeds/` — воспроизводимые наборы данных, пакетная загрузка и проверка объёмов.

Не запускайте `sql/001_schema.sql` поверх БД, уже созданной Django migrations: для существующей БД используйте миграции из `sql/migrations/`.

## Test datasets

See `seeds/README.md`. The Python generator creates a 1,200-ticket demo dataset and a performance dataset with at least 100,000 core operational rows using PostgreSQL COPY in a single transaction. It validates generated data, relies on database constraints/triggers for server-side validation, and rolls back the complete load on errors.

## Concurrent booking test

See `sql/transactions/README.md` for the two-session concurrency demonstration. It verifies that the database prevents two independent transactions from issuing the same seat on one flight.


## Booking date compatibility

The booking routine explicitly writes `booking_date` because Django's `auto_now_add=True` is not a database-level default. For an already upgraded database, apply SQL migration `sql/migrations/005_fix_booking_date_default_and_routine.sql`.


## Аналитика

В `sql/analytics/` находится восемь SQL-запросов, два комплексных отчёта, два обычных представления и месячное материализованное представление. Установка выполняется миграцией `sql/migrations/006_install_analytics.sql`. Для обновления агрегата используется `CALL public.skyroute_refresh_monthly_route_sales();`.
