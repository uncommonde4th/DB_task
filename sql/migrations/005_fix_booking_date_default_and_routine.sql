\set ON_ERROR_STOP on
BEGIN;

ALTER TABLE public.bookings
    ALTER COLUMN booking_date SET DEFAULT CURRENT_TIMESTAMP;

\ir ../routines/001_booking_routines.sql

COMMIT;
