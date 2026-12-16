# SQL-часть проекта SkyRoute

## Назначение файлов

- `001_schema.sql` — полная схема PostgreSQL для создания новой пустой БД; через `\\ir` подключает бизнес-триггеры.
- `migrations/002_upgrade_existing_schema.sql` — обновление исходной схемы с сохранением существующих строк.
- `migrations/003_install_business_integrity_triggers.sql` — установка межтабличных бизнес-проверок на существующей БД.
- `triggers/` — бизнес-правила и аудит.
- `analytics/` — не менее 8 содержательных запросов и два комплексных отчёта.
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
