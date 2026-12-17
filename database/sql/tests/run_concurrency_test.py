import json
import os
import threading
import uuid
from datetime import timedelta
from concurrent.futures import ThreadPoolExecutor

import psycopg


def connect():
    return psycopg.connect(
        host=os.getenv("POSTGRES_HOST", "localhost"),
        port=int(os.getenv("POSTGRES_PORT", "5432")),
        dbname=os.getenv("POSTGRES_DB", "skyroute"),
        user=os.getenv("POSTGRES_ADMIN_USER") or os.getenv("POSTGRES_USER", "skyroute_app"),
        password=os.getenv("POSTGRES_ADMIN_PASSWORD") or os.getenv("POSTGRES_PASSWORD", ""),
        application_name="skyroute_concurrency_test",
    )


def main():
    suffix = uuid.uuid4().hex[:8].upper()
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    airport_a_code = f"C{letters[int(suffix[:2], 16) % 26]}{letters[int(suffix[2:4], 16) % 26]}"
    airport_b_code = f"D{letters[int(suffix[:2], 16) % 26]}{letters[int(suffix[2:4], 16) % 26]}"
    booking_codes = (f"CA{suffix}", f"CB{suffix}")
    ticket_numbers = (f"CTA{suffix}", f"CTB{suffix}")
    barrier = threading.Barrier(2)

    with connect() as conn:
        airport_a = conn.execute(
            "INSERT INTO public.airports (iata_code, name, city) VALUES (%s, %s, %s) RETURNING airport_id",
            (airport_a_code, "Concurrency test A", "Concurrency test A"),
        ).fetchone()[0]
        airport_b = conn.execute(
            "INSERT INTO public.airports (iata_code, name, city) VALUES (%s, %s, %s) RETURNING airport_id",
            (airport_b_code, "Concurrency test B", "Concurrency test B"),
        ).fetchone()[0]
        aircraft_id = conn.execute(
            "INSERT INTO public.aircrafts (model, total_seats) VALUES (%s, 1) RETURNING aircraft_id",
            (f"Concurrency test {suffix}",),
        ).fetchone()[0]
        seat_id = conn.execute(
            "INSERT INTO public.aircraft_seats (aircraft_id, seat_number, seat_class) VALUES (%s, '1A', 'ECONOMY') RETURNING seat_id",
            (aircraft_id,),
        ).fetchone()[0]
        flight_id = conn.execute(
            """INSERT INTO public.flights
               (flight_number, aircraft_id, departure_airport_id, arrival_airport_id, departure_time, arrival_time)
               VALUES (%s, %s, %s, %s, CURRENT_TIMESTAMP + INTERVAL '10 days', CURRENT_TIMESTAMP + INTERVAL '10 days 2 hours')
               RETURNING flight_id""",
            (f"C{suffix}", aircraft_id, airport_a, airport_b),
        ).fetchone()[0]
        sale_date = conn.execute("SELECT (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::date").fetchone()[0]
        price_id = conn.execute(
            """INSERT INTO public.flight_prices (flight_id, seat_class, price, valid_from, valid_to)
               VALUES (%s, 'ECONOMY', 1200, %s, %s) RETURNING price_id""",
            (flight_id, sale_date, sale_date + timedelta(days=30)),
        ).fetchone()[0]
        passenger_ids = []
        for index in range(2):
            passenger_ids.append(conn.execute(
                "INSERT INTO public.passengers (first_name, last_name, passport_number) VALUES ('Concurrency', 'Tester', %s) RETURNING passenger_id",
                (f"CT{suffix}{index}",),
            ).fetchone()[0])

    def attempt(index):
        try:
            with connect() as conn:
                barrier.wait()
                conn.execute(
                    """SELECT * FROM public.skyroute_create_booking_with_tickets(
                       %s, %s, %s::jsonb)""",
                    (passenger_ids[index], booking_codes[index],
                     json.dumps([{
                         "flight_id": flight_id,
                         "price_id": price_id,
                         "seat_id": seat_id,
                         "ticket_number": ticket_numbers[index],
                     }])),
                )
            return "success"
        except psycopg.errors.UniqueViolation:
            return "conflict"

    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(attempt, (0, 1)))

    with connect() as conn:
        issued_count = conn.execute(
            "SELECT COUNT(*) FROM public.tickets WHERE flight_id = %s AND seat_id = %s AND status = 'ISSUED'",
            (flight_id, seat_id),
        ).fetchone()[0]
        created_count = conn.execute(
            "SELECT COUNT(*) FROM public.bookings WHERE booking_code = ANY(%s)",
            (list(booking_codes),),
        ).fetchone()[0]
        if sorted(results) != ["conflict", "success"] or issued_count != 1 or created_count != 1:
            raise RuntimeError(
                f"Concurrency test failed: results={results}, issued={issued_count}, bookings={created_count}"
            )
        conn.execute("DELETE FROM public.tickets WHERE flight_id = %s", (flight_id,))
        conn.execute("DELETE FROM public.bookings WHERE booking_code = ANY(%s)", (list(booking_codes),))
        conn.execute("DELETE FROM public.passengers WHERE passenger_id = ANY(%s)", (passenger_ids,))
        conn.execute("DELETE FROM public.flight_prices WHERE price_id = %s", (price_id,))
        conn.execute("DELETE FROM public.flights WHERE flight_id = %s", (flight_id,))
        conn.execute("DELETE FROM public.aircraft_seats WHERE seat_id = %s", (seat_id,))
        conn.execute("DELETE FROM public.aircrafts WHERE aircraft_id = %s", (aircraft_id,))
        conn.execute("DELETE FROM public.airports WHERE airport_id = ANY(%s)", ([airport_a, airport_b],))

    print("PASS: two independent transactions competed for one seat; exactly one booking succeeded.")


if __name__ == "__main__":
    main()
