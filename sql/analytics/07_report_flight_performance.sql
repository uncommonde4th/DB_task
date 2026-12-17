WITH aircraft_capacity AS (
    SELECT aircraft_id, COUNT(*)::BIGINT AS seat_capacity
    FROM public.aircraft_seats
    GROUP BY aircraft_id
),
flight_sales AS (
    SELECT
        t.flight_id,
        COUNT(*) FILTER (
            WHERE t.status = 'ISSUED' AND b.status = 'CONFIRMED'
        )::BIGINT AS sold_tickets,
        SUM(t.price) FILTER (
            WHERE t.status = 'ISSUED' AND b.status = 'CONFIRMED'
        )::NUMERIC(14, 2) AS gross_revenue,
        COUNT(*) FILTER (WHERE t.status = 'CANCELLED')::BIGINT AS cancelled_tickets
    FROM public.tickets AS t
    JOIN public.bookings AS b ON b.booking_id = t.booking_id
    GROUP BY t.flight_id
),
flight_metrics AS (
    SELECT
        f.flight_id,
        f.flight_number,
        f.departure_time,
        dep.iata_code AS departure_iata,
        arr.iata_code AS arrival_iata,
        ac.model AS aircraft_model,
        COALESCE(cap.seat_capacity, 0) AS seat_capacity,
        COALESCE(fs.sold_tickets, 0) AS sold_tickets,
        COALESCE(fs.cancelled_tickets, 0) AS cancelled_tickets,
        COALESCE(fs.gross_revenue, 0)::NUMERIC(14, 2) AS gross_revenue,
        ROUND(
            100.0 * COALESCE(fs.sold_tickets, 0) / NULLIF(cap.seat_capacity, 0),
            2
        ) AS occupancy_percent
    FROM public.flights AS f
    JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
    JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
    JOIN public.aircrafts AS ac ON ac.aircraft_id = f.aircraft_id
    LEFT JOIN aircraft_capacity AS cap ON cap.aircraft_id = f.aircraft_id
    LEFT JOIN flight_sales AS fs ON fs.flight_id = f.flight_id
),
ranked_flights AS (
    SELECT
        *,
        RANK() OVER (
            PARTITION BY departure_iata, arrival_iata
            ORDER BY gross_revenue DESC, occupancy_percent DESC NULLS LAST
        ) AS route_revenue_rank,
        ROW_NUMBER() OVER (
            ORDER BY gross_revenue DESC, sold_tickets DESC, flight_id
        ) AS overall_row_number
    FROM flight_metrics
)
SELECT
    overall_row_number,
    route_revenue_rank,
    flight_number,
    departure_iata,
    arrival_iata,
    departure_time,
    aircraft_model,
    seat_capacity,
    sold_tickets,
    cancelled_tickets,
    occupancy_percent,
    gross_revenue
FROM ranked_flights
ORDER BY gross_revenue DESC, sold_tickets DESC, flight_number;
