\set ON_ERROR_STOP on
BEGIN;
\ir ../analytics/001_views.sql
\ir ../analytics/002_materialized_views.sql
COMMIT;
