SELECT
    f.flight_id,
    f.flight_number,
    dep.iata_code AS departure_iata,
    dep.city AS departure_city,
    arr.iata_code AS arrival_iata,
    arr.city AS arrival_city,
    f.departure_time,
    ac.model AS aircraft_model,
    ac_capacity.total_seats
FROM public.flights AS f
JOIN public.airports AS dep ON dep.airport_id = f.departure_airport_id
JOIN public.airports AS arr ON arr.airport_id = f.arrival_airport_id
JOIN public.aircrafts AS ac ON ac.aircraft_id = f.aircraft_id
LEFT JOIN LATERAL (
    SELECT COUNT(*)::BIGINT AS total_seats
    FROM public.aircraft_seats AS s
    WHERE s.aircraft_id = f.aircraft_id
) AS ac_capacity ON TRUE
WHERE f.departure_time >= CURRENT_TIMESTAMP
  AND f.departure_time < CURRENT_TIMESTAMP + INTERVAL '30 days'
  AND NOT EXISTS (
      SELECT 1
      FROM public.tickets AS t
      JOIN public.bookings AS b ON b.booking_id = t.booking_id
      WHERE t.flight_id = f.flight_id
        AND t.status = 'ISSUED'
        AND b.status = 'CONFIRMED'
  )
ORDER BY f.departure_time;
