\set ON_ERROR_STOP on
BEGIN;

DO $$
DECLARE
    v_airport_a BIGINT;
    v_airport_b BIGINT;
    v_aircraft BIGINT;
    v_seat_a BIGINT;
    v_seat_b BIGINT;
    v_flight BIGINT;
    v_price BIGINT;
    v_passenger BIGINT;
    v_booking_code VARCHAR(16) := 'AN-TEST-BOOK';
    v_month DATE := DATE_TRUNC('month', CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE;
    v_sale_date DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE;
    v_count BIGINT;
    v_revenue NUMERIC(14, 2);
    v_occupancy NUMERIC;
BEGIN
    INSERT INTO public.airports (iata_code, name, city, timezone_name)
    VALUES ('QAA', 'Analytics Test Airport A', 'Test City A', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_a;

    INSERT INTO public.airports (iata_code, name, city, timezone_name)
    VALUES ('QAB', 'Analytics Test Airport B', 'Test City B', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_b;

    INSERT INTO public.aircrafts (model, total_seats)
    VALUES ('Analytics Test Aircraft', 2)
    RETURNING aircraft_id INTO v_aircraft;

    INSERT INTO public.aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft, '1A', 'ECONOMY')
    RETURNING seat_id INTO v_seat_a;

    INSERT INTO public.aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft, '1B', 'ECONOMY')
    RETURNING seat_id INTO v_seat_b;

    INSERT INTO public.flights (
        flight_number, aircraft_id, departure_airport_id, arrival_airport_id,
        departure_time, arrival_time
    )
    VALUES (
        'AN9001', v_aircraft, v_airport_a, v_airport_b,
        CURRENT_TIMESTAMP + INTERVAL '10 days',
        CURRENT_TIMESTAMP + INTERVAL '10 days 12 hours'
    )
    RETURNING flight_id INTO v_flight;

    INSERT INTO public.flight_prices (flight_id, seat_class, price, valid_from, valid_to)
    VALUES (v_flight, 'ECONOMY', 1000.00, v_sale_date - 1, v_sale_date + 1)
    RETURNING price_id INTO v_price;

    INSERT INTO public.passengers (first_name, last_name, passport_number)
    VALUES ('Analytics', 'Tester', 'ANALYTICS-TEST-001')
    RETURNING passenger_id INTO v_passenger;

    PERFORM *
    FROM public.skyroute_create_booking_with_tickets(
        v_passenger,
        v_booking_code,
        jsonb_build_array(
            jsonb_build_object(
                'flight_id', v_flight,
                'price_id', v_price,
                'seat_id', v_seat_a,
                'ticket_number', 'AN-TEST-TICKET-1'
            ),
            jsonb_build_object(
                'flight_id', v_flight,
                'price_id', v_price,
                'seat_id', v_seat_b,
                'ticket_number', 'AN-TEST-TICKET-2'
            )
        )
    );

    SELECT issued_ticket_count, gross_revenue, occupancy_percent
      INTO v_count, v_revenue, v_occupancy
      FROM public.v_flight_sales_summary
     WHERE flight_id = v_flight;

    IF v_count IS DISTINCT FROM 2
       OR v_revenue IS DISTINCT FROM 2000.00::NUMERIC(14, 2)
       OR v_occupancy IS DISTINCT FROM 100.00::NUMERIC THEN
        RAISE EXCEPTION
            'Analytics test failed: flight summary expected tickets=2, revenue=2000, occupancy=100; got %, %, %',
            v_count, v_revenue, v_occupancy;
    END IF;
    RAISE NOTICE 'PASS: v_flight_sales_summary returns known ticket count, revenue and occupancy';

    SELECT COUNT(*) INTO v_count
      FROM public.v_confirmed_booking_details
     WHERE booking_code = v_booking_code;

    IF v_count IS DISTINCT FROM 2 THEN
        RAISE EXCEPTION 'Analytics test failed: booking details expected 2 rows, got %', v_count;
    END IF;
    RAISE NOTICE 'PASS: v_confirmed_booking_details returns exactly two issued ticket rows';

    SELECT COUNT(*), SUM(t.price)
      INTO v_count, v_revenue
      FROM public.tickets AS t
      JOIN public.flights AS f ON f.flight_id = t.flight_id
      JOIN public.aircraft_seats AS s ON s.seat_id = t.seat_id
      JOIN public.bookings AS b ON b.booking_id = t.booking_id
     WHERE f.flight_id = v_flight
       AND s.seat_class = 'ECONOMY'
       AND t.status = 'ISSUED'
       AND b.status = 'CONFIRMED';

    IF v_count IS DISTINCT FROM 2
       OR v_revenue IS DISTINCT FROM 2000.00::NUMERIC(14, 2) THEN
        RAISE EXCEPTION 'Analytics test failed: route/class aggregate expected 2 / 2000, got % / %',
            v_count, v_revenue;
    END IF;
    RAISE NOTICE 'PASS: route/class aggregate returns known ticket count and revenue';

    CALL public.skyroute_refresh_monthly_route_sales();

    SELECT ticket_count, gross_revenue
      INTO v_count, v_revenue
      FROM public.mv_monthly_route_sales
     WHERE sales_month = v_month
       AND departure_airport_id = v_airport_a
       AND arrival_airport_id = v_airport_b
       AND seat_class = 'ECONOMY';

    IF v_count IS DISTINCT FROM 2
       OR v_revenue IS DISTINCT FROM 2000.00::NUMERIC(14, 2) THEN
        RAISE EXCEPTION 'Analytics test failed: materialized view expected 2 / 2000, got % / %',
            v_count, v_revenue;
    END IF;
    RAISE NOTICE 'PASS: materialized view refresh returns known monthly route/class totals';
END;
$$;

ROLLBACK;
