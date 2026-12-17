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
    v_booking_id BIGINT;
    v_ticket_id BIGINT;
    v_booking_id_2 BIGINT;
    v_ticket_id_2 BIGINT;
    v_available_count INTEGER;
    v_audit_count INTEGER;
    v_date DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE;
BEGIN
    RAISE NOTICE 'TEST SETUP: creating isolated routine/audit fixtures';

    INSERT INTO public.airports (iata_code, name, city, timezone_name)
    VALUES ('RTA', 'Routine Test Airport A', 'Test City A', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_a;

    INSERT INTO public.airports (iata_code, name, city, timezone_name)
    VALUES ('RTB', 'Routine Test Airport B', 'Test City B', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_b;

    INSERT INTO public.aircrafts (model, total_seats)
    VALUES ('Routine Test Aircraft', 2)
    RETURNING aircraft_id INTO v_aircraft;

    INSERT INTO public.aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft, '1A', 'ECONOMY')
    RETURNING seat_id INTO v_seat_a;

    INSERT INTO public.aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft, '1B', 'ECONOMY')
    RETURNING seat_id INTO v_seat_b;

    INSERT INTO public.flights (
        flight_number, aircraft_id,
        departure_airport_id, arrival_airport_id,
        departure_time, arrival_time
    )
    VALUES (
        'RT100', v_aircraft, v_airport_a, v_airport_b,
        CURRENT_TIMESTAMP + INTERVAL '2 days',
        CURRENT_TIMESTAMP + INTERVAL '2 days 3 hours'
    )
    RETURNING flight_id INTO v_flight;

    INSERT INTO public.flight_prices (flight_id, seat_class, price, valid_from, valid_to)
    VALUES (v_flight, 'ECONOMY', 8500.00, v_date - 1, v_date + 30)
    RETURNING price_id INTO v_price;

    INSERT INTO public.passengers (first_name, last_name, passport_number)
    VALUES ('Routine', 'Tester', 'RT-PASSPORT-001')
    RETURNING passenger_id INTO v_passenger;

    SELECT COUNT(*)
      INTO v_available_count
      FROM public.skyroute_get_available_seats(v_flight, CURRENT_TIMESTAMP);

    IF v_available_count <> 2 THEN
        RAISE EXCEPTION 'Expected 2 available seats before booking, got %', v_available_count;
    END IF;
    RAISE NOTICE 'PASS: availability function returns saleable, unoccupied seats';

    SELECT r.created_booking_id, r.created_ticket_id
      INTO v_booking_id, v_ticket_id
      FROM public.skyroute_create_booking_with_tickets(
          v_passenger,
          'RT-BOOK-001',
          jsonb_build_array(
              jsonb_build_object(
                  'flight_id', v_flight,
                  'price_id', v_price,
                  'seat_id', v_seat_a,
                  'ticket_number', 'RT-TICKET-001'
              )
          )
      ) AS r;

    IF NOT EXISTS (
        SELECT 1 FROM public.tickets
        WHERE ticket_id = v_ticket_id AND price = 8500.00 AND status = 'ISSUED'
    ) THEN
        RAISE EXCEPTION 'Created ticket has an unexpected price or status';
    END IF;
    RAISE NOTICE 'PASS: booking function creates booking and ticket with tariff price snapshot';

    SELECT COUNT(*)
      INTO v_available_count
      FROM public.skyroute_get_available_seats(v_flight, CURRENT_TIMESTAMP);
    IF v_available_count <> 1 THEN
        RAISE EXCEPTION 'Expected 1 available seat after first sale, got %', v_available_count;
    END IF;
    RAISE NOTICE 'PASS: availability function excludes an issued seat';

    SELECT COUNT(*)
      INTO v_audit_count
      FROM public.audit_log
     WHERE (entity_table = 'bookings' AND entity_id = v_booking_id AND operation = 'INSERT')
        OR (entity_table = 'tickets' AND entity_id = v_ticket_id AND operation = 'INSERT');
    IF v_audit_count <> 2 THEN
        RAISE EXCEPTION 'Expected 2 audit rows after booking creation, got %', v_audit_count;
    END IF;
    RAISE NOTICE 'PASS: booking and ticket INSERT events are audited';

    BEGIN
        PERFORM 1
        FROM public.skyroute_create_booking_with_tickets(
            v_passenger,
            'RT-BOOK-DUP',
            jsonb_build_array(
                jsonb_build_object(
                    'flight_id', v_flight,
                    'price_id', v_price,
                    'seat_id', v_seat_a,
                    'ticket_number', 'RT-TICKET-DUP'
                )
            )
        );
        RAISE EXCEPTION 'Expected duplicate active seat sale to fail';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PASS: duplicate active seat sale is rejected';
    END;

    IF EXISTS (SELECT 1 FROM public.bookings WHERE booking_code = 'RT-BOOK-DUP') THEN
        RAISE EXCEPTION 'Failed booking was not rolled back';
    END IF;
    RAISE NOTICE 'PASS: failed booking creation leaves no partial booking';

    CALL public.skyroute_cancel_booking(v_booking_id);

    IF NOT EXISTS (SELECT 1 FROM public.bookings WHERE booking_id = v_booking_id AND status = 'CANCELLED')
       OR NOT EXISTS (SELECT 1 FROM public.tickets WHERE ticket_id = v_ticket_id AND status = 'CANCELLED') THEN
        RAISE EXCEPTION 'Cancellation did not update both booking and ticket';
    END IF;
    RAISE NOTICE 'PASS: cancellation updates booking and its issued tickets atomically';

    SELECT COUNT(*)
      INTO v_audit_count
      FROM public.audit_log
     WHERE (entity_table = 'bookings' AND entity_id = v_booking_id AND operation = 'UPDATE')
        OR (entity_table = 'tickets' AND entity_id = v_ticket_id AND operation = 'UPDATE');
    IF v_audit_count <> 2 THEN
        RAISE EXCEPTION 'Expected 2 cancellation audit rows, got %', v_audit_count;
    END IF;
    RAISE NOTICE 'PASS: booking and ticket UPDATE events are audited';

    SELECT COUNT(*)
      INTO v_available_count
      FROM public.skyroute_get_available_seats(v_flight, CURRENT_TIMESTAMP);
    IF v_available_count <> 2 THEN
        RAISE EXCEPTION 'Expected 2 available seats after cancellation, got %', v_available_count;
    END IF;
    RAISE NOTICE 'PASS: cancelled ticket releases its seat';

    SELECT r.created_booking_id, r.created_ticket_id
      INTO v_booking_id_2, v_ticket_id_2
      FROM public.skyroute_create_booking_with_tickets(
          v_passenger,
          'RT-BOOK-002',
          jsonb_build_array(
              jsonb_build_object(
                  'flight_id', v_flight,
                  'price_id', v_price,
                  'seat_id', v_seat_a,
                  'ticket_number', 'RT-TICKET-002'
              )
          )
      ) AS r;

    IF NOT EXISTS (SELECT 1 FROM public.tickets WHERE ticket_id = v_ticket_id_2 AND status = 'ISSUED') THEN
        RAISE EXCEPTION 'Re-sale after cancellation did not create an issued ticket';
    END IF;
    RAISE NOTICE 'PASS: released seat can be sold again with a new ticket';

    BEGIN
        PERFORM 1
        FROM public.skyroute_create_booking_with_tickets(
            v_passenger,
            'RT-BOOK-ATOMIC',
            jsonb_build_array(
                jsonb_build_object(
                    'flight_id', v_flight,
                    'price_id', v_price,
                    'seat_id', v_seat_b,
                    'ticket_number', 'RT-TICKET-003'
                ),
                jsonb_build_object(
                    'flight_id', v_flight,
                    'price_id', v_price,
                    'seat_id', v_seat_a,
                    'ticket_number', 'RT-TICKET-004'
                )
            )
        );
        RAISE EXCEPTION 'Expected multi-ticket booking to fail on duplicate seat';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PASS: one invalid ticket rolls back the entire multi-ticket booking';
    END;

    IF EXISTS (SELECT 1 FROM public.bookings WHERE booking_code = 'RT-BOOK-ATOMIC')
       OR EXISTS (SELECT 1 FROM public.tickets WHERE ticket_number = 'RT-TICKET-003') THEN
        RAISE EXCEPTION 'Multi-ticket operation left partial data after failure';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.audit_log
        WHERE entity_table = 'tickets'
          AND entity_id = v_ticket_id
          AND operation = 'UPDATE'
          AND old_data ->> 'status' = 'ISSUED'
          AND new_data ->> 'status' = 'CANCELLED'
    ) THEN
        RAISE EXCEPTION 'Audit log does not contain ticket status before/after images';
    END IF;
    RAISE NOTICE 'PASS: audit log retains old and new JSONB images';

    BEGIN
        UPDATE public.audit_log SET operation = 'DELETE'
         WHERE entity_table = 'tickets' AND entity_id = v_ticket_id;
        RAISE EXCEPTION 'Expected audit log mutation to be rejected';
    EXCEPTION
        WHEN insufficient_privilege THEN
            RAISE NOTICE 'PASS: audit history cannot be modified or deleted';
    END;

    RAISE NOTICE 'ALL SKYROUTE ROUTINE AND AUDIT TESTS PASSED';
END;
$$;

ROLLBACK;
