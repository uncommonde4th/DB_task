\timing on

ANALYZE public.airports;
ANALYZE public.aircrafts;
ANALYZE public.aircraft_seats;
ANALYZE public.flights;
ANALYZE public.bookings;
ANALYZE public.tickets;

\echo '============================================================'
\echo 'BASELINE 1/3: route + local departure date + available seats'
\echo 'Expected performance fixture route: JFK -> LHR'
\echo '============================================================'
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
WITH params AS (
    SELECT
        'JFK'::VARCHAR(3) AS departure_iata,
        'LHR'::VARCHAR(3) AS arrival_iata
),
matching_flights AS (
    SELECT
        f.flight_id,
        f.flight_number,
        f.departure_time,
        f.arrival_time,
        dep.timezone_name AS departure_timezone,
        dep.city AS departure_city,
        arr.city AS arrival_city,
        dep.iata_code AS departure_iata,
        arr.iata_code AS arrival_iata,
        f.aircraft_id
    FROM public.flights AS f
    JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
    JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
    CROSS JOIN params AS p
    WHERE dep.iata_code = p.departure_iata
      AND arr.iata_code = p.arrival_iata
      AND f.departure_time >= (
          (((CURRENT_TIMESTAMP AT TIME ZONE dep.timezone_name)::DATE + 2)::TIMESTAMP)
          AT TIME ZONE dep.timezone_name
      )
      AND f.departure_time < (
          (((CURRENT_TIMESTAMP AT TIME ZONE dep.timezone_name)::DATE + 3)::TIMESTAMP)
          AT TIME ZONE dep.timezone_name
      )
)
SELECT
    mf.flight_id,
    mf.flight_number,
    mf.departure_iata,
    mf.departure_city,
    mf.arrival_iata,
    mf.arrival_city,
    mf.departure_time,
    mf.arrival_time,
    COUNT(s.seat_id) FILTER (
        WHERE s.seat_class = 'ECONOMY' AND sold.ticket_id IS NULL
    ) AS available_economy_seats,
    COUNT(s.seat_id) FILTER (
        WHERE s.seat_class = 'BUSINESS' AND sold.ticket_id IS NULL
    ) AS available_business_seats,
    COUNT(s.seat_id) FILTER (
        WHERE s.seat_class = 'FIRST' AND sold.ticket_id IS NULL
    ) AS available_first_seats,
    COUNT(s.seat_id) FILTER (WHERE sold.ticket_id IS NULL) AS total_available_seats,
    dep_gate.gate_number AS departure_gate
FROM matching_flights AS mf
JOIN public.aircraft_seats AS s ON s.aircraft_id = mf.aircraft_id
LEFT JOIN LATERAL (
    SELECT t.ticket_id
    FROM public.tickets AS t
    WHERE t.flight_id = mf.flight_id
      AND t.seat_id = s.seat_id
      AND t.status = 'ISSUED'
    LIMIT 1
) AS sold ON TRUE
LEFT JOIN LATERAL (
    SELECT g.gate_number
    FROM public.flight_gates AS fg
    JOIN public.gates AS g ON g.gate_id = fg.gate_id
    WHERE fg.flight_id = mf.flight_id
      AND fg.gate_type = 'DEPARTURE'
) AS dep_gate ON TRUE
GROUP BY
    mf.flight_id, mf.flight_number, mf.departure_iata, mf.departure_city,
    mf.arrival_iata, mf.arrival_city, mf.departure_time, mf.arrival_time,
    dep_gate.gate_number
HAVING COUNT(s.seat_id) FILTER (WHERE sold.ticket_id IS NULL) > 0
ORDER BY mf.departure_time;

\echo '============================================================'
\echo 'BASELINE 2/3: complex daily sales dynamics report (last 30 days; 1-year seed history)'
\echo '============================================================'
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
WITH params AS (
    SELECT (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE AS local_today
),
calendar AS (
    SELECT generate_series(
        (p.local_today - 29)::TIMESTAMP,
        p.local_today::TIMESTAMP,
        INTERVAL '1 day'
    )::DATE AS sales_date
    FROM params AS p
),
daily_sales AS (
    SELECT
        (b.booking_date AT TIME ZONE 'Europe/Moscow')::DATE AS sales_date,
        COUNT(DISTINCT b.booking_id)::BIGINT AS booking_count,
        COUNT(t.ticket_id)::BIGINT AS issued_ticket_count,
        SUM(t.price)::NUMERIC(14, 2) AS gross_revenue
    FROM public.bookings AS b
    JOIN public.tickets AS t ON t.booking_id = b.booking_id
    WHERE b.status = 'CONFIRMED'
      AND t.status = 'ISSUED'
      AND b.booking_date >= (
          ((CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE - 29)::TIMESTAMP
          AT TIME ZONE 'Europe/Moscow'
      )
      AND b.booking_date < (
          ((CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE + 1)::TIMESTAMP
          AT TIME ZONE 'Europe/Moscow'
      )
    GROUP BY (b.booking_date AT TIME ZONE 'Europe/Moscow')::DATE
),
filled_days AS (
    SELECT
        c.sales_date,
        COALESCE(ds.booking_count, 0)::BIGINT AS booking_count,
        COALESCE(ds.issued_ticket_count, 0)::BIGINT AS issued_ticket_count,
        COALESCE(ds.gross_revenue, 0)::NUMERIC(14, 2) AS gross_revenue
    FROM calendar AS c
    LEFT JOIN daily_sales AS ds ON ds.sales_date = c.sales_date
),
window_metrics AS (
    SELECT
        *,
        LAG(gross_revenue) OVER (ORDER BY sales_date) AS previous_day_revenue,
        SUM(gross_revenue) OVER (
            ORDER BY sales_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )::NUMERIC(14, 2) AS rolling_7_day_revenue,
        SUM(issued_ticket_count) OVER (
            ORDER BY sales_date
            ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
        )::BIGINT AS rolling_7_day_tickets
    FROM filled_days
)
SELECT
    sales_date,
    booking_count,
    issued_ticket_count,
    gross_revenue,
    previous_day_revenue,
    CASE
        WHEN previous_day_revenue IS NULL OR previous_day_revenue = 0 THEN NULL
        ELSE ROUND(
            100.0 * (gross_revenue - previous_day_revenue)
            / previous_day_revenue,
            2
        )
    END AS revenue_change_percent,
    rolling_7_day_revenue,
    rolling_7_day_tickets
FROM window_metrics
ORDER BY sales_date;

\echo '============================================================'
\echo 'BASELINE 3/3: complex flight commercial performance report'
\echo '============================================================'
EXPLAIN (ANALYZE, BUFFERS, VERBOSE)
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
