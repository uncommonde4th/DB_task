BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE airports
    ADD COLUMN IF NOT EXISTS timezone_name VARCHAR(64) NOT NULL DEFAULT 'UTC';

ALTER TABLE bookings
    ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'CONFIRMED';

ALTER TABLE tickets
    ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'ISSUED';

DO $$
DECLARE
    airport_code_type TEXT;
BEGIN
    SELECT data_type INTO airport_code_type
    FROM information_schema.columns
    WHERE table_schema = current_schema()
      AND table_name = 'airports'
      AND column_name = 'iata_code';

    IF airport_code_type = 'character' THEN
        ALTER TABLE airports
            ALTER COLUMN iata_code TYPE VARCHAR(3)
            USING BTRIM(iata_code::TEXT);
    END IF;
END;
$$;

ALTER TABLE aircraft_seats
    DROP CONSTRAINT IF EXISTS aircraft_seats_seat_id_aircraft_id_key;
ALTER TABLE gates
    DROP CONSTRAINT IF EXISTS gates_gate_id_airport_id_key;
ALTER TABLE flights
    DROP CONSTRAINT IF EXISTS flights_flight_id_aircraft_id_key;

DO $$
DECLARE
    item RECORD;
    current_schema_name TEXT := current_schema();
BEGIN
    FOR item IN
        SELECT table_name, column_name
        FROM information_schema.columns
        WHERE table_schema = current_schema_name
          AND (table_name, column_name) IN (
              ('flights', 'departure_time'),
              ('flights', 'arrival_time'),
              ('bookings', 'booking_date'),
              ('tickets', 'issued_at')
          )
          AND data_type = 'timestamp without time zone'
    LOOP
        EXECUTE format(
            'ALTER TABLE %I.%I ALTER COLUMN %I TYPE TIMESTAMPTZ USING %I AT TIME ZONE %L',
            current_schema_name,
            item.table_name,
            item.column_name,
            item.column_name,
            'Europe/Moscow'
        );
    END LOOP;
END;
$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'airports_iata_code_format') THEN
        ALTER TABLE airports ADD CONSTRAINT airports_iata_code_format
            CHECK (iata_code ~ '^[A-Z]{3}$') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'airports_name_not_blank') THEN
        ALTER TABLE airports ADD CONSTRAINT airports_name_not_blank
            CHECK (name ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'airports_city_not_blank') THEN
        ALTER TABLE airports ADD CONSTRAINT airports_city_not_blank
            CHECK (city ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'airports_timezone_not_blank') THEN
        ALTER TABLE airports ADD CONSTRAINT airports_timezone_not_blank
            CHECK (timezone_name ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'aircrafts_model_not_blank') THEN
        ALTER TABLE aircrafts ADD CONSTRAINT aircrafts_model_not_blank
            CHECK (model ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'aircraft_seats_seat_number_not_blank') THEN
        ALTER TABLE aircraft_seats ADD CONSTRAINT aircraft_seats_seat_number_not_blank
            CHECK (seat_number ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'aircraft_seats_class_valid') THEN
        ALTER TABLE aircraft_seats ADD CONSTRAINT aircraft_seats_class_valid
            CHECK (seat_class IN ('ECONOMY', 'BUSINESS', 'FIRST')) NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'gates_gate_number_not_blank') THEN
        ALTER TABLE gates ADD CONSTRAINT gates_gate_number_not_blank
            CHECK (gate_number ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'flight_gates_type_valid') THEN
        ALTER TABLE flight_gates ADD CONSTRAINT flight_gates_type_valid
            CHECK (gate_type IN ('DEPARTURE', 'ARRIVAL')) NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'flight_prices_class_valid') THEN
        ALTER TABLE flight_prices ADD CONSTRAINT flight_prices_class_valid
            CHECK (seat_class IN ('ECONOMY', 'BUSINESS', 'FIRST')) NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'passengers_first_name_not_blank') THEN
        ALTER TABLE passengers ADD CONSTRAINT passengers_first_name_not_blank
            CHECK (first_name ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'passengers_last_name_not_blank') THEN
        ALTER TABLE passengers ADD CONSTRAINT passengers_last_name_not_blank
            CHECK (last_name ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'passengers_passport_not_blank') THEN
        ALTER TABLE passengers ADD CONSTRAINT passengers_passport_not_blank
            CHECK (passport_number ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'bookings_code_not_blank') THEN
        ALTER TABLE bookings ADD CONSTRAINT bookings_code_not_blank
            CHECK (booking_code ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'bookings_status_valid') THEN
        ALTER TABLE bookings ADD CONSTRAINT bookings_status_valid
            CHECK (status IN ('CONFIRMED', 'CANCELLED')) NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_ticket_number_not_blank') THEN
        ALTER TABLE tickets ADD CONSTRAINT tickets_ticket_number_not_blank
            CHECK (ticket_number ~ '[^[:space:]]') NOT VALID;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'tickets_status_valid') THEN
        ALTER TABLE tickets ADD CONSTRAINT tickets_status_valid
            CHECK (status IN ('ISSUED', 'CANCELLED')) NOT VALID;
    END IF;
