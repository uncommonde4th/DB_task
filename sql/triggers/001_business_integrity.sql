CREATE OR REPLACE FUNCTION skyroute_validate_flight_gate_airport()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_departure_airport_id BIGINT;
    v_arrival_airport_id   BIGINT;
    v_gate_airport_id      BIGINT;
    v_expected_airport_id  BIGINT;
BEGIN
    SELECT f.departure_airport_id, f.arrival_airport_id
      INTO v_departure_airport_id, v_arrival_airport_id
      FROM flights AS f
     WHERE f.flight_id = NEW.flight_id
     FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Flight % does not exist', NEW.flight_id
            USING ERRCODE = '23503';
    END IF;

    SELECT g.airport_id
      INTO v_gate_airport_id
      FROM gates AS g
     WHERE g.gate_id = NEW.gate_id
     FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Gate % does not exist', NEW.gate_id
            USING ERRCODE = '23503';
    END IF;

    IF NEW.gate_type = 'DEPARTURE' THEN
        v_expected_airport_id := v_departure_airport_id;
    ELSIF NEW.gate_type = 'ARRIVAL' THEN
        v_expected_airport_id := v_arrival_airport_id;
    ELSE
        RAISE EXCEPTION 'Unsupported gate_type: %', NEW.gate_type
            USING ERRCODE = '23514';
    END IF;

    IF v_gate_airport_id IS DISTINCT FROM v_expected_airport_id THEN
        RAISE EXCEPTION
            'Gate % belongs to airport %, but flight % requires airport % for %',
            NEW.gate_id, v_gate_airport_id, NEW.flight_id,
            v_expected_airport_id, NEW.gate_type
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS flight_gates_validate_airport ON flight_gates;
CREATE TRIGGER flight_gates_validate_airport
BEFORE INSERT OR UPDATE OF flight_id, gate_id, gate_type
ON flight_gates
FOR EACH ROW
EXECUTE FUNCTION skyroute_validate_flight_gate_airport();


CREATE OR REPLACE FUNCTION skyroute_guard_flight_definition_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.departure_airport_id IS DISTINCT FROM OLD.departure_airport_id
       OR NEW.arrival_airport_id IS DISTINCT FROM OLD.arrival_airport_id THEN
        IF EXISTS (
            SELECT 1
              FROM flight_gates AS fg
              JOIN gates AS g ON g.gate_id = fg.gate_id
             WHERE fg.flight_id = OLD.flight_id
               AND (
                    (fg.gate_type = 'DEPARTURE'
                     AND g.airport_id IS DISTINCT FROM NEW.departure_airport_id)
                 OR (fg.gate_type = 'ARRIVAL'
                     AND g.airport_id IS DISTINCT FROM NEW.arrival_airport_id)
               )
        ) THEN
            RAISE EXCEPTION
                'Cannot change route of flight %: an assigned gate belongs to a different airport',
                OLD.flight_id
                USING ERRCODE = '23514';
        END IF;
    END IF;

    IF NEW.aircraft_id IS DISTINCT FROM OLD.aircraft_id THEN
        IF EXISTS (
            SELECT 1
              FROM tickets AS t
              JOIN aircraft_seats AS s ON s.seat_id = t.seat_id
             WHERE t.flight_id = OLD.flight_id
               AND s.aircraft_id IS DISTINCT FROM NEW.aircraft_id
        ) THEN
            RAISE EXCEPTION
                'Cannot change aircraft of flight %: tickets already reference seats of another aircraft',
                OLD.flight_id
                USING ERRCODE = '23514';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS flights_guard_definition_update ON flights;
CREATE TRIGGER flights_guard_definition_update
BEFORE UPDATE OF departure_airport_id, arrival_airport_id, aircraft_id
ON flights
FOR EACH ROW
EXECUTE FUNCTION skyroute_guard_flight_definition_update();


