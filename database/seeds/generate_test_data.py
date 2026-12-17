#!/usr/bin/env python3
"""Generate reproducible SkyRoute demo/performance data in PostgreSQL.

Requires psycopg 3 (already included in the project's requirements.txt).
All rows for one run are loaded in a single transaction using PostgreSQL COPY.
"""

from __future__ import annotations

import argparse
import csv
import math
import os
import random
import re
import sys
from datetime import date, datetime, time, timedelta
from decimal import Decimal
from pathlib import Path
from typing import Iterable, Sequence
from zoneinfo import ZoneInfo

try:
    import psycopg
except ImportError:
    print(
        "ERROR: psycopg 3 is not installed. Run this script in the project's "
        "web image or install requirements.txt.",
        file=sys.stderr,
    )
    raise SystemExit(2)

MOSCOW = ZoneInfo("Europe/Moscow")
SEAT_COLUMNS = "ABCD"
SEAT_COUNT = 40
SEAT_CLASSES = ("ECONOMY", "BUSINESS", "FIRST")

FIRST_NAMES = (
    "Александр",
    "Мария",
    "Иван",
    "Анна",
    "Дмитрий",
    "Елена",
    "Михаил",
    "Ольга",
    "Сергей",
    "Наталья",
    "Артём",
    "Виктория",
    "Максим",
    "Дарья",
    "Андрей",
    "София",
    "Nikolai",
    "Elena",
)
LAST_NAMES = (
    "Иванов",
    "Петрова",
    "Смирнов",
    "Кузнецова",
    "Попов",
    "Соколова",
    "Лебедев",
    "Козлова",
    "Новиков",
    "Морозова",
    "Волков",
    "Фёдорова",
    "Орлов",
    "Беляева",
    "Kuznetsov",
    "Sidorova",
)

DEMO_AIRPORTS = (
    ("SVO", "Шереметьево", "Москва", "Europe/Moscow"),
    ("LED", "Пулково", "Санкт-Петербург", "Europe/Moscow"),
    ("KZN", "Казань", "Казань", "Europe/Moscow"),
    ("AER", "Сочи", "Сочи", "Europe/Moscow"),
    ("HEL", "Helsinki-Vantaa", "Хельсинки", "Europe/Helsinki"),
    ("IST", "Istanbul Airport", "Стамбул", "Europe/Istanbul"),
)
PERF_AIRPORTS = (
    ("JFK", "John F. Kennedy International", "New York", "America/New_York"),
    ("LHR", "Heathrow Airport", "London", "Europe/London"),
)


def seat_number(index: int) -> str:
    row = (index - 1) // 4 + 1
    column = SEAT_COLUMNS[(index - 1) % 4]
    return f"{row}{column}"


def seat_class(index: int) -> str:
    if index <= 2:
        return "FIRST"
    if index <= 8:
        return "BUSINESS"
    return "ECONOMY"


def copy_rows(
    conn: "psycopg.Connection", copy_sql: str, rows: Iterable[Sequence[object]]
) -> int:
    """Stream a batch into PostgreSQL COPY; triggers and constraints still run."""
    count = 0
    with conn.cursor() as cur:
        with cur.copy(copy_sql) as copy:
            for row in rows:
                copy.write_row(row)
                count += 1
    return count


def ensure_airport(conn: "psycopg.Connection", spec: tuple[str, str, str, str]) -> int:
    code, name, city, timezone_name = spec
    row = conn.execute(
        """
        INSERT INTO public.airports (iata_code, name, city, timezone_name)
        VALUES (%s, %s, %s, %s)
        ON CONFLICT (iata_code) DO UPDATE
           SET name = EXCLUDED.name,
               city = EXCLUDED.city,
               timezone_name = EXCLUDED.timezone_name
        RETURNING airport_id
        """,
        (code, name, city, timezone_name),
    ).fetchone()
    return int(row[0])