END;
$$;

ALTER TABLE airports VALIDATE CONSTRAINT airports_iata_code_format;
ALTER TABLE airports VALIDATE CONSTRAINT airports_name_not_blank;
ALTER TABLE airports VALIDATE CONSTRAINT airports_city_not_blank;
ALTER TABLE airports VALIDATE CONSTRAINT airports_timezone_not_blank;
ALTER TABLE aircrafts VALIDATE CONSTRAINT aircrafts_model_not_blank;
ALTER TABLE aircraft_seats VALIDATE CONSTRAINT aircraft_seats_seat_number_not_blank;
ALTER TABLE aircraft_seats VALIDATE CONSTRAINT aircraft_seats_class_valid;
ALTER TABLE gates VALIDATE CONSTRAINT gates_gate_number_not_blank;
ALTER TABLE flight_gates VALIDATE CONSTRAINT flight_gates_type_valid;
ALTER TABLE flight_prices VALIDATE CONSTRAINT flight_prices_class_valid;
ALTER TABLE passengers VALIDATE CONSTRAINT passengers_first_name_not_blank;
ALTER TABLE passengers VALIDATE CONSTRAINT passengers_last_name_not_blank;
ALTER TABLE passengers VALIDATE CONSTRAINT passengers_passport_not_blank;
ALTER TABLE bookings VALIDATE CONSTRAINT bookings_code_not_blank;
ALTER TABLE bookings VALIDATE CONSTRAINT bookings_status_valid;
ALTER TABLE tickets VALIDATE CONSTRAINT tickets_ticket_number_not_blank;
ALTER TABLE tickets VALIDATE CONSTRAINT tickets_status_valid;

DO $$
DECLARE
    price_att SMALLINT;
    flight_att SMALLINT;
BEGIN
    SELECT attnum INTO price_att FROM pg_attribute
      WHERE attrelid = 'flight_prices'::regclass AND attname = 'price_id' AND NOT attisdropped;
    SELECT attnum INTO flight_att FROM pg_attribute
      WHERE attrelid = 'flight_prices'::regclass AND attname = 'flight_id' AND NOT attisdropped;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'flight_prices'::regclass
          AND contype IN ('u', 'p')
          AND conkey = ARRAY[price_att, flight_att]::SMALLINT[]
    ) THEN
        ALTER TABLE flight_prices
            ADD CONSTRAINT flight_prices_price_flight_unique UNIQUE (price_id, flight_id);
    END IF;
END;
$$;

DO $$
DECLARE
    price_att SMALLINT;
    flight_att SMALLINT;
