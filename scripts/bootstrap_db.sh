#!/bin/sh
set -eu

: "${POSTGRES_ADMIN_USER:?POSTGRES_ADMIN_USER is required}"
: "${POSTGRES_ADMIN_PASSWORD:?POSTGRES_ADMIN_PASSWORD is required}"
: "${POSTGRES_APP_USER:?POSTGRES_APP_USER is required}"
: "${POSTGRES_APP_PASSWORD:?POSTGRES_APP_PASSWORD is required}"
: "${POSTGRES_DB:?POSTGRES_DB is required}"
: "${POSTGRES_HOST:=db}"
: "${POSTGRES_PORT:=5432}"

if [ "$POSTGRES_ADMIN_USER" = "$POSTGRES_APP_USER" ]; then
    echo "POSTGRES_ADMIN_USER and POSTGRES_APP_USER must be different roles." >&2
    exit 1
fi

export PGPASSWORD="$POSTGRES_ADMIN_PASSWORD"
DB_ARGS="-h $POSTGRES_HOST -p $POSTGRES_PORT -U $POSTGRES_ADMIN_USER -d $POSTGRES_DB"

printf '%s\n' 'Waiting for PostgreSQL...'
tries=0
until pg_isready -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" -U "$POSTGRES_ADMIN_USER" -d "$POSTGRES_DB" >/dev/null 2>&1; do
    tries=$((tries + 1))
    if [ "$tries" -ge 60 ]; then
        echo 'PostgreSQL did not become ready in time.' >&2
        exit 1
    fi
    sleep 2
done

PSQL="psql $DB_ARGS -v ON_ERROR_STOP=1"

$PSQL -v app_user="$POSTGRES_APP_USER" -v app_password="$POSTGRES_APP_PASSWORD" <<'SQL'
SELECT set_config('skyroute.app_user', :'app_user', false) AS _set_app_user \gset
SELECT set_config('skyroute.app_password', :'app_password', false) AS _set_app_password \gset
DO $$
DECLARE
    app_user_name TEXT := current_setting('skyroute.app_user');
    app_password TEXT := current_setting('skyroute.app_password');
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = app_user_name) THEN
        EXECUTE format(
            'CREATE ROLE %I LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD %L',
            app_user_name, app_password
        );
    ELSE
        EXECUTE format(
            'ALTER ROLE %I WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT PASSWORD %L',
            app_user_name, app_password
        );
    END IF;
END;
$$;
SQL

# Fresh database: create the canonical schema. Existing database: upgrade in place.
has_airports=$($PSQL -Atqc "SELECT to_regclass('public.airports') IS NOT NULL")
if [ "$has_airports" = "f" ]; then
    echo 'Installing fresh SkyRoute schema...'
    $PSQL -f /app/database/sql/001_schema.sql
else
    echo 'Upgrading existing SkyRoute schema without dropping data...'
    $PSQL -f /app/database/sql/migrations/002_upgrade_existing_schema.sql
    $PSQL -f /app/database/sql/migrations/003_install_business_integrity_triggers.sql
fi

# Idempotently install audit triggers and booking routines on both paths.
$PSQL -f /app/database/sql/migrations/004_install_booking_routines_and_audit.sql
$PSQL -f /app/database/sql/migrations/005_fix_booking_date_default_and_routine.sql
$PSQL -f /app/database/sql/migrations/006_install_analytics.sql
$PSQL -f /app/database/sql/indexes/002_create_optimization_indexes.sql

# Django's schema migrations run as the database owner, not as the runtime role.
export POSTGRES_USER="$POSTGRES_ADMIN_USER"
export POSTGRES_PASSWORD="$POSTGRES_ADMIN_PASSWORD"
python /app/manage.py migrate --fake-initial --noinput

# Runtime role gets only the privileges needed by the application.
$PSQL -v app_user="$POSTGRES_APP_USER" <<'SQL'
SELECT set_config('skyroute.app_user', :'app_user', false) AS _set_app_user \gset
DO $$
DECLARE app_user_name TEXT := current_setting('skyroute.app_user');
BEGIN
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO %I', current_database(), app_user_name);
    EXECUTE format('GRANT USAGE ON SCHEMA public TO %I', app_user_name);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO %I', app_user_name);
    EXECUTE format('GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO %I', app_user_name);
    EXECUTE format('GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO %I', app_user_name);
    EXECUTE format('GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO %I', app_user_name);
    EXECUTE format('REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.audit_log FROM %I', app_user_name);
END;
$$;
SQL


# Ensure future objects created by the owner are usable by the runtime role.
$PSQL -v app_user="$POSTGRES_APP_USER" <<'SQL'
SELECT set_config('skyroute.app_user', :'app_user', false) AS _set_app_user \gset
DO $$
DECLARE app_user_name TEXT := current_setting('skyroute.app_user');
BEGIN
    EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO %I', app_user_name);
    EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO %I', app_user_name);
    EXECUTE format('ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT EXECUTE ON FUNCTIONS TO %I', app_user_name);
END;
$$;
SQL

demo_data_exists=$($PSQL -Atqc "SELECT EXISTS (SELECT 1 FROM public.flights WHERE flight_number LIKE 'SD%')")
if [ "$demo_data_exists" = "f" ]; then
    echo 'No SkyRoute demo dataset found. Loading initial demo data...'
    POSTGRES_HOST="$POSTGRES_HOST" \
    POSTGRES_PORT="$POSTGRES_PORT" \
    POSTGRES_DB="$POSTGRES_DB" \
    POSTGRES_APP_USER="$POSTGRES_APP_USER" \
    POSTGRES_APP_PASSWORD="$POSTGRES_APP_PASSWORD" \
    POSTGRES_USER="$POSTGRES_APP_USER" \
    POSTGRES_PASSWORD="$POSTGRES_APP_PASSWORD" \
        python /app/database/seeds/generate_test_data.py --mode demo
else
    echo 'SkyRoute demo dataset already exists; skipping initial data generation.'
fi

$PSQL -c 'CALL public.skyroute_refresh_monthly_route_sales()'

echo 'SkyRoute database bootstrap completed.'
