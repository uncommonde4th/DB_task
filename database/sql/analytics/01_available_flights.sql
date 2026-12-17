WITH params AS (
    SELECT
        'SVO'::VARCHAR(3) AS departure_iata,
        'LED'::VARCHAR(3) AS arrival_iata,
        (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE AS date_from,
        ((CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE + 7) AS date_to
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
      AND (f.departure_time AT TIME ZONE dep.timezone_name)::DATE BETWEEN p.date_from AND p.date_to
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
        WHERE s.seat_class = 'ECONOMY' AND t.ticket_id IS NULL
    ) AS available_economy_seats,
    COUNT(s.seat_id) FILTER (
        WHERE s.seat_class = 'BUSINESS' AND t.ticket_id IS NULL
    ) AS available_business_seats,
    COUNT(s.seat_id) FILTER (
        WHERE s.seat_class = 'FIRST' AND t.ticket_id IS NULL
    ) AS available_first_seats,
    COUNT(s.seat_id) FILTER (WHERE t.ticket_id IS NULL) AS total_available_seats,
    dep_gate.gate_number AS departure_gate
FROM matching_flights AS mf
JOIN public.aircraft_seats AS s ON s.aircraft_id = mf.aircraft_id
LEFT JOIN public.tickets AS t
  ON t.flight_id = mf.flight_id
 AND t.seat_id = s.seat_id
 AND t.status = 'ISSUED'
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
HAVING COUNT(s.seat_id) FILTER (WHERE t.ticket_id IS NULL) > 0
ORDER BY mf.departure_time;