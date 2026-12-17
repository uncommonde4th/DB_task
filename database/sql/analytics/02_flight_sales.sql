SELECT
    flight_id,
    flight_number,
    departure_iata,
    arrival_iata,
    departure_time,
    total_seats,
    issued_ticket_count,
    cancelled_ticket_count,
    gross_revenue,
    occupancy_percent
FROM public.v_flight_sales_summary
WHERE issued_ticket_count > 0
ORDER BY gross_revenue DESC, departure_time;
