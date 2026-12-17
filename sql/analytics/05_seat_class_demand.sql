WITH class_sales AS (
    SELECT
        f.departure_airport_id,
        f.arrival_airport_id,
        dep.iata_code AS departure_iata,
        arr.iata_code AS arrival_iata,
        s.seat_class,
        COUNT(t.ticket_id)::BIGINT AS sold_tickets,
        SUM(t.price)::NUMERIC(14, 2) AS gross_revenue
    FROM public.tickets AS t
    JOIN public.bookings AS b ON b.booking_id = t.booking_id
    JOIN public.flights AS f ON f.flight_id = t.flight_id
    JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
    JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
    JOIN public.aircraft_seats AS s ON s.seat_id = t.seat_id
    WHERE t.status = 'ISSUED'
      AND b.status = 'CONFIRMED'
    GROUP BY
        f.departure_airport_id, f.arrival_airport_id,
        dep.iata_code, arr.iata_code, s.seat_class
),
class_metrics AS (
    SELECT
        *,
        SUM(sold_tickets) OVER (
            PARTITION BY departure_airport_id, arrival_airport_id
        ) AS route_ticket_total,
        RANK() OVER (
            PARTITION BY departure_airport_id, arrival_airport_id
            ORDER BY sold_tickets DESC, gross_revenue DESC
        ) AS class_demand_rank
    FROM class_sales
)
SELECT
    departure_iata,
    arrival_iata,
    seat_class,
    sold_tickets,
    route_ticket_total,
    ROUND(100.0 * sold_tickets / NULLIF(route_ticket_total, 0), 2) AS demand_share_percent,
    gross_revenue,
    class_demand_rank
FROM class_metrics
ORDER BY departure_iata, arrival_iata, class_demand_rank, seat_class;
