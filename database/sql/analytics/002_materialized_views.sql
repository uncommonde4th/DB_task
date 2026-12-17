CREATE MATERIALIZED VIEW IF NOT EXISTS public.mv_monthly_route_sales AS
SELECT
    DATE_TRUNC('month', b.booking_date AT TIME ZONE 'Europe/Moscow')::DATE AS sales_month,
    f.departure_airport_id,
    dep.iata_code AS departure_iata,
    dep.city AS departure_city,
    f.arrival_airport_id,
    arr.iata_code AS arrival_iata,
    arr.city AS arrival_city,
    s.seat_class,
    COUNT(DISTINCT b.booking_id)::BIGINT AS booking_count,
    COUNT(t.ticket_id)::BIGINT AS ticket_count,
    SUM(t.price)::NUMERIC(14, 2) AS gross_revenue,
    ROUND(AVG(t.price), 2)::NUMERIC(14, 2) AS average_ticket_price
FROM public.bookings AS b
JOIN public.tickets AS t ON t.booking_id = b.booking_id
JOIN public.flights AS f ON f.flight_id = t.flight_id
JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
JOIN public.aircraft_seats AS s ON s.seat_id = t.seat_id
WHERE b.status = 'CONFIRMED'
  AND t.status = 'ISSUED'
GROUP BY
    DATE_TRUNC('month', b.booking_date AT TIME ZONE 'Europe/Moscow')::DATE,
    f.departure_airport_id,
    dep.iata_code,
    dep.city,
    f.arrival_airport_id,
    arr.iata_code,
    arr.city,
    s.seat_class
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS mv_monthly_route_sales_grain_uidx
    ON public.mv_monthly_route_sales (
        sales_month,
        departure_airport_id,
        arrival_airport_id,
        seat_class
    );

CREATE INDEX IF NOT EXISTS mv_monthly_route_sales_month_idx
    ON public.mv_monthly_route_sales (sales_month DESC);

CREATE OR REPLACE PROCEDURE public.skyroute_refresh_monthly_route_sales()
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW public.mv_monthly_route_sales;
END;
$$;

COMMENT ON MATERIALIZED VIEW public.mv_monthly_route_sales IS
    'Monthly gross ticket sales grouped by route and seat class, based on booking_date in Europe/Moscow.';
COMMENT ON PROCEDURE public.skyroute_refresh_monthly_route_sales() IS
    'Refreshes the monthly route sales materialized view. Run CALL as a standalone statement.';
