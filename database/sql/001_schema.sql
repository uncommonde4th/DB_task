BEGIN;

CREATE TABLE IF NOT EXISTS passengers (
    passenger_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    passport_number VARCHAR(20) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS bookings (
    booking_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    passenger_id BIGINT NOT NULL REFERENCES passengers(passenger_id) ON DELETE RESTRICT,
    booking_code VARCHAR(16) NOT NULL UNIQUE,
    booking_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS aircrafts (
    aircraft_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    model VARCHAR(100) NOT NULL,
    total_seats INTEGER NOT NULL CHECK (total_seats > 0)
);

CREATE TABLE IF NOT EXISTS aircraft_seats (
    seat_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    aircraft_id BIGINT NOT NULL REFERENCES aircrafts(aircraft_id) ON DELETE RESTRICT,
    seat_number VARCHAR(5) NOT NULL,
    seat_class VARCHAR(20) NOT NULL,
    UNIQUE (aircraft_id, seat_number),
    UNIQUE (seat_id, aircraft_id),
    CHECK (seat_class IN ('ECONOMY', 'BUSINESS', 'FIRST'))
);

CREATE TABLE IF NOT EXISTS airports (
    airport_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    iata_code CHAR(3) NOT NULL UNIQUE,
    name VARCHAR(100) NOT NULL,
    city VARCHAR(100) NOT NULL
);

CREATE TABLE IF NOT EXISTS gates (
    gate_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    airport_id BIGINT NOT NULL REFERENCES airports(airport_id) ON DELETE RESTRICT,
    gate_number VARCHAR(10) NOT NULL,
    UNIQUE (airport_id, gate_number),
    UNIQUE (gate_id, airport_id)
);

CREATE TABLE IF NOT EXISTS flights (
    flight_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    flight_number VARCHAR(10) NOT NULL,
    aircraft_id BIGINT NOT NULL REFERENCES aircrafts(aircraft_id) ON DELETE RESTRICT,
    departure_airport_id BIGINT NOT NULL REFERENCES airports(airport_id) ON DELETE RESTRICT,
    arrival_airport_id BIGINT NOT NULL REFERENCES airports(airport_id) ON DELETE RESTRICT,
    departure_time TIMESTAMP NOT NULL,
    arrival_time TIMESTAMP NOT NULL,
    UNIQUE (flight_number, departure_time),
    UNIQUE (flight_id, aircraft_id),
    CHECK (departure_airport_id <> arrival_airport_id),
    CHECK (arrival_time > departure_time)
);

CREATE TABLE IF NOT EXISTS flight_gates (
    flight_gate_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    flight_id BIGINT NOT NULL REFERENCES flights(flight_id) ON DELETE CASCADE,
    gate_id BIGINT NOT NULL REFERENCES gates(gate_id) ON DELETE RESTRICT,
    gate_type VARCHAR(20) NOT NULL,
    UNIQUE (flight_id, gate_type),
    CHECK (gate_type IN ('DEPARTURE', 'ARRIVAL'))
);

CREATE TABLE IF NOT EXISTS flight_prices (
    price_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    flight_id BIGINT NOT NULL REFERENCES flights(flight_id) ON DELETE CASCADE,
    seat_class VARCHAR(20) NOT NULL,
    price NUMERIC(10, 2) NOT NULL CHECK (price > 0),
    valid_from DATE NOT NULL,
    valid_to DATE NOT NULL,
    UNIQUE (price_id, flight_id),
    CHECK (seat_class IN ('ECONOMY', 'BUSINESS', 'FIRST')),
    CHECK (valid_to >= valid_from)
);

CREATE TABLE IF NOT EXISTS tickets (
    ticket_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    booking_id BIGINT NOT NULL REFERENCES bookings(booking_id) ON DELETE RESTRICT,
    flight_id BIGINT NOT NULL REFERENCES flights(flight_id) ON DELETE RESTRICT,
    price_id BIGINT NOT NULL,
    seat_id BIGINT NOT NULL REFERENCES aircraft_seats(seat_id) ON DELETE RESTRICT,
    ticket_number VARCHAR(20) NOT NULL UNIQUE,
    price NUMERIC(10, 2) NOT NULL CHECK (price > 0),
    issued_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (price_id, flight_id)
        REFERENCES flight_prices(price_id, flight_id) ON DELETE RESTRICT,
    UNIQUE (flight_id, seat_id)
);

COMMIT;
