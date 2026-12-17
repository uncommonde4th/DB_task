BEGIN;

SELECT seat_id, seat_number, seat_class, price_id, price
FROM public.skyroute_get_available_seats(
    (SELECT flight_id
       FROM public.flights
      WHERE flight_number = 'CC901'
        AND departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03')
)
WHERE seat_id = (
    SELECT s.seat_id
      FROM public.aircraft_seats AS s
      JOIN public.flights AS f ON f.aircraft_id = s.aircraft_id
     WHERE f.flight_number = 'CC901'
       AND f.departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03'
       AND s.seat_number = '99A'
);

SELECT *
FROM public.skyroute_create_booking_with_tickets(
    (SELECT passenger_id
       FROM public.passengers
      WHERE passport_number = 'CC-TEST-PASSPORT'),
    'CC-BOOK-A',
    jsonb_build_array(
        jsonb_build_object(
            'flight_id', (SELECT flight_id
                            FROM public.flights
                           WHERE flight_number = 'CC901'
                             AND departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03'),
            'price_id', (SELECT fp.price_id
                           FROM public.flight_prices AS fp
                           JOIN public.flights AS f ON f.flight_id = fp.flight_id
                          WHERE f.flight_number = 'CC901'
                            AND f.departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03'
                            AND fp.seat_class = 'ECONOMY'
                            AND (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Moscow')::DATE
                                BETWEEN fp.valid_from AND fp.valid_to),
            'seat_id', (SELECT s.seat_id
                          FROM public.aircraft_seats AS s
                          JOIN public.flights AS f ON f.aircraft_id = s.aircraft_id
                         WHERE f.flight_number = 'CC901'
                           AND f.departure_time = TIMESTAMPTZ '2099-01-01 10:00:00+03'
                           AND s.seat_number = '99A'),
            'ticket_number', 'CC-TICKET-A'
        )
    )
);

SELECT pg_sleep(30);

COMMIT;