CREATE OR REPLACE FUNCTION skyroute_guard_gate_airport_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.airport_id IS DISTINCT FROM OLD.airport_id
       AND EXISTS (
            SELECT 1
              FROM flight_gates AS fg
              JOIN flights AS f ON f.flight_id = fg.flight_id
             WHERE fg.gate_id = OLD.gate_id
               AND (
                    (fg.gate_type = 'DEPARTURE'
                     AND f.departure_airport_id IS DISTINCT FROM NEW.airport_id)
                 OR (fg.gate_type = 'ARRIVAL'
                     AND f.arrival_airport_id IS DISTINCT FROM NEW.airport_id)
               )
       ) THEN
        RAISE EXCEPTION
            'Cannot move gate % to airport %: it is assigned to a flight using another airport',
            OLD.gate_id, NEW.airport_id
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS gates_guard_airport_update ON gates;
CREATE TRIGGER gates_guard_airport_update
BEFORE UPDATE OF airport_id
ON gates
FOR EACH ROW
EXECUTE FUNCTION skyroute_guard_gate_airport_update();



CREATE OR REPLACE FUNCTION skyroute_validate_ticket_integrity()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_flight_aircraft_id BIGINT;
    v_seat_aircraft_id   BIGINT;
    v_seat_class         VARCHAR(20);
    v_price_flight_id    BIGINT;
    v_price_seat_class   VARCHAR(20);
    v_tariff_price       NUMERIC(10, 2);
    v_valid_from         DATE;
    v_valid_to           DATE;
    v_booking_status     VARCHAR(20);
    v_sale_date          DATE;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF NEW.booking_id IS DISTINCT FROM OLD.booking_id
           OR NEW.flight_id IS DISTINCT FROM OLD.flight_id
           OR NEW.price_id IS DISTINCT FROM OLD.price_id
           OR NEW.seat_id IS DISTINCT FROM OLD.seat_id
           OR NEW.ticket_number IS DISTINCT FROM OLD.ticket_number
           OR NEW.price IS DISTINCT FROM OLD.price
           OR NEW.issued_at IS DISTINCT FROM OLD.issued_at THEN
            RAISE EXCEPTION
                'Ticket purchase details are immutable; only ticket status may be changed'
                USING ERRCODE = '23514';
        END IF;

        IF OLD.status = 'CANCELLED' AND NEW.status = 'ISSUED' THEN
            RAISE EXCEPTION
                'A cancelled ticket cannot be reactivated; create a new ticket for a new sale'
                USING ERRCODE = '23514';
        END IF;

        RETURN NEW;
    END IF;

    SELECT f.aircraft_id
      INTO v_flight_aircraft_id
      FROM flights AS f
     WHERE f.flight_id = NEW.flight_id
     FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Flight % does not exist', NEW.flight_id
            USING ERRCODE = '23503';
    END IF;

    SELECT s.aircraft_id, s.seat_class
      INTO v_seat_aircraft_id, v_seat_class
      FROM aircraft_seats AS s
     WHERE s.seat_id = NEW.seat_id
     FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Seat % does not exist', NEW.seat_id
            USING ERRCODE = '23503';
    END IF;

    IF v_seat_aircraft_id IS DISTINCT FROM v_flight_aircraft_id THEN
        RAISE EXCEPTION
            'Seat % belongs to aircraft %, while flight % uses aircraft %',
            NEW.seat_id, v_seat_aircraft_id, NEW.flight_id, v_flight_aircraft_id
            USING ERRCODE = '23514';
    END IF;

    SELECT p.flight_id, p.seat_class, p.price, p.valid_from, p.valid_to
      INTO v_price_flight_id, v_price_seat_class, v_tariff_price,
           v_valid_from, v_valid_to
      FROM flight_prices AS p
     WHERE p.price_id = NEW.price_id
     FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Tariff % does not exist', NEW.price_id
            USING ERRCODE = '23503';
    END IF;

    IF v_price_flight_id IS DISTINCT FROM NEW.flight_id THEN
        RAISE EXCEPTION
            'Tariff % belongs to flight %, not flight %',
            NEW.price_id, v_price_flight_id, NEW.flight_id
            USING ERRCODE = '23514';
    END IF;

    IF v_seat_class IS DISTINCT FROM v_price_seat_class THEN
        RAISE EXCEPTION
            'Seat % has class %, but tariff % has class %',
            NEW.seat_id, v_seat_class, NEW.price_id, v_price_seat_class
            USING ERRCODE = '23514';
    END IF;

    IF NEW.issued_at IS NULL THEN
        NEW.issued_at := CURRENT_TIMESTAMP;
    END IF;
    v_sale_date := (NEW.issued_at AT TIME ZONE 'Europe/Moscow')::DATE;

    IF v_sale_date < v_valid_from OR v_sale_date > v_valid_to THEN
        RAISE EXCEPTION
            'Tariff % is valid for sale from % through %, but ticket sale date is % (Europe/Moscow)',
            NEW.price_id, v_valid_from, v_valid_to, v_sale_date
            USING ERRCODE = '23514';
    END IF;

    SELECT b.status
      INTO v_booking_status
      FROM bookings AS b
     WHERE b.booking_id = NEW.booking_id
     FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % does not exist', NEW.booking_id
            USING ERRCODE = '23503';
    END IF;

    IF NEW.status = 'ISSUED' AND v_booking_status <> 'CONFIRMED' THEN
        RAISE EXCEPTION
            'A ticket can be issued only for a CONFIRMED booking; booking % has status %',
            NEW.booking_id, v_booking_status
            USING ERRCODE = '23514';
    END IF;

    NEW.price := v_tariff_price;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tickets_validate_integrity ON tickets;
