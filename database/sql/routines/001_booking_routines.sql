CREATE OR REPLACE FUNCTION public.skyroute_get_available_seats(
    p_flight_id BIGINT,
    p_sale_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
)
RETURNS TABLE (
    seat_id BIGINT,
    seat_number VARCHAR(5),
    seat_class VARCHAR(20),
    price_id BIGINT,
    price NUMERIC(10, 2)
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        s.seat_id,
        s.seat_number,
        s.seat_class,
        fp.price_id,
        fp.price
    FROM public.flights AS f
    JOIN public.aircraft_seats AS s
      ON s.aircraft_id = f.aircraft_id
    JOIN public.flight_prices AS fp
      ON fp.flight_id = f.flight_id
     AND fp.seat_class = s.seat_class
    WHERE f.flight_id = p_flight_id
      AND (COALESCE(p_sale_at, statement_timestamp())
           AT TIME ZONE 'Europe/Moscow')::DATE
          BETWEEN fp.valid_from AND fp.valid_to
      AND NOT EXISTS (
          SELECT 1
          FROM public.tickets AS t
          WHERE t.flight_id = f.flight_id
            AND t.seat_id = s.seat_id
            AND t.status = 'ISSUED'
      )
    ORDER BY s.seat_number;
$$;

COMMENT ON FUNCTION public.skyroute_get_available_seats(BIGINT, TIMESTAMPTZ) IS
    'Lists unoccupied seats and currently saleable matching tariffs for a flight; tariff dates use the Europe/Moscow calendar.';


CREATE OR REPLACE FUNCTION public.skyroute_create_booking_with_tickets(
    p_passenger_id BIGINT,
    p_booking_code VARCHAR(16),
    p_tickets JSONB
)
RETURNS TABLE (
    created_booking_id BIGINT,
    created_ticket_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking_id BIGINT;
    v_item JSONB;
    v_flight_id BIGINT;
    v_price_id BIGINT;
    v_seat_id BIGINT;
    v_ticket_number TEXT;
    v_ticket_id BIGINT;
    v_constraint_name TEXT;
    v_item_number INTEGER := 0;
BEGIN
    IF p_booking_code IS NULL OR BTRIM(p_booking_code) = '' THEN
        RAISE EXCEPTION 'Booking code must not be empty'
            USING ERRCODE = '22023';
    END IF;

    IF p_tickets IS NULL OR jsonb_typeof(p_tickets) IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'p_tickets must be a JSON array'
            USING ERRCODE = '22023';
    END IF;

    IF jsonb_array_length(p_tickets) = 0 THEN
        RAISE EXCEPTION 'A booking must contain at least one ticket'
            USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.bookings (
        passenger_id, booking_code, booking_date, status
    )
    VALUES (
        p_passenger_id, p_booking_code, CURRENT_TIMESTAMP, 'CONFIRMED'
    )
    RETURNING booking_id INTO v_booking_id;

    FOR v_item IN
        SELECT item.value
        FROM jsonb_array_elements(p_tickets) AS item(value)
    LOOP
        v_item_number := v_item_number + 1;

        IF jsonb_typeof(v_item) IS DISTINCT FROM 'object' THEN
            RAISE EXCEPTION 'Ticket item % must be a JSON object', v_item_number
                USING ERRCODE = '22023';
        END IF;

        BEGIN
            v_flight_id := NULLIF(v_item ->> 'flight_id', '')::BIGINT;
            v_price_id := NULLIF(v_item ->> 'price_id', '')::BIGINT;
            v_seat_id := NULLIF(v_item ->> 'seat_id', '')::BIGINT;
        EXCEPTION
            WHEN invalid_text_representation OR numeric_value_out_of_range THEN
                RAISE EXCEPTION
                    'Ticket item % must contain valid integer flight_id, price_id and seat_id values',
                    v_item_number
                    USING ERRCODE = '22023';
        END;

        v_ticket_number := NULLIF(v_item ->> 'ticket_number', '');

        IF v_flight_id IS NULL OR v_price_id IS NULL OR v_seat_id IS NULL
           OR v_ticket_number IS NULL OR BTRIM(v_ticket_number) = '' THEN
            RAISE EXCEPTION
                'Ticket item % must contain flight_id, price_id, seat_id and a non-empty ticket_number',
                v_item_number
                USING ERRCODE = '22023';
        END IF;

        BEGIN
            INSERT INTO public.tickets (
                booking_id,
                flight_id,
                price_id,
                seat_id,
                ticket_number,
                status
            )
            VALUES (
                v_booking_id,
                v_flight_id,
                v_price_id,
                v_seat_id,
                v_ticket_number,
                'ISSUED'
            )
            RETURNING ticket_id INTO v_ticket_id;
        EXCEPTION
            WHEN unique_violation THEN
                GET STACKED DIAGNOSTICS v_constraint_name = CONSTRAINT_NAME;
                IF v_constraint_name = 'tickets_one_issued_seat_per_flight' THEN
                    RAISE EXCEPTION
                        'Seat % is already sold for flight %', v_seat_id, v_flight_id
                        USING ERRCODE = '23505',
                              CONSTRAINT = 'tickets_one_issued_seat_per_flight';
                END IF;
                RAISE;
        END;

        created_booking_id := v_booking_id;
        created_ticket_id := v_ticket_id;
        RETURN NEXT;
    END LOOP;
END;
$$;

COMMENT ON FUNCTION public.skyroute_create_booking_with_tickets(BIGINT, VARCHAR, JSONB) IS
    'Creates one confirmed booking with one or more tickets atomically; any invalid ticket rolls back the complete function call.';


CREATE OR REPLACE PROCEDURE public.skyroute_cancel_booking(
    IN p_booking_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking_status VARCHAR(20);
BEGIN
    SELECT b.status
      INTO v_booking_status
      FROM public.bookings AS b
     WHERE b.booking_id = p_booking_id
     FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % does not exist', p_booking_id
            USING ERRCODE = '23503';
    END IF;

    IF v_booking_status = 'CANCELLED' THEN
        RAISE NOTICE 'Booking % is already cancelled', p_booking_id;
        RETURN;
    END IF;

    UPDATE public.tickets
       SET status = 'CANCELLED'
     WHERE booking_id = p_booking_id
       AND status = 'ISSUED';

    UPDATE public.bookings
       SET status = 'CANCELLED'
     WHERE booking_id = p_booking_id;
END;
$$;

COMMENT ON PROCEDURE public.skyroute_cancel_booking(BIGINT) IS
    'Cancels all issued tickets in a booking and then marks the booking cancelled; all changes are atomic and audited.';
