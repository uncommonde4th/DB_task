SELECT
    p.passenger_id,
    p.first_name,
    p.last_name,
    COUNT(DISTINCT b.booking_id)::BIGINT AS confirmed_booking_count,
    COUNT(t.ticket_id)::BIGINT AS issued_ticket_count,
    COALESCE(SUM(t.price), 0)::NUMERIC(14, 2) AS total_spent,
    MAX(b.booking_date) AS last_booking_date
FROM public.passengers AS p
JOIN public.bookings AS b ON b.passenger_id = p.passenger_id
LEFT JOIN public.tickets AS t
  ON t.booking_id = b.booking_id
 AND t.status = 'ISSUED'
WHERE b.status = 'CONFIRMED'
  AND EXISTS (
      SELECT 1
      FROM public.bookings AS bx
      WHERE bx.passenger_id = p.passenger_id
        AND bx.status = 'CONFIRMED'
  )
GROUP BY p.passenger_id, p.first_name, p.last_name
HAVING COUNT(t.ticket_id) > 0
ORDER BY total_spent DESC, issued_ticket_count DESC
LIMIT 100;