CREATE TRIGGER tickets_validate_integrity
BEFORE INSERT OR UPDATE
ON tickets
FOR EACH ROW
EXECUTE FUNCTION skyroute_validate_ticket_integrity();


CREATE OR REPLACE FUNCTION skyroute_guard_aircraft_seat_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF (NEW.aircraft_id IS DISTINCT FROM OLD.aircraft_id
        OR NEW.seat_number IS DISTINCT FROM OLD.seat_number
        OR NEW.seat_class IS DISTINCT FROM OLD.seat_class)
       AND EXISTS (
            SELECT 1
              FROM tickets AS t
             WHERE t.seat_id = OLD.seat_id
       ) THEN
        RAISE EXCEPTION
            'Cannot change aircraft, number or class of seat % after it has been referenced by a ticket',
            OLD.seat_id
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS aircraft_seats_guard_update ON aircraft_seats;
CREATE TRIGGER aircraft_seats_guard_update
BEFORE UPDATE OF aircraft_id, seat_number, seat_class
ON aircraft_seats
FOR EACH ROW
EXECUTE FUNCTION skyroute_guard_aircraft_seat_update();


CREATE OR REPLACE FUNCTION skyroute_guard_used_tariff_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF (NEW.flight_id IS DISTINCT FROM OLD.flight_id
        OR NEW.seat_class IS DISTINCT FROM OLD.seat_class
        OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
        OR NEW.valid_to IS DISTINCT FROM OLD.valid_to)
       AND EXISTS (
            SELECT 1
              FROM tickets AS t
             WHERE t.price_id = OLD.price_id
       ) THEN
        RAISE EXCEPTION
            'Cannot change flight, class or sale period of tariff % after it has been used by a ticket; create a new tariff instead',
            OLD.price_id
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS flight_prices_guard_used_tariff_update ON flight_prices;
CREATE TRIGGER flight_prices_guard_used_tariff_update
BEFORE UPDATE OF flight_id, seat_class, valid_from, valid_to
ON flight_prices
FOR EACH ROW
EXECUTE FUNCTION skyroute_guard_used_tariff_update();


COMMENT ON FUNCTION skyroute_validate_flight_gate_airport() IS
    'Ensures a departure/arrival gate belongs to the corresponding airport of its flight.';
COMMENT ON FUNCTION skyroute_validate_ticket_integrity() IS
    'Validates aircraft-seat, seat-tariff class, tariff sale period and booking status; snapshots tariff price.';
COMMENT ON FUNCTION skyroute_guard_flight_definition_update() IS
    'Prevents flight route or aircraft changes that would invalidate assigned gates or ticketed seats.';
