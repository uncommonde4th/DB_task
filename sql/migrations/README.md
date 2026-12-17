# SQL migrations

Миграции предназначены для существующей PostgreSQL-БД и выполняются последовательно через `psql` либо согласуются с Backend для включения в Django migrations.

1. `002_upgrade_existing_schema.sql` — добавляет часовой пояс аэропорта и статусы, приводит временные поля к `TIMESTAMPTZ`, добавляет ограничения, составную ссылку на тариф, запрет пересекающихся периодов и частичную уникальность действующего места.
2. `003_install_business_integrity_triggers.sql` — устанавливает межтабличные триггеры проверки аэропорта выхода, самолёта и места, класса тарифа, срока продажи и сохранности исторических данных.

Перед применением сделайте резервную копию. Миграция `003` допускает повторный запуск: триггеры пересоздаются, функции обновляются.

3. `004_install_booking_routines_and_audit.sql` — создаёт функцию доступных мест, атомарную функцию создания бронирования с билетами, процедуру отмены бронирования и аудит таблиц `bookings`/`tickets`. Выполняется после `002` и `003`. Миграция допускает повторный запуск.


## Migration 005 — booking_date default and routine fix

Apply `005_fix_booking_date_default_and_routine.sql` to databases that already ran migrations 002 and 004. It sets a database-level default for `bookings.booking_date` and reinstalls the corrected booking routine, which now supplies `booking_date` explicitly. Run the migration through `psql -f` so `\ir` resolves correctly.


6. `006_install_analytics.sql` — устанавливает два обычных представления и материализованное представление месячных продаж, а также процедуру его обновления. Запускается после 005. Выполнять через `psql -f`, так как миграция использует `\ir`.
