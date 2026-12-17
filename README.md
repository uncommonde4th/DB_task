# Система бронирования авиабилетов

## Стек
- Python 3.12+
- Django 5.2
- PostgreSQL 16
- HTML, CSS, JavaScript, Django Templates
- Docker Compose

## Быстрый запуск через Docker

```bash
docker compose up --build
```

Откройте http://localhost:8000

Для создания администратора:

```bash
docker compose exec web python manage.py createsuperuser
```

## Тесты

```bash
docker compose --profile tools run --rm test-sql
docker compose --profile tools run --rm test-app
```

## Генерация большого набора данных

```bash
docker compose --profile tools run --rm seed-performance
```

## Локальный запуск без Docker

Требуется установленный PostgreSQL. Создайте БД и пользователя согласно `.env`,
затем выполните:

```bash
python -m venv .venv
source .venv/bin/activate          # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env
python manage.py makemigrations catalog flights bookings
python manage.py migrate
python manage.py runserver
```

## Структура

```text
skyroute/
├── config/                 # настройки Django и корневые URL
├── apps/
│   ├── catalog/            # аэропорты, самолёты, места, выходы
│   ├── flights/            # рейсы, выходы рейсов, тарифы
│   └── bookings/           # пассажиры, бронирования, билеты
├── templates/              # HTML-шаблоны
├── static/                 # CSS, JavaScript, изображения
├── database/
│   ├── sql/                # SQL-схема, аналитика, функции, триггеры
│   ├── seeds/              # загрузка тестовых данных
│   └── performance/        # EXPLAIN ANALYZE и результаты измерений
├── tests/                  # интеграционные и сценарные тесты
├── Dockerfile
├── compose.yaml
└── manage.py
```

## Принцип разделения ответственности

- `catalog`: справочники и инфраструктура аэропортов/самолётов.
- `flights`: расписание, маршруты, тарифы и назначение выходов.
- `bookings`: пассажиры, бронирования и выписанные билеты.
- `database/sql`: возможности PostgreSQL, которые важно демонстрировать отдельно от ORM.
- `templates` и `static`: интерфейс. Не размещайте SQL и бизнес-правила во frontend.

## Командная работа

Предлагаемое распределение для команды из трёх человек:

1. **Тимлид / интеграция:** архитектура, Django-проект, Docker, интеграция модулей, README, общие проверки.
2. **Участник по PostgreSQL:** схема и нормализация, ограничения, функции, триггеры, аудит, транзакции, конкурентный доступ.
3. **Участник по приложению:** страницы, формы, поиск/фильтрация рейсов, сценарии бронирования, UX.