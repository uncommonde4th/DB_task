CREATE OR REPLACE VIEW public.v_flight_sales_summary AS
WITH aircraft_capacity AS (
    SELECT
        s.aircraft_id,
        COUNT(*)::BIGINT AS total_seats
    FROM public.aircraft_seats AS s
    GROUP BY s.aircraft_id
),
flight_sales AS (
    SELECT
        t.flight_id,
        COUNT(*) FILTER (
            WHERE t.status = 'ISSUED' AND b.status = 'CONFIRMED'
        )::BIGINT AS issued_ticket_count,
        COUNT(*) FILTER (WHERE t.status = 'CANCELLED')::BIGINT AS cancelled_ticket_count,
        COALESCE(
            SUM(t.price) FILTER (
                WHERE t.status = 'ISSUED' AND b.status = 'CONFIRMED'
            ),
            0
        )::NUMERIC(14, 2) AS gross_revenue
    FROM public.tickets AS t
    JOIN public.bookings AS b ON b.booking_id = t.booking_id
    GROUP BY t.flight_id
)
SELECT
    f.flight_id,
    f.flight_number,
    f.departure_time,
    f.arrival_time,
    dep.airport_id AS departure_airport_id,
    dep.iata_code AS departure_iata,
    dep.city AS departure_city,
    arr.airport_id AS arrival_airport_id,
    arr.iata_code AS arrival_iata,
    arr.city AS arrival_city,
    ac.aircraft_id,
    ac.model AS aircraft_model,
    COALESCE(cap.total_seats, 0)::BIGINT AS total_seats,
    COALESCE(fs.issued_ticket_count, 0)::BIGINT AS issued_ticket_count,
    COALESCE(fs.cancelled_ticket_count, 0)::BIGINT AS cancelled_ticket_count,
    COALESCE(fs.gross_revenue, 0)::NUMERIC(14, 2) AS gross_revenue,
    ROUND(
        100.0 * COALESCE(fs.issued_ticket_count, 0)
        / NULLIF(cap.total_seats, 0),
        2
    ) AS occupancy_percent
FROM public.flights AS f
JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
JOIN public.aircrafts AS ac ON ac.aircraft_id = f.aircraft_id
LEFT JOIN aircraft_capacity AS cap ON cap.aircraft_id = f.aircraft_id
LEFT JOIN flight_sales AS fs ON fs.flight_id = f.flight_id;

COMMENT ON VIEW public.v_flight_sales_summary IS
    'One row per flight with seat capacity, issued/cancelled ticket counts, gross revenue and occupancy.';


CREATE OR REPLACE VIEW public.v_confirmed_booking_details AS
SELECT
    b.booking_id,
    b.booking_code,
    b.booking_date,
    b.status AS booking_status,
    p.passenger_id,
    p.first_name,
    p.last_name,
    t.ticket_id,
    t.ticket_number,
    t.status AS ticket_status,
    t.price AS paid_price,
    t.issued_at,
    f.flight_id,
    f.flight_number,
    f.departure_time,
    f.arrival_time,
    dep.iata_code AS departure_iata,
    dep.city AS departure_city,
    arr.iata_code AS arrival_iata,
    arr.city AS arrival_city,
    s.seat_number,
    s.seat_class
FROM public.bookings AS b
JOIN public.passengers AS p ON p.passenger_id = b.passenger_id
JOIN public.tickets AS t ON t.booking_id = b.booking_id
JOIN public.flights AS f ON f.flight_id = t.flight_id
JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
JOIN public.aircraft_seats AS s ON s.seat_id = t.seat_id
WHERE b.status = 'CONFIRMED'
  AND t.status = 'ISSUED';

COMMENT ON VIEW public.v_confirmed_booking_details IS
    'One row per currently issued ticket belonging to a confirmed booking; passport data is intentionally excluded.';
