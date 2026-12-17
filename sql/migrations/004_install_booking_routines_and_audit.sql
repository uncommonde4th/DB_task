\set ON_ERROR_STOP on
BEGIN;
\ir ../triggers/002_audit.sql
\ir ../routines/001_booking_routines.sql
COMMIT;
