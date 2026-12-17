\set ON_ERROR_STOP on
BEGIN;
\ir 001_views.sql
\ir 002_materialized_views.sql
COMMIT;