def ensure_gate(conn: "psycopg.Connection", airport_id: int, gate_number: str) -> int:
    conn.execute(
        """
        INSERT INTO public.gates (airport_id, gate_number)
        VALUES (%s, %s)
        ON CONFLICT (airport_id, gate_number) DO NOTHING
        """,
        (airport_id, gate_number),
    )
    row = conn.execute(
        "SELECT gate_id FROM public.gates WHERE airport_id = %s AND gate_number = %s",
        (airport_id, gate_number),
    ).fetchone()
    if row is None:
        raise RuntimeError(
            f"Could not resolve gate {gate_number} for airport_id={airport_id}"
        )
    return int(row[0])


def dataset_config(mode: str) -> dict[str, object]:
    if mode == "demo":
        return {
            "prefix": "SD",
            "passport_prefix": "SDP",
            "model_prefix": "SkyRoute Demo Aircraft ",
            "airports": DEMO_AIRPORTS,
            "aircraft_count": 4,
            "tickets_per_flight": 10,
            "ticket_count": 1200,
        }
    return {
        "prefix": "PF",
        "passport_prefix": "PFP",
        "model_prefix": "SkyRoute Performance Aircraft ",
        "airports": PERF_AIRPORTS,
        "aircraft_count": 10,
        "tickets_per_flight": SEAT_COUNT // 2,
        "ticket_count": 40000,
    }


def reset_dataset(conn: "psycopg.Connection", cfg: dict[str, object]) -> None:
    prefix = str(cfg["prefix"])
    passport_prefix = str(cfg["passport_prefix"])
    model_pattern = str(cfg["model_prefix"]) + "%"
    booking_pattern = f"{prefix}-B-%"
    ticket_pattern = f"{prefix}-T-%"
    flight_pattern = f"{prefix}%"

    conn.execute(
        """
        DELETE FROM public.tickets
         WHERE ticket_number LIKE %s
            OR booking_id IN (
                SELECT booking_id FROM public.bookings WHERE booking_code LIKE %s
            )
        """,
        (ticket_pattern, booking_pattern),
    )
    conn.execute(
        "DELETE FROM public.bookings WHERE booking_code LIKE %s", (booking_pattern,)
    )
    conn.execute(
        "DELETE FROM public.passengers WHERE passport_number LIKE %s",
        (f"{passport_prefix}%",),
    )
    conn.execute(
        "DELETE FROM public.flights WHERE flight_number LIKE %s", (flight_pattern,)
    )
    conn.execute(
        """
        DELETE FROM public.aircraft_seats
         WHERE aircraft_id IN (
             SELECT aircraft_id FROM public.aircrafts WHERE model LIKE %s
         )
        """,
        (model_pattern,),
    )
    conn.execute("DELETE FROM public.aircrafts WHERE model LIKE %s", (model_pattern,))


def namespace_has_data(conn: "psycopg.Connection", cfg: dict[str, object]) -> bool:
    prefix = str(cfg["prefix"])
    passport_prefix = str(cfg["passport_prefix"])
    model_pattern = str(cfg["model_prefix"]) + "%"
    checks = (
        (
            "SELECT EXISTS (SELECT 1 FROM public.flights WHERE flight_number LIKE %s)",
            (f"{prefix}%",),
        ),
        (
            "SELECT EXISTS (SELECT 1 FROM public.passengers WHERE passport_number LIKE %s)",
            (f"{passport_prefix}%",),
        ),
        (
            "SELECT EXISTS (SELECT 1 FROM public.aircrafts WHERE model LIKE %s)",
            (model_pattern,),
        ),
    )
    return any(
        bool(conn.execute(query, params).fetchone()[0]) for query, params in checks
    )


