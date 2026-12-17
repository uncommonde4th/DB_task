WITH route_sales AS (
    SELECT
        dep.iata_code AS departure_iata,
        dep.city AS departure_city,
        arr.iata_code AS arrival_iata,
        arr.city AS arrival_city,
        COUNT(t.ticket_id)::BIGINT AS issued_ticket_count,
        COUNT(DISTINCT b.booking_id)::BIGINT AS booking_count,
        SUM(t.price)::NUMERIC(14, 2) AS gross_revenue
    FROM public.tickets AS t
    JOIN public.bookings AS b ON b.booking_id = t.booking_id
    JOIN public.flights AS f ON f.flight_id = t.flight_id
    JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
    JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
    WHERE t.status = 'ISSUED'
      AND b.status = 'CONFIRMED'
      AND b.booking_date >= CURRENT_TIMESTAMP - INTERVAL '90 days'
    GROUP BY dep.iata_code, dep.city, arr.iata_code, arr.city
)
SELECT
    RANK() OVER (ORDER BY issued_ticket_count DESC, gross_revenue DESC) AS route_rank,
    departure_iata,
    departure_city,
    arrival_iata,
    arrival_city,
    issued_ticket_count,
    booking_count,
    gross_revenue
FROM route_sales
ORDER BY route_rank, departure_iata, arrival_iata;
