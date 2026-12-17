#!/bin/sh
set -eu

: "${POSTGRES_ADMIN_USER:?POSTGRES_ADMIN_USER is required}"
: "${POSTGRES_ADMIN_PASSWORD:?POSTGRES_ADMIN_PASSWORD is required}"
: "${POSTGRES_DB:?POSTGRES_DB is required}"
: "${POSTGRES_HOST:=db}"
: "${POSTGRES_PORT:=5432}"

export PGPASSWORD="$POSTGRES_ADMIN_PASSWORD"

for test_file in \
    /app/database/sql/tests/001_business_integrity_smoke_test.sql \
    /app/database/sql/tests/002_booking_routines_audit_smoke_test.sql \
    /app/database/sql/tests/003_analytics_smoke_test.sql
do
    echo "Running $(basename "$test_file")..."
    psql -h "$POSTGRES_HOST" -p "$POSTGRES_PORT" \
        -U "$POSTGRES_ADMIN_USER" -d "$POSTGRES_DB" \
        -v ON_ERROR_STOP=1 -f "$test_file"
done

python /app/database/sql/tests/run_concurrency_test.py

echo 'All SQL smoke and concurrency tests passed.'
