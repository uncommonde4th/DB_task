DELETE FROM public.tickets
WHERE booking_id IN (
    SELECT booking_id
    FROM public.bookings
    WHERE booking_code IN ('CC-BOOK-A', 'CC-BOOK-B')
);

DELETE FROM public.bookings
WHERE booking_code IN ('CC-BOOK-A', 'CC-BOOK-B');
