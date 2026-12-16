BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE TABLE airports (
    airport_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    iata_code VARCHAR(3) NOT NULL,
    name VARCHAR(100) NOT NULL,
    city VARCHAR(100) NOT NULL,
    timezone_name VARCHAR(64) NOT NULL DEFAULT 'UTC',
    CONSTRAINT airports_iata_code_unique UNIQUE (iata_code),
    CONSTRAINT airports_iata_code_format CHECK (iata_code ~ '^[A-Z]{3}$'),
    CONSTRAINT airports_name_not_blank CHECK (name ~ '[^[:space:]]'),
    CONSTRAINT airports_city_not_blank CHECK (city ~ '[^[:space:]]'),
    CONSTRAINT airports_timezone_not_blank CHECK (timezone_name ~ '[^[:space:]]')
);

CREATE TABLE gates (
    gate_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    airport_id BIGINT NOT NULL,
    gate_number VARCHAR(10) NOT NULL,
    CONSTRAINT gates_airport_fk
        FOREIGN KEY (airport_id) REFERENCES airports (airport_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT gates_airport_gate_number_unique UNIQUE (airport_id, gate_number),
    CONSTRAINT gates_gate_number_not_blank CHECK (gate_number ~ '[^[:space:]]')
);

CREATE TABLE aircrafts (
    aircraft_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    model VARCHAR(100) NOT NULL,
    total_seats INTEGER NOT NULL,
    CONSTRAINT aircrafts_total_seats_positive CHECK (total_seats > 0),
    CONSTRAINT aircrafts_model_not_blank CHECK (model ~ '[^[:space:]]')
);

CREATE TABLE aircraft_seats (
    seat_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    aircraft_id BIGINT NOT NULL,
    seat_number VARCHAR(5) NOT NULL,
    seat_class VARCHAR(20) NOT NULL,
    CONSTRAINT aircraft_seats_aircraft_fk
        FOREIGN KEY (aircraft_id) REFERENCES aircrafts (aircraft_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT aircraft_seats_aircraft_seat_number_unique UNIQUE (aircraft_id, seat_number),
    CONSTRAINT aircraft_seats_seat_number_not_blank CHECK (seat_number ~ '[^[:space:]]'),
    CONSTRAINT aircraft_seats_class_valid
        CHECK (seat_class IN ('ECONOMY', 'BUSINESS', 'FIRST'))
);

CREATE TABLE flights (
    flight_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    flight_number VARCHAR(10) NOT NULL,
    aircraft_id BIGINT NOT NULL,
    departure_airport_id BIGINT NOT NULL,
    arrival_airport_id BIGINT NOT NULL,
    departure_time TIMESTAMPTZ NOT NULL,
    arrival_time TIMESTAMPTZ NOT NULL,
    CONSTRAINT flights_aircraft_fk
        FOREIGN KEY (aircraft_id) REFERENCES aircrafts (aircraft_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT flights_departure_airport_fk
        FOREIGN KEY (departure_airport_id) REFERENCES airports (airport_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT flights_arrival_airport_fk
        FOREIGN KEY (arrival_airport_id) REFERENCES airports (airport_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT flights_number_departure_unique UNIQUE (flight_number, departure_time),
    CONSTRAINT flights_airports_different CHECK (departure_airport_id <> arrival_airport_id),
    CONSTRAINT flights_arrival_after_departure CHECK (arrival_time > departure_time)
);

CREATE TABLE flight_gates (
    flight_gate_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    flight_id BIGINT NOT NULL,
    gate_id BIGINT NOT NULL,
    gate_type VARCHAR(20) NOT NULL,
    CONSTRAINT flight_gates_flight_fk
        FOREIGN KEY (flight_id) REFERENCES flights (flight_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT flight_gates_gate_fk
        FOREIGN KEY (gate_id) REFERENCES gates (gate_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT flight_gates_flight_type_unique UNIQUE (flight_id, gate_type),
    CONSTRAINT flight_gates_type_valid CHECK (gate_type IN ('DEPARTURE', 'ARRIVAL'))
);

CREATE TABLE flight_prices (
    price_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    flight_id BIGINT NOT NULL,
    seat_class VARCHAR(20) NOT NULL,
    price NUMERIC(10, 2) NOT NULL,
    valid_from DATE NOT NULL,
    valid_to DATE NOT NULL,
    CONSTRAINT flight_prices_flight_fk
        FOREIGN KEY (flight_id) REFERENCES flights (flight_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT flight_prices_price_flight_unique UNIQUE (price_id, flight_id),
    CONSTRAINT flight_prices_price_positive CHECK (price > 0),
    CONSTRAINT flight_prices_class_valid CHECK (seat_class IN ('ECONOMY', 'BUSINESS', 'FIRST')),
    CONSTRAINT flight_prices_period_valid CHECK (valid_to >= valid_from),
    CONSTRAINT flight_prices_no_overlapping_periods
        EXCLUDE USING gist (
            flight_id WITH =,
            seat_class WITH =,
            daterange(valid_from, valid_to, '[]') WITH &&
        )
);

CREATE TABLE passengers (
    passenger_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    passport_number VARCHAR(20) NOT NULL,
    CONSTRAINT passengers_passport_number_unique UNIQUE (passport_number),
    CONSTRAINT passengers_first_name_not_blank CHECK (first_name ~ '[^[:space:]]'),
    CONSTRAINT passengers_last_name_not_blank CHECK (last_name ~ '[^[:space:]]'),
    CONSTRAINT passengers_passport_not_blank CHECK (passport_number ~ '[^[:space:]]')
);

CREATE TABLE bookings (
    booking_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    passenger_id BIGINT NOT NULL,
    booking_code VARCHAR(16) NOT NULL,
    booking_date TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'CONFIRMED',
    CONSTRAINT bookings_passenger_fk
        FOREIGN KEY (passenger_id) REFERENCES passengers (passenger_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT bookings_code_unique UNIQUE (booking_code),
    CONSTRAINT bookings_code_not_blank CHECK (booking_code ~ '[^[:space:]]'),
    CONSTRAINT bookings_status_valid CHECK (status IN ('CONFIRMED', 'CANCELLED'))
);

CREATE TABLE tickets (
    ticket_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id BIGINT NOT NULL,
    flight_id BIGINT NOT NULL,
    price_id BIGINT NOT NULL,
    seat_id BIGINT NOT NULL,
    ticket_number VARCHAR(20) NOT NULL,
    price NUMERIC(10, 2) NOT NULL,
    issued_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'ISSUED',
    CONSTRAINT tickets_booking_fk
        FOREIGN KEY (booking_id) REFERENCES bookings (booking_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT tickets_flight_fk
        FOREIGN KEY (flight_id) REFERENCES flights (flight_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT tickets_seat_fk
        FOREIGN KEY (seat_id) REFERENCES aircraft_seats (seat_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT tickets_price_flight_fk
        FOREIGN KEY (price_id, flight_id)
        REFERENCES flight_prices (price_id, flight_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT tickets_ticket_number_unique UNIQUE (ticket_number),
    CONSTRAINT tickets_price_positive CHECK (price > 0),
    CONSTRAINT tickets_ticket_number_not_blank CHECK (ticket_number ~ '[^[:space:]]'),
    CONSTRAINT tickets_status_valid CHECK (status IN ('ISSUED', 'CANCELLED'))
);

CREATE UNIQUE INDEX tickets_one_issued_seat_per_flight
    ON tickets (flight_id, seat_id)
    WHERE status = 'ISSUED';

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

\ir triggers/001_business_integrity.sql

COMMIT;
