# Smoke tests for SkyRoute business integrity

Run this test script only after `001_schema.sql` has been applied successfully to a test database:

```bash
docker compose exec -T db psql \
  -v ON_ERROR_STOP=1 \
  -U skyroute_app \
  -d skyroute \
  < database/sql/tests/001_business_integrity_smoke_test.sql
```

The script creates fixture rows in a transaction, exercises expected-success and expected-failure cases, and ends with `ROLLBACK`, so the fixture rows are not retained. PostgreSQL identity sequences may still advance after rollback; this is normal.

The test script is intended for the empty, freshly initialized SkyRoute schema created by `database/sql/001_schema.sql`. Run it against a dedicated test database, not a database containing important data.

## Проверка функций, процедуры и аудита

После применения чистой схемы либо миграций `002`, `003`, `004` выполните:

```bash
docker compose exec -T db psql \
  -v ON_ERROR_STOP=1 \
  -U skyroute_app \
  -d skyroute \
  < database/sql/tests/002_booking_routines_audit_smoke_test.sql
```

Тест проверяет доступность мест, создание бронирования с ценой-снимком, аудит, отмену, освобождение и повторную продажу места, а также откат составной операции при ошибке. Все тестовые данные и строки аудита откатываются.


## Аналитические представления и материализованный отчёт

После миграции `006_install_analytics.sql` выполните:

```bash
docker compose exec -T db psql \\
  -v ON_ERROR_STOP=1 -U skyroute_app -d skyroute \\
  < database/sql/tests/003_analytics_smoke_test.sql
```

Тест создаёт изолированный маршрут, рейс, два места, тариф и два билета с известной суммой. Он проверяет ожидаемые результаты двух VIEW, контрольной аналитической агрегации и MATERIALIZED VIEW после обновления. В конце транзакция откатывается.
