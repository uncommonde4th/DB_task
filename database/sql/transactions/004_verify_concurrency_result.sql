\set ON_ERROR_STOP on

SELECT
    f.flight_number,
    s.seat_number,
    COUNT(*) FILTER (WHERE t.status = 'ISSUED') AS issued_ticket_count,
    COUNT(*) FILTER (WHERE t.status = 'CANCELLED') AS cancelled_ticket_count
FROM public.flights AS f
JOIN public.aircraft_seats AS s ON s.aircraft_id = f.aircraft_id
LEFT JOIN public.tickets AS t
       ON t.flight_id = f.flight_id
      AND t.seat_id = s.seat_id
WHERE f.flight_number = 'CC901'
  AND f.departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03'
  AND s.seat_number = '99A'
GROUP BY f.flight_number, s.seat_number;

SELECT booking_code, status
FROM public.bookings
WHERE booking_code IN ('CC-BOOK-A', 'CC-BOOK-B')
ORDER BY booking_code;

DO $$
DECLARE
    v_flight_id BIGINT;
    v_seat_id BIGINT;
    v_issued_count INTEGER;
    v_booking_a_exists BOOLEAN;
    v_booking_b_exists BOOLEAN;
BEGIN
    SELECT f.flight_id, s.seat_id
      INTO v_flight_id, v_seat_id
      FROM public.flights AS f
      JOIN public.aircraft_seats AS s ON s.aircraft_id = f.aircraft_id
     WHERE f.flight_number = 'CC901'
       AND f.departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03'
       AND s.seat_number = '99A';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Concurrency demo fixture flight/seat was not found';
    END IF;

    SELECT COUNT(*)
      INTO v_issued_count
      FROM public.tickets AS t
     WHERE t.flight_id = v_flight_id
       AND t.seat_id = v_seat_id
       AND t.status = 'ISSUED';

    SELECT EXISTS (SELECT 1 FROM public.bookings WHERE booking_code = 'CC-BOOK-A')
      INTO v_booking_a_exists;
    SELECT EXISTS (SELECT 1 FROM public.bookings WHERE booking_code = 'CC-BOOK-B')
      INTO v_booking_b_exists;

    IF v_issued_count <> 1 OR NOT v_booking_a_exists OR v_booking_b_exists THEN
        RAISE EXCEPTION
            'Concurrency check failed: issued_count=%, booking_A_exists=%, booking_B_exists=%',
            v_issued_count, v_booking_a_exists, v_booking_b_exists;
    END IF;

    RAISE NOTICE 'PASS: exactly one concurrent booking succeeded; duplicate seat sale was prevented';
END;
$$;
