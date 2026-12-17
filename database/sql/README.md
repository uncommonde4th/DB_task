# SQL-часть проекта SkyRoute

## Назначение файлов

- `001_schema.sql` — полная схема PostgreSQL для создания новой пустой БД; подключает бизнес-триггеры, аудит и процедуры.
- `migrations/002_upgrade_existing_schema.sql` — обновление исходной схемы с сохранением существующих строк.
- `migrations/003_install_business_integrity_triggers.sql` — установка межтабличных бизнес-проверок на существующей БД.
- `triggers/001_business_integrity.sql` — межтабличные бизнес-правила.
- `triggers/002_audit.sql` — аудит изменений `bookings` и `tickets`, защита журнала от обычных UPDATE/DELETE.
- `routines/001_booking_routines.sql` — получение доступных мест, атомарное создание бронирования с билетами и отмена бронирования.
- `analytics/` — 8 содержательных запросов, два комплексных отчёта, два VIEW и один MATERIALIZED VIEW с процедурой обновления.
- `routines/` — функции и процедуры PostgreSQL.
- `transactions/` — составные операции и конкурентные сценарии.
- `indexes/` — индексы, EXPLAIN ANALYZE и сравнение планов.
- `../../seeds/` — воспроизводимые тестовые данные и пакетная загрузка.

## Чистая установка

```bash
psql -v ON_ERROR_STOP=1 -d skyroute -f database/sql/001_schema.sql
```

Команда должна запускаться через `psql`, поскольку основной файл подключает SQL-фрагмент триггеров командой `\\ir`.

## Обновление существующей БД

Сначала сделайте резервную копию:

```bash
pg_dump -Fc -d skyroute -f skyroute_before_db_upgrade.dump
```

Затем последовательно выполните:

```bash
psql -v ON_ERROR_STOP=1 -d skyroute -f database/sql/migrations/002_upgrade_existing_schema.sql
psql -v ON_ERROR_STOP=1 -d skyroute -f database/sql/migrations/003_install_business_integrity_triggers.sql
psql -v ON_ERROR_STOP=1 -d skyroute -f database/sql/migrations/004_install_booking_routines_and_audit.sql
psql -v ON_ERROR_STOP=1 -d skyroute -f database/sql/migrations/005_fix_booking_date_default_and_routine.sql
psql -v ON_ERROR_STOP=1 -d skyroute -f database/sql/migrations/006_install_analytics.sql
```

Не запускайте `001_schema.sql` поверх уже созданной БД.

## Архитектурные соглашения

- Время рейсов, бронирований и билетов хранится как `TIMESTAMPTZ`.
- `flight_prices.valid_from` и `valid_to` — включительные календарные даты продажи; дата продажи определяется в `Europe/Moscow`, как и часовой пояс Django-приложения.
- Для одного рейса и класса места периоды продаж не могут пересекаться.
- `tickets.price` — снимок цены на момент продажи.
- Отменённые бронирования и билеты сохраняются; после отмены билета место освобождается.
- `total_seats` пока сохранён для совместимости с текущей Django-моделью; его удаление требует согласованного изменения Backend.
- SQL миграции должны быть согласованы с Django migrations до интеграции приложения.

## Проверка бизнес-ограничений

После чистой установки схемы можно выполнить smoke-тесты:

```bash
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U skyroute_app -d skyroute \
  < database/sql/tests/001_business_integrity_smoke_test.sql
```

Тесты создают фиктивные записи в транзакции и завершаются `ROLLBACK`. Они проверяют межтабличные триггеры, тарифные периоды, снимок цены, уникальность активного места, отмену и повторную продажу.

## Функции, процедуры и аудит

- `skyroute_get_available_seats(flight_id, sale_at)` возвращает места без действующих билетов и доступный на дату продажи тариф.
- `skyroute_create_booking_with_tickets(passenger_id, booking_code, tickets_json)` атомарно создаёт одно бронирование и один или несколько билетов. JSON-массив должен содержать `flight_id`, `price_id`, `seat_id` и `ticket_number` для каждого билета. Цена устанавливается проверочным триггером из тарифа.
- `skyroute_cancel_booking(booking_id)` отменяет все действующие билеты бронирования, затем само бронирование. Повторная отмена идемпотентна.
- `audit_log` хранит старые и новые JSONB-значения при INSERT/UPDATE/DELETE в `bookings` и `tickets`.

Проверка: `database/sql/tests/002_booking_routines_audit_smoke_test.sql`. Тест выполняется внутри транзакции и заканчивается `ROLLBACK`.

## Генерация тестовых данных

Инструкции и команды пакетной загрузки находятся в `database/seeds/README.md`.
Генератор `database/seeds/generate_test_data.py` создаёт демонстрационный набор
и отдельный производительный набор свыше 100 000 строк в основных операционных таблицах.


## Аналитика и представления

- Установка на существующей БД: `database/sql/migrations/006_install_analytics.sql`.
- Два представления: `v_flight_sales_summary` и `v_confirmed_booking_details`.
- Материализованное представление: `mv_monthly_route_sales`.
- Обновление: `CALL public.skyroute_refresh_monthly_route_sales();`.
- Восемь аналитических запросов находятся в `database/sql/analytics/01_*.sql` … `08_*.sql`.
- `07_report_flight_performance.sql` и `08_report_sales_dynamics.sql` — комплексные отчёты с несколькими этапами CTE.
- Проверка аналитики на контрольных данных: `database/sql/tests/003_analytics_smoke_test.sql`.

Установка выполняется через `psql -f`, поскольку миграция подключает SQL-файлы командой `\\ir`.

## Производительность

Для анализа планов используйте `indexes/001_performance_baseline.sql`. Перед baseline пересоздайте performance-набор с годовой историей бронирований (`generate_test_data.py --mode performance --reset`). Индексы-кандидаты находятся в `indexes/002_create_optimization_indexes.sql`; применять их следует только после сохранения свежего baseline.
