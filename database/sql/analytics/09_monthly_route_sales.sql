SELECT
    sales_month,
    departure_iata,
    departure_city,
    arrival_iata,
    arrival_city,
    seat_class,
    booking_count,
    ticket_count,
    gross_revenue,
    average_ticket_price
FROM public.mv_monthly_route_sales
ORDER BY sales_month DESC, gross_revenue DESC, departure_iata, arrival_iata;