BEGIN
    SELECT attnum INTO price_att FROM pg_attribute
      WHERE attrelid = 'tickets'::regclass AND attname = 'price_id' AND NOT attisdropped;
    SELECT attnum INTO flight_att FROM pg_attribute
      WHERE attrelid = 'tickets'::regclass AND attname = 'flight_id' AND NOT attisdropped;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'tickets'::regclass
          AND contype = 'f'
          AND conkey = ARRAY[price_att, flight_att]::SMALLINT[]
    ) THEN
        ALTER TABLE tickets
            ADD CONSTRAINT tickets_price_flight_fk
            FOREIGN KEY (price_id, flight_id)
            REFERENCES flight_prices (price_id, flight_id)
            ON DELETE RESTRICT ON UPDATE NO ACTION NOT VALID;
    END IF;
END;
$$;

DO $$
DECLARE
    flight_att SMALLINT;
    seat_att SMALLINT;
    unique_name TEXT;
BEGIN
    SELECT attnum INTO flight_att FROM pg_attribute
      WHERE attrelid = 'tickets'::regclass AND attname = 'flight_id' AND NOT attisdropped;
    SELECT attnum INTO seat_att FROM pg_attribute
      WHERE attrelid = 'tickets'::regclass AND attname = 'seat_id' AND NOT attisdropped;

    FOR unique_name IN
        SELECT conname FROM pg_constraint
        WHERE conrelid = 'tickets'::regclass
          AND contype = 'u'
          AND conkey = ARRAY[flight_att, seat_att]::SMALLINT[]
    LOOP
        EXECUTE format('ALTER TABLE tickets DROP CONSTRAINT %I', unique_name);
    END LOOP;
END;
$$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM tickets
        WHERE status = 'ISSUED'
        GROUP BY flight_id, seat_id
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION
            'Cannot create active-seat uniqueness: duplicate ISSUED tickets exist for the same flight and seat.';
    END IF;
END;
$$;

CREATE UNIQUE INDEX IF NOT EXISTS tickets_one_issued_seat_per_flight
    ON tickets (flight_id, seat_id)
    WHERE status = 'ISSUED';

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM flight_prices a
        JOIN flight_prices b
          ON a.flight_id = b.flight_id
         AND a.seat_class = b.seat_class
         AND a.price_id < b.price_id
         AND daterange(a.valid_from, a.valid_to, '[]') &&
             daterange(b.valid_from, b.valid_to, '[]')
    ) THEN
        RAISE EXCEPTION
            'Cannot add tariff-period exclusion: overlapping valid_from/valid_to periods already exist for the same flight and seat_class.';
    END IF;
END;
$$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'flight_prices'::regclass
          AND conname = 'flight_prices_no_overlapping_periods'
    ) THEN
        ALTER TABLE flight_prices
            ADD CONSTRAINT flight_prices_no_overlapping_periods
            EXCLUDE USING gist (
                flight_id WITH =,
                seat_class WITH =,
                daterange(valid_from, valid_to, '[]') WITH &&
            );
    END IF;
END;
$$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'tickets'::regclass
          AND conname = 'tickets_price_flight_fk'
          AND NOT convalidated
    ) THEN
        ALTER TABLE tickets VALIDATE CONSTRAINT tickets_price_flight_fk;
    END IF;
END;
$$;

ALTER TABLE public.bookings
    ALTER COLUMN booking_date SET DEFAULT CURRENT_TIMESTAMP;

COMMENT ON COLUMN airports.timezone_name IS
    'IANA time-zone name used when displaying local airport times.';
COMMENT ON COLUMN bookings.status IS
    'Booking lifecycle state: CONFIRMED or CANCELLED.';
COMMENT ON COLUMN tickets.status IS
    'Ticket lifecycle state: ISSUED or CANCELLED.';
COMMENT ON COLUMN tickets.price IS
    'Price actually charged at issue time; retained as a historical snapshot.';
COMMENT ON COLUMN flight_prices.valid_from IS
    'First calendar date on which the tariff may be sold (inclusive).';
COMMENT ON COLUMN flight_prices.valid_to IS
    'Last calendar date on which the tariff may be sold (inclusive).';

COMMIT;
