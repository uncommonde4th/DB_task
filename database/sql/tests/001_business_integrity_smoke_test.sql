BEGIN;

DO $skyroute_test$
DECLARE
    v_airport_a BIGINT;
    v_airport_b BIGINT;
    v_airport_c BIGINT;
    v_gate_a BIGINT;
    v_gate_b BIGINT;
    v_gate_c BIGINT;
    v_aircraft_a BIGINT;
    v_aircraft_b BIGINT;
    v_seat_economy BIGINT;
    v_seat_business BIGINT;
    v_seat_first BIGINT;
    v_seat_other_aircraft BIGINT;
    v_flight BIGINT;
    v_price_economy BIGINT;
    v_price_business BIGINT;
    v_price_first BIGINT;
    v_price_expired BIGINT;
    v_passenger BIGINT;
    v_booking BIGINT;
    v_cancelled_booking BIGINT;
    v_ticket BIGINT;
    v_ticket_after_cancellation BIGINT;
    v_saved_price NUMERIC(10,2);
    v_expected_price NUMERIC(10,2) := 8500.00;
    v_sale_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE;
    v_rejected BOOLEAN;
BEGIN
    RAISE NOTICE 'TEST SETUP: creating isolated fixture rows';

    INSERT INTO airports (iata_code, name, city, timezone_name)
    VALUES ('TSA', 'SkyRoute Test Airport A', 'Test City A', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_a;

    INSERT INTO airports (iata_code, name, city, timezone_name)
    VALUES ('TSB', 'SkyRoute Test Airport B', 'Test City B', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_b;

    INSERT INTO airports (iata_code, name, city, timezone_name)
    VALUES ('TSC', 'SkyRoute Test Airport C', 'Test City C', 'Europe/Moscow')
    RETURNING airport_id INTO v_airport_c;

    INSERT INTO gates (airport_id, gate_number)
    VALUES (v_airport_a, 'TA-1')
    RETURNING gate_id INTO v_gate_a;

    INSERT INTO gates (airport_id, gate_number)
    VALUES (v_airport_b, 'TB-1')
    RETURNING gate_id INTO v_gate_b;

    INSERT INTO gates (airport_id, gate_number)
    VALUES (v_airport_c, 'TC-1')
    RETURNING gate_id INTO v_gate_c;

    INSERT INTO aircrafts (model, total_seats)
    VALUES ('SkyRoute Test A320', 3)
    RETURNING aircraft_id INTO v_aircraft_a;

    INSERT INTO aircrafts (model, total_seats)
    VALUES ('SkyRoute Test B737', 1)
    RETURNING aircraft_id INTO v_aircraft_b;

    INSERT INTO aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft_a, '1A', 'ECONOMY')
    RETURNING seat_id INTO v_seat_economy;

    INSERT INTO aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft_a, '1B', 'BUSINESS')
    RETURNING seat_id INTO v_seat_business;

    INSERT INTO aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft_a, '1C', 'FIRST')
    RETURNING seat_id INTO v_seat_first;

    INSERT INTO aircraft_seats (aircraft_id, seat_number, seat_class)
    VALUES (v_aircraft_b, '1A', 'ECONOMY')
    RETURNING seat_id INTO v_seat_other_aircraft;

    INSERT INTO flights (
        flight_number, aircraft_id,
        departure_airport_id, arrival_airport_id,
        departure_time, arrival_time
    )
    VALUES (
        'SRTEST1', v_aircraft_a,
        v_airport_a, v_airport_b,
        TIMESTAMPTZ '2027-01-15 10:00:00 Europe/Moscow',
        TIMESTAMPTZ '2027-01-15 12:00:00 Europe/Moscow'
    )
    RETURNING flight_id INTO v_flight;

    INSERT INTO flight_gates (flight_id, gate_id, gate_type)
    VALUES (v_flight, v_gate_a, 'DEPARTURE');

    INSERT INTO flight_gates (flight_id, gate_id, gate_type)
    VALUES (v_flight, v_gate_b, 'ARRIVAL');
    RAISE NOTICE 'PASS: valid departure and arrival gates are accepted';

    v_rejected := FALSE;
    BEGIN
        INSERT INTO flight_gates (flight_id, gate_id, gate_type)
        VALUES (v_flight, v_gate_b, 'DEPARTURE');
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: a gate from the wrong airport was accepted';
    END IF;
    RAISE NOTICE 'PASS: wrong-airport gate assignment is rejected';

    v_rejected := FALSE;
    BEGIN
        UPDATE gates
           SET airport_id = v_airport_c
         WHERE gate_id = v_gate_a;
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: moving an assigned gate to another airport was accepted';
    END IF;
    RAISE NOTICE 'PASS: moving an assigned gate to another airport is rejected';

    v_rejected := FALSE;
    BEGIN
        UPDATE flights
           SET departure_airport_id = v_airport_c
         WHERE flight_id = v_flight;
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: changing the route with an incompatible assigned gate was accepted';
    END IF;
    RAISE NOTICE 'PASS: route change that invalidates a gate is rejected';

    INSERT INTO flight_prices (flight_id, seat_class, price, valid_from, valid_to)
    VALUES (v_flight, 'ECONOMY', v_expected_price, v_sale_today - 1, v_sale_today + 30)
    RETURNING price_id INTO v_price_economy;

    INSERT INTO flight_prices (flight_id, seat_class, price, valid_from, valid_to)
    VALUES (v_flight, 'BUSINESS', 25000.00, v_sale_today - 1, v_sale_today + 30)
    RETURNING price_id INTO v_price_business;

    INSERT INTO flight_prices (flight_id, seat_class, price, valid_from, valid_to)
    VALUES (v_flight, 'FIRST', 40000.00, v_sale_today - 1, v_sale_today + 30)
    RETURNING price_id INTO v_price_first;

    INSERT INTO flight_prices (flight_id, seat_class, price, valid_from, valid_to)
    VALUES (v_flight, 'ECONOMY', 7000.00, v_sale_today - 20, v_sale_today - 10)
    RETURNING price_id INTO v_price_expired;

    v_rejected := FALSE;
    BEGIN
        INSERT INTO flight_prices (flight_id, seat_class, price, valid_from, valid_to)
        VALUES (v_flight, 'ECONOMY', 9000.00, v_sale_today, v_sale_today + 5);
    EXCEPTION WHEN exclusion_violation THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: overlapping tariff period was accepted';
    END IF;
    RAISE NOTICE 'PASS: overlapping tariff periods are rejected';

    INSERT INTO passengers (first_name, last_name, passport_number)
    VALUES ('Test', 'Passenger', 'TEST-PASSPORT-001')
    RETURNING passenger_id INTO v_passenger;

    INSERT INTO bookings (passenger_id, booking_code, status)
    VALUES (v_passenger, 'TESTBOOK001', 'CONFIRMED')
    RETURNING booking_id INTO v_booking;

    INSERT INTO bookings (passenger_id, booking_code, status)
    VALUES (v_passenger, 'TESTBOOK002', 'CANCELLED')
    RETURNING booking_id INTO v_cancelled_booking;

    v_rejected := FALSE;
    BEGIN
        INSERT INTO tickets (
            booking_id, flight_id, price_id, seat_id,
            ticket_number, price, issued_at, status
        )
        VALUES (
            v_booking, v_flight, v_price_economy, v_seat_other_aircraft,
            'T-WRONG-AIRCRAFT', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
        );
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: a seat from another aircraft was accepted';
    END IF;
    RAISE NOTICE 'PASS: seat from another aircraft is rejected';

    v_rejected := FALSE;
    BEGIN
        INSERT INTO tickets (
            booking_id, flight_id, price_id, seat_id,
            ticket_number, price, issued_at, status
        )
        VALUES (
            v_booking, v_flight, v_price_economy, v_seat_business,
            'T-WRONG-CLASS', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
        );
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: a tariff with a mismatched seat class was accepted';
    END IF;
    RAISE NOTICE 'PASS: tariff class mismatch is rejected';

    v_rejected := FALSE;
    BEGIN
        INSERT INTO tickets (
            booking_id, flight_id, price_id, seat_id,
            ticket_number, price, issued_at, status
        )
        VALUES (
            v_booking, v_flight, v_price_expired, v_seat_economy,
            'T-EXPIRED-TARIFF', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
        );
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: an expired tariff was accepted';
    END IF;
    RAISE NOTICE 'PASS: tariff outside its sale period is rejected';

    v_rejected := FALSE;
    BEGIN
        INSERT INTO tickets (
            booking_id, flight_id, price_id, seat_id,
            ticket_number, price, issued_at, status
        )
        VALUES (
            v_cancelled_booking, v_flight, v_price_economy, v_seat_economy,
            'T-CANCEL-BOOKING', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
        );
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: a ticket was issued for a cancelled booking';
    END IF;
    RAISE NOTICE 'PASS: ticket issuance for a cancelled booking is rejected';

    INSERT INTO tickets (
        booking_id, flight_id, price_id, seat_id,
        ticket_number, price, issued_at, status
    )
    VALUES (
        v_booking, v_flight, v_price_economy, v_seat_economy,
        'T-VALID-001', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
    )
    RETURNING ticket_id INTO v_ticket;

    SELECT price INTO v_saved_price
      FROM tickets
     WHERE ticket_id = v_ticket;

    IF v_saved_price <> v_expected_price THEN
        RAISE EXCEPTION
            'FAIL: ticket price snapshot is %, expected %',
            v_saved_price, v_expected_price;
    END IF;
    RAISE NOTICE 'PASS: valid ticket is issued and price snapshot equals %', v_saved_price;

    v_rejected := FALSE;
    BEGIN
        INSERT INTO tickets (
            booking_id, flight_id, price_id, seat_id,
            ticket_number, price, issued_at, status
        )
        VALUES (
            v_booking, v_flight, v_price_economy, v_seat_economy,
            'T-DUP-SEAT', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
        );
    EXCEPTION WHEN unique_violation THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: duplicate active ticket for the same flight/seat was accepted';
    END IF;
    RAISE NOTICE 'PASS: duplicate sale of an issued seat is rejected';

    UPDATE tickets
       SET status = 'CANCELLED'
     WHERE ticket_id = v_ticket;

    INSERT INTO tickets (
        booking_id, flight_id, price_id, seat_id,
        ticket_number, price, issued_at, status
    )
    VALUES (
        v_booking, v_flight, v_price_economy, v_seat_economy,
        'T-RESALE-001', 1.00, CURRENT_TIMESTAMP, 'ISSUED'
    )
    RETURNING ticket_id INTO v_ticket_after_cancellation;

    IF NOT EXISTS (
        SELECT 1 FROM tickets
         WHERE ticket_id = v_ticket AND status = 'CANCELLED'
    ) THEN
        RAISE EXCEPTION 'FAIL: original cancelled ticket was not preserved';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM tickets
         WHERE ticket_id = v_ticket_after_cancellation AND status = 'ISSUED'
    ) THEN
        RAISE EXCEPTION 'FAIL: seat resale after cancellation did not create an issued ticket';
    END IF;
    RAISE NOTICE 'PASS: cancelled seat can be sold again; old ticket remains in history';

    v_rejected := FALSE;
    BEGIN
        UPDATE tickets
           SET price = price + 1
         WHERE ticket_id = v_ticket_after_cancellation;
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: ticket historical price was editable';
    END IF;
    RAISE NOTICE 'PASS: ticket purchase facts are immutable';

    v_rejected := FALSE;
    BEGIN
        UPDATE aircraft_seats
           SET seat_class = 'BUSINESS'
         WHERE seat_id = v_seat_economy;
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: a seat referenced by a ticket was modified';
    END IF;
    RAISE NOTICE 'PASS: historical seat definition is protected';

    v_rejected := FALSE;
    BEGIN
        UPDATE flight_prices
           SET valid_to = valid_to + 1
         WHERE price_id = v_price_economy;
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: a used tariff sale period was modified';
    END IF;
    RAISE NOTICE 'PASS: historical tariff attributes are protected';

    v_rejected := FALSE;
    BEGIN
        UPDATE flights
           SET aircraft_id = v_aircraft_b
         WHERE flight_id = v_flight;
    EXCEPTION WHEN SQLSTATE '23514' THEN
        v_rejected := TRUE;
    END;
    IF NOT v_rejected THEN
        RAISE EXCEPTION 'FAIL: flight aircraft was changed despite existing tickets';
    END IF;
    RAISE NOTICE 'PASS: aircraft of a flight with historical tickets is protected';

    RAISE NOTICE 'ALL SKYROUTE BUSINESS-INTEGRITY TESTS PASSED';
END;
$skyroute_test$;

ROLLBACK;
