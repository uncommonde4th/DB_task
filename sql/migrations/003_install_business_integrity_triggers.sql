\set ON_ERROR_STOP on
BEGIN;
\ir ../triggers/001_business_integrity.sql
COMMIT;