def validate_plan(
    mode: str,
    prefix: str,
    ticket_count: int,
    flight_count: int,
    airports: tuple[tuple[str, str, str, str], ...],
    reject_file: Path,
) -> None:
    errors: list[dict[str, str]] = []
    seen_codes: set[str] = set()
    for code, name, city, timezone_name in airports:
        if not re.fullmatch(r"[A-Z]{3}", code):
            errors.append(
                {
                    "entity": "airport",
                    "key": code,
                    "reason": "IATA must be 3 uppercase letters",
                }
            )
        if code in seen_codes:
            errors.append(
                {"entity": "airport", "key": code, "reason": "duplicate IATA code"}
            )
        seen_codes.add(code)
        try:
            ZoneInfo(timezone_name)
        except Exception:
            errors.append(
                {
                    "entity": "airport",
                    "key": code,
                    "reason": f"unknown IANA timezone: {timezone_name}",
                }
            )
        if not name.strip() or not city.strip():
            errors.append(
                {
                    "entity": "airport",
                    "key": code,
                    "reason": "name/city must not be blank",
                }
            )

    if ticket_count <= 0:
        errors.append(
            {
                "entity": "dataset",
                "key": mode,
                "reason": "ticket_count must be positive",
            }
        )
    if flight_count > 99999:
        errors.append(
            {
                "entity": "dataset",
                "key": mode,
                "reason": "flight number sequence exceeds 5 digits",
            }
        )
    if len(f"{prefix}{flight_count:05d}") > 10:
        errors.append(
            {
                "entity": "dataset",
                "key": mode,
                "reason": "flight_number exceeds VARCHAR(10)",
            }
        )
    if len(f"{prefix}-B-{ticket_count:010d}") > 16:
        errors.append(
            {
                "entity": "dataset",
                "key": mode,
                "reason": "booking_code exceeds VARCHAR(16)",
            }
        )
    if len(f"{prefix}-T-{ticket_count:012d}") > 20:
        errors.append(
            {
                "entity": "dataset",
                "key": mode,
                "reason": "ticket_number exceeds VARCHAR(20)",
            }
        )

    if errors:
        reject_file.parent.mkdir(parents=True, exist_ok=True)
        with reject_file.open("w", newline="", encoding="utf-8") as file:
            writer = csv.DictWriter(file, fieldnames=("entity", "key", "reason"))
            writer.writeheader()
            writer.writerows(errors)
        raise ValueError(
            f"Generated data validation failed: {len(errors)} rejected item(s). "
            f"See {reject_file}"
        )
    if reject_file.exists():
        reject_file.unlink()


def build_flight_rows(
    mode: str,
    prefix: str,
    flight_count: int,
    airport_ids: list[int],
    airport_specs: tuple[tuple[str, str, str, str], ...],
    aircraft_ids: list[int],
) -> list[tuple[object, ...]]:
    now_moscow = datetime.now(MOSCOW)
    start_date = now_moscow.date() + timedelta(days=2)
    rows: list[tuple[object, ...]] = []

    for sequence in range(1, flight_count + 1):
        if mode == "demo":
            day_offset = (sequence - 1) // 2
            slot = (sequence - 1) % 2
            hour = 8 if slot == 0 else 16
            departure_index = (sequence - 1) % len(airport_ids)
            arrival_offset = 1 + ((sequence - 1) % (len(airport_ids) - 1))
            arrival_index = (departure_index + arrival_offset) % len(airport_ids)
        else:
            day_offset = (sequence - 1) // 6
            slot = (sequence - 1) % 6
            hour = 6 + slot * 3
            departure_index, arrival_index = 0, 1

        dep_code, _, _, dep_timezone = airport_specs[departure_index]
        _arr_code, _, _, _arr_timezone = airport_specs[arrival_index]
        dep_local = datetime.combine(
            start_date + timedelta(days=day_offset),
            time(hour=hour, minute=0),
            tzinfo=ZoneInfo(dep_timezone),
        )
        arr_time = dep_local + timedelta(hours=2, minutes=30)
        aircraft_id = aircraft_ids[(sequence - 1) % len(aircraft_ids)]
        flight_number = f"{prefix}{sequence:05d}"
        rows.append(
            (
                flight_number,
                aircraft_id,
                airport_ids[departure_index],
                airport_ids[arrival_index],
                dep_local,
                arr_time,
            )
        )
    return rows


