CREATE INDEX IF NOT EXISTS flights_route_departure_time_idx
    ON public.flights (departure_airport_id, arrival_airport_id, departure_time);

CREATE INDEX IF NOT EXISTS bookings_confirmed_date_id_idx
    ON public.bookings (booking_date, booking_id)
    WHERE status = 'CONFIRMED';

CREATE INDEX IF NOT EXISTS tickets_issued_booking_cover_idx
    ON public.tickets (booking_id)
    INCLUDE (ticket_id, price)
    WHERE status = 'ISSUED';

ANALYZE public.flights;
ANALYZE public.bookings;
ANALYZE public.tickets;
