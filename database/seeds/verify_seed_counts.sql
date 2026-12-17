\echo '=== SkyRoute seeded data overview ==='

SELECT
    'demo' AS dataset,
    (SELECT COUNT(*) FROM public.flights WHERE flight_number LIKE 'SD%') AS flights,
    (SELECT COUNT(*) FROM public.passengers WHERE passport_number LIKE 'SDP%') AS passengers,
    (SELECT COUNT(*) FROM public.bookings WHERE booking_code LIKE 'SD-B-%') AS bookings,
    (SELECT COUNT(*) FROM public.tickets WHERE ticket_number LIKE 'SD-T-%') AS tickets,
    (SELECT COUNT(*) FROM public.tickets WHERE ticket_number LIKE 'SD-T-%' AND status = 'ISSUED') AS issued_tickets
UNION ALL
SELECT
    'performance',
    (SELECT COUNT(*) FROM public.flights WHERE flight_number LIKE 'PF%'),
    (SELECT COUNT(*) FROM public.passengers WHERE passport_number LIKE 'PFP%'),
    (SELECT COUNT(*) FROM public.bookings WHERE booking_code LIKE 'PF-B-%'),
    (SELECT COUNT(*) FROM public.tickets WHERE ticket_number LIKE 'PF-T-%'),
    (SELECT COUNT(*) FROM public.tickets WHERE ticket_number LIKE 'PF-T-%' AND status = 'ISSUED');

SELECT
    COUNT(*) AS performance_core_operational_rows
FROM (
    SELECT flight_id AS id FROM public.flights WHERE flight_number LIKE 'PF%'
    UNION ALL
    SELECT passenger_id FROM public.passengers WHERE passport_number LIKE 'PFP%'
    UNION ALL
    SELECT booking_id FROM public.bookings WHERE booking_code LIKE 'PF-B-%'
    UNION ALL
    SELECT ticket_id FROM public.tickets WHERE ticket_number LIKE 'PF-T-%'
) AS performance_rows;
