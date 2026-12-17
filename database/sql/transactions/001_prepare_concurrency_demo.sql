\set ON_ERROR_STOP on
BEGIN;

DELETE FROM public.tickets
WHERE booking_id IN (
    SELECT booking_id
    FROM public.bookings
    WHERE booking_code IN ('CC-BOOK-A', 'CC-BOOK-B')
);
DELETE FROM public.bookings
WHERE booking_code IN ('CC-BOOK-A', 'CC-BOOK-B');

DO $$
DECLARE
    v_airport_a BIGINT;
    v_airport_b BIGINT;
    v_aircraft_id BIGINT;
    v_flight_id BIGINT;
    v_seat_id BIGINT;
    v_price_id BIGINT;
    v_passenger_id BIGINT;
    v_sale_date DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE;
BEGIN
    INSERT INTO public.airports (iata_code, name, city, timezone_name)
    VALUES ('CQA', 'Concurrency Demo Airport A', 'Concurrency City A', 'Europe/Moscow')
    ON CONFLICT (iata_code) DO UPDATE
       SET name = EXCLUDED.name,
           city = EXCLUDED.city,
           timezone_name = EXCLUDED.timezone_name
    RETURNING airport_id INTO v_airport_a;

    INSERT INTO public.airports (iata_code, name, city, timezone_name)
    VALUES ('CQB', 'Concurrency Demo Airport B', 'Concurrency City B', 'Europe/Moscow')
    ON CONFLICT (iata_code) DO UPDATE
       SET name = EXCLUDED.name,
           city = EXCLUDED.city,
           timezone_name = EXCLUDED.timezone_name
    RETURNING airport_id INTO v_airport_b;

    SELECT f.flight_id, f.aircraft_id
      INTO v_flight_id, v_aircraft_id
      FROM public.flights AS f
     WHERE f.flight_number = 'CC901'
       AND f.departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03';

    IF NOT FOUND THEN
        SELECT a.aircraft_id
          INTO v_aircraft_id
          FROM public.aircrafts AS a
         WHERE a.model = 'SkyRoute Concurrency Demo Aircraft'
         ORDER BY a.aircraft_id
         LIMIT 1;

        IF NOT FOUND THEN
            INSERT INTO public.aircrafts (model, total_seats)
            VALUES ('SkyRoute Concurrency Demo Aircraft', 1)
            RETURNING aircraft_id INTO v_aircraft_id;
        END IF;

        INSERT INTO public.flights (
            flight_number,
            aircraft_id,
            departure_airport_id,
            arrival_airport_id,
            departure_time,
            arrival_time
        )
        VALUES (
            'CC901',
            v_aircraft_id,
            v_airport_a,
            v_airport_b,
            TIMESTAMPTZ '2099-01-01 10:00:00+03',
            TIMESTAMPTZ '2099-01-01 13:00:00+03'
        )
        RETURNING flight_id INTO v_flight_id;
    END IF;

    INSERT INTO public.aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft_id, '99A', 'ECONOMY')
    ON CONFLICT (aircraft_id, seat_number) DO NOTHING;

    SELECT s.seat_id
      INTO v_seat_id
      FROM public.aircraft_seats AS s
     WHERE s.aircraft_id = v_aircraft_id
       AND s.seat_number = '99A';

    SELECT fp.price_id
      INTO v_price_id
      FROM public.flight_prices AS fp
     WHERE fp.flight_id = v_flight_id
       AND fp.seat_class = 'ECONOMY'
       AND v_sale_date BETWEEN fp.valid_from AND fp.valid_to
     ORDER BY fp.valid_from DESC
     LIMIT 1;

    IF NOT FOUND THEN
        INSERT INTO public.flight_prices (
            flight_id, seat_class, price, valid_from, valid_to
        )
        VALUES (
            v_flight_id,
            'ECONOMY',
            14500.00,
            v_sale_date - 1,
            v_sale_date + 30
        )
        RETURNING price_id INTO v_price_id;
    END IF;

    INSERT INTO public.passengers (first_name, last_name, passport_number)
    VALUES ('Concurrency', 'Tester', 'CC-TEST-PASSPORT')
    ON CONFLICT (passport_number) DO UPDATE
       SET first_name = EXCLUDED.first_name,
           last_name = EXCLUDED.last_name
    RETURNING passenger_id INTO v_passenger_id;

    RAISE NOTICE 'Concurrency fixture ready: flight_id=%, seat_id=%, price_id=%, passenger_id=%',
        v_flight_id, v_seat_id, v_price_id, v_passenger_id;
    RAISE NOTICE 'Use flight_number=CC901, departure_time=2099-01-01 10:00:00+03, seat_number=99A.';
END;
$$;

COMMIT;