def load_dataset(
    conn: "psycopg.Connection",
    mode: str,
    ticket_count: int,
    seed: int,
    reset: bool,
    reject_file: Path,
) -> None:
    cfg = dataset_config(mode)
    prefix = str(cfg["prefix"])
    passport_prefix = str(cfg["passport_prefix"])
    model_prefix = str(cfg["model_prefix"])
    airport_specs = cfg["airports"]
    aircraft_count = int(cfg["aircraft_count"])
    tickets_per_flight = int(cfg["tickets_per_flight"])
    flight_count = math.ceil(ticket_count / tickets_per_flight)
    rng = random.Random(seed)

    validate_plan(mode, prefix, ticket_count, flight_count, airport_specs, reject_file)

    required = conn.execute("""
        SELECT
            to_regclass('public.airports') IS NOT NULL
            AND to_regclass('public.gates') IS NOT NULL
            AND to_regclass('public.aircrafts') IS NOT NULL
            AND to_regclass('public.aircraft_seats') IS NOT NULL
            AND to_regclass('public.flights') IS NOT NULL
            AND to_regclass('public.flight_gates') IS NOT NULL
            AND to_regclass('public.flight_prices') IS NOT NULL
            AND to_regclass('public.passengers') IS NOT NULL
            AND to_regclass('public.bookings') IS NOT NULL
            AND to_regclass('public.tickets') IS NOT NULL
            AND to_regprocedure('public.skyroute_validate_ticket_integrity()') IS NOT NULL
        """).fetchone()[0]
    if not required:
        raise RuntimeError(
            "SkyRoute schema/routines are incomplete. Install 001_schema.sql "
            "(or migrations 002-004) before loading seed data."
        )

    if reset:
        print(f"[reset] Removing only rows owned by dataset prefix {prefix!r} ...")
        reset_dataset(conn, cfg)
    elif namespace_has_data(conn, cfg):
        raise RuntimeError(
            f"Dataset {mode!r} already exists. Re-run with --reset to replace "
            "only this generator's rows. Other datasets are not touched."
        )

    airport_ids = [ensure_airport(conn, spec) for spec in airport_specs]
    gate_ids: dict[tuple[int, str], int] = {}
    for airport_id in airport_ids:
        gate_ids[(airport_id, "G01")] = ensure_gate(conn, airport_id, "G01")
        gate_ids[(airport_id, "G02")] = ensure_gate(conn, airport_id, "G02")

    aircraft_models = [f"{model_prefix}{i:02d}" for i in range(1, aircraft_count + 1)]
    copy_rows(
        conn,
        "COPY public.aircrafts (model, total_seats) FROM STDIN",
        ((model, SEAT_COUNT) for model in aircraft_models),
    )
    aircraft_id_rows = conn.execute(
        "SELECT aircraft_id, model FROM public.aircrafts WHERE model = ANY(%s) ORDER BY model",
        (aircraft_models,),
    ).fetchall()
    aircraft_ids = [int(row[0]) for row in aircraft_id_rows]
    if len(aircraft_ids) != aircraft_count:
        raise RuntimeError("Aircraft reference rows could not be resolved after COPY")

    copy_rows(
        conn,
        "COPY public.aircraft_seats (aircraft_id, seat_number, seat_class) FROM STDIN",
        (
            (aircraft_id, seat_number(index), seat_class(index))
            for aircraft_id in aircraft_ids
            for index in range(1, SEAT_COUNT + 1)
        ),
    )
    seat_rows = conn.execute(
        """
        SELECT seat_id, aircraft_id, seat_number, seat_class
          FROM public.aircraft_seats
         WHERE aircraft_id = ANY(%s)
        """,
        (aircraft_ids,),
    ).fetchall()
    seat_map = {
        (int(aircraft_id), str(number)): (int(seat_id), str(class_name))
        for seat_id, aircraft_id, number, class_name in seat_rows
    }
    if len(seat_map) != aircraft_count * SEAT_COUNT:
        raise RuntimeError("Aircraft seat layout is incomplete")

    flight_rows = build_flight_rows(
        mode, prefix, flight_count, airport_ids, airport_specs, aircraft_ids
    )
    for row in flight_rows:
        if row[2] == row[3] or row[5] <= row[4]:
            raise ValueError(f"Invalid generated flight row: {row!r}")

    copy_rows(
        conn,
        """COPY public.flights
           (flight_number, aircraft_id, departure_airport_id, arrival_airport_id,
            departure_time, arrival_time) FROM STDIN""",
        flight_rows,
    )
    flight_rows_from_db = conn.execute(
        """
        SELECT flight_id, flight_number, aircraft_id, departure_airport_id, arrival_airport_id
          FROM public.flights
         WHERE flight_number LIKE %s
         ORDER BY flight_number
        """,
        (f"{prefix}%",),
    ).fetchall()
    flights_by_sequence: dict[int, tuple[int, int, int, int]] = {}
    for (
        flight_id,
        number,
        aircraft_id,
        dep_airport_id,
        arr_airport_id,
    ) in flight_rows_from_db:
        sequence = int(str(number)[len(prefix) :])
        flights_by_sequence[sequence] = (
            int(flight_id),
            int(aircraft_id),
            int(dep_airport_id),
            int(arr_airport_id),
        )
    if len(flights_by_sequence) != flight_count:
        raise RuntimeError("Not all generated flights could be resolved")

    def gate_rows_generator() -> Iterable[tuple[int, int, str]]:
        for (
            flight_id,
            _aircraft_id,
            dep_airport_id,
            arr_airport_id,
        ) in flights_by_sequence.values():
            yield (flight_id, gate_ids[(dep_airport_id, "G01")], "DEPARTURE")
            yield (flight_id, gate_ids[(arr_airport_id, "G02")], "ARRIVAL")

    copy_rows(
        conn,
        "COPY public.flight_gates (flight_id, gate_id, gate_type) FROM STDIN",
        gate_rows_generator(),
    )

    sale_today = datetime.now(MOSCOW).date()
    sale_history_days = 365 if mode == "performance" else 30
    valid_from = sale_today - timedelta(days=sale_history_days)
    valid_to = sale_today + timedelta(days=365)
    base_prices = {"ECONOMY": 12500, "BUSINESS": 36500, "FIRST": 82000}
    flight_ids = [values[0] for values in flights_by_sequence.values()]

    def price_rows_generator() -> Iterable[tuple[object, ...]]:
        for flight_id in flight_ids:
            for class_name in SEAT_CLASSES:
                base = base_prices[class_name]
                price = Decimal(
                    base + rng.randrange(-base // 10, base // 10 + 1)
                ).quantize(Decimal("0.01"))
                yield (flight_id, class_name, price, valid_from, valid_to)

    copy_rows(
        conn,
        "COPY public.flight_prices (flight_id, seat_class, price, valid_from, valid_to) FROM STDIN",
        price_rows_generator(),
    )
    price_rows = conn.execute(
        """
        SELECT flight_id, seat_class, price_id
          FROM public.flight_prices
         WHERE flight_id = ANY(%s)
        """,
        (flight_ids,),
    ).fetchall()
    price_map = {
        (int(flight_id), str(class_name)): int(price_id)
        for flight_id, class_name, price_id in price_rows
    }

    now = datetime.now(MOSCOW)
    names = []
    for _ in range(ticket_count):
        names.append((rng.choice(FIRST_NAMES), rng.choice(LAST_NAMES)))

    def passenger_rows_generator() -> Iterable[tuple[str, str, str]]:
        for sequence, (first, last) in enumerate(names, start=1):
            yield (first, last, f"{passport_prefix}{sequence:012d}")

    copy_rows(
        conn,
        "COPY public.passengers (first_name, last_name, passport_number) FROM STDIN",
        passenger_rows_generator(),
    )
    passport_numbers = [
        f"{passport_prefix}{i:012d}" for i in range(1, ticket_count + 1)
    ]
    passenger_rows = conn.execute(
        "SELECT passenger_id, passport_number FROM public.passengers WHERE passport_number = ANY(%s)",
        (passport_numbers,),
    ).fetchall()
    passenger_map = {
        str(passport): int(passenger_id) for passenger_id, passport in passenger_rows
    }
    if len(passenger_map) != ticket_count:
        raise RuntimeError("Not all generated passengers could be resolved")

    def booking_rows_generator() -> Iterable[tuple[int, str, datetime, str]]:
        for sequence in range(1, ticket_count + 1):
            history_days = sale_history_days - 1
            booking_date = now - timedelta(
                days=rng.randrange(0, history_days),
                minutes=rng.randrange(0, 24 * 60),
            )
            yield (
                passenger_map[f"{passport_prefix}{sequence:012d}"],
                f"{prefix}-B-{sequence:010d}",
                booking_date,
                "CONFIRMED",
            )

    copy_rows(
        conn,
        "COPY public.bookings (passenger_id, booking_code, booking_date, status) FROM STDIN",
        booking_rows_generator(),
    )
    booking_codes = [f"{prefix}-B-{i:010d}" for i in range(1, ticket_count + 1)]
    booking_rows = conn.execute(
        "SELECT booking_id, booking_code, booking_date FROM public.bookings WHERE booking_code = ANY(%s)",
        (booking_codes,),
    ).fetchall()
    booking_map = {
        str(code): int(booking_id) for booking_id, code, _booking_date in booking_rows
    }
    booking_date_map = {
        str(code): booking_date for _booking_id, code, booking_date in booking_rows
    }
    if len(booking_map) != ticket_count:
        raise RuntimeError("Not all generated bookings could be resolved")

    def ticket_rows_generator() -> Iterable[tuple[object, ...]]:
        for sequence in range(1, ticket_count + 1):
            flight_sequence = (sequence - 1) // tickets_per_flight + 1
            local_ticket_index = (sequence - 1) % tickets_per_flight + 1
            if mode == "performance":
                seat_index = (
                    (local_ticket_index - 1) * 3 + (flight_sequence - 1) * 7
                ) % SEAT_COUNT + 1
            else:
                seat_index = local_ticket_index
            flight_id, aircraft_id, _dep_id, _arr_id = flights_by_sequence[
                flight_sequence
            ]
            number = seat_number(seat_index)
            resolved_seat = seat_map.get((aircraft_id, number))
            if resolved_seat is None:
                raise ValueError(
                    f"Missing seat {number} for aircraft_id={aircraft_id}, ticket sequence={sequence}"
                )
            seat_id, class_name = resolved_seat
            price_id = price_map.get((flight_id, class_name))
            if price_id is None:
                raise ValueError(
                    f"Missing {class_name} tariff for flight_id={flight_id}, ticket sequence={sequence}"
                )
            yield (
                booking_map[f"{prefix}-B-{sequence:010d}"],
                flight_id,
                price_id,
                seat_id,
                f"{prefix}-T-{sequence:012d}",
                booking_date_map[f"{prefix}-B-{sequence:010d}"],
                "ISSUED",
            )

    inserted_tickets = copy_rows(
        conn,
        """COPY public.tickets
           (booking_id, flight_id, price_id, seat_id, ticket_number, issued_at, status)
           FROM STDIN""",
        ticket_rows_generator(),
    )
    if inserted_tickets != ticket_count:
        raise RuntimeError(
            f"Expected {ticket_count} tickets, loaded {inserted_tickets}"
        )

    counts = conn.execute(
        """
        SELECT
            (SELECT COUNT(*) FROM public.flights WHERE flight_number LIKE %s),
            (SELECT COUNT(*) FROM public.passengers WHERE passport_number LIKE %s),
            (SELECT COUNT(*) FROM public.bookings WHERE booking_code LIKE %s),
            (SELECT COUNT(*) FROM public.tickets WHERE ticket_number LIKE %s),
            (SELECT COUNT(*) FROM public.audit_log
              WHERE (entity_table = 'bookings' AND entity_id IN
                     (SELECT booking_id FROM public.bookings WHERE booking_code LIKE %s))
                 OR (entity_table = 'tickets' AND entity_id IN
                     (SELECT ticket_id FROM public.tickets WHERE ticket_number LIKE %s)))
        """,
        (
            f"{prefix}%",
            f"{passport_prefix}%",
            f"{prefix}-B-%",
            f"{prefix}-T-%",
            f"{prefix}-B-%",
            f"{prefix}-T-%",
        ),
    ).fetchone()
    flights_loaded, passengers_loaded, bookings_loaded, tickets_loaded, audit_rows = (
        map(int, counts)
    )
    core_total = flights_loaded + passengers_loaded + bookings_loaded + tickets_loaded

    print("\nSeed load completed inside one PostgreSQL transaction.")
    print(f"Dataset:                 {mode}")
    print(f"Flights:                 {flights_loaded:,}")
    print(f"Passengers:              {passengers_loaded:,}")
    print(f"Bookings:                {bookings_loaded:,}")
    print(f"Tickets:                 {tickets_loaded:,}")
    print(f"Audit rows generated:    {audit_rows:,}")
    print(f"Core operational rows:  {core_total:,}")
    if mode == "performance" and core_total < 100_000:
        raise RuntimeError(
            f"Performance dataset contains {core_total:,} core rows; at least 100,000 required."
        )
    if mode == "performance":
        print("PASS: performance dataset is at least 100,000 operational rows.")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate reproducible SkyRoute PostgreSQL test data"
    )
    parser.add_argument("--mode", choices=("demo", "performance"), default="demo")
    parser.add_argument(
        "--ticket-count",
        type=int,
        default=None,
        help="Ticket count for performance mode (default: 40000); demo mode always uses 1200.",
    )
    parser.add_argument(
        "--seed", type=int, default=20261217, help="Deterministic random seed"
    )
    parser.add_argument(
        "--reset",
        action="store_true",
        help="Delete and recreate only this generator's dataset",
    )
    parser.add_argument(
        "--reject-file",
        type=Path,
        default=Path("database/seeds/rejected_rows.csv"),
        help="CSV path for generated-data validation errors",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    cfg = dataset_config(args.mode)
    ticket_count = (
        int(cfg["ticket_count"])
        if args.mode == "demo"
        else (
            args.ticket_count
            if args.ticket_count is not None
            else int(cfg["ticket_count"])
        )
    )
    if args.mode == "demo" and args.ticket_count is not None:
        print(
            "NOTE: --ticket-count is ignored in demo mode; demo mode uses 1,200 tickets."
        )

    host = os.getenv("POSTGRES_HOST", "localhost")
    port = int(os.getenv("POSTGRES_PORT", "5433"))
    dbname = os.getenv("POSTGRES_DB", "skyroute")
    user = os.getenv("POSTGRES_APP_USER") or os.getenv("POSTGRES_USER", "skyroute_app")
    password = os.getenv("POSTGRES_APP_PASSWORD") or os.getenv("POSTGRES_PASSWORD", "")

    print(f"Connecting to PostgreSQL {host}:{port}/{dbname} as {user} ...")
    try:
        with psycopg.connect(
            host=host,
            port=port,
            dbname=dbname,
            user=user,
            password=password,
            connect_timeout=10,
            application_name=f"skyroute_seed_{args.mode}",
        ) as conn:
            conn.execute("SET TIME ZONE 'Europe/Moscow'")
            with conn.transaction():
                load_dataset(
                    conn=conn,
                    mode=args.mode,
                    ticket_count=ticket_count,
                    seed=args.seed,
                    reset=args.reset,
                    reject_file=args.reject_file,
                )
        print("COMMIT: all seed batches were committed successfully.")
        return 0
    except psycopg.Error as exc:
        sqlstate = getattr(exc, "sqlstate", None) or "unknown"
        constraint = getattr(getattr(exc, "diag", None), "constraint_name", None)
        print(
            f"ERROR: PostgreSQL rejected the seed transaction (SQLSTATE {sqlstate}).",
            file=sys.stderr,
        )
        if constraint:
            print(f"Constraint: {constraint}", file=sys.stderr)
        print(str(exc), file=sys.stderr)
        print("ROLLBACK: no partial dataset was committed.", file=sys.stderr)
        return 1
    except (ValueError, RuntimeError, OSError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        print("ROLLBACK: no partial dataset was committed.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
