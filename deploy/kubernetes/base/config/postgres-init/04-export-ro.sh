#!/bin/sh

# The PostgreSQL entrypoint may source scripts mounted without the executable bit.
(
    set -eu
    [ -n "${EXPORT_DB_PASSWORD:-}" ] || exit 0
    export_db=${BOOKINGS_DATABASE:-bookings_db}
    db_admin=${POSTGRES_USER:-postgres}

    psql -X -v ON_ERROR_STOP=1 --username "$db_admin" --dbname postgres <<'SQL'
\getenv export_password EXPORT_DB_PASSWORD
SELECT 'CREATE ROLE export_ro' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'export_ro')
\gexec
ALTER ROLE export_ro LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD :'export_password';
SQL

    for database in "$export_db" bookings_test; do
        psql -X -v ON_ERROR_STOP=1 -v database="$database" --username "$db_admin" --dbname "$database" <<'SQL'
BEGIN;
REVOKE TEMPORARY ON DATABASE :"database" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"database" TO export_ro;
GRANT USAGE ON SCHEMA public TO export_ro;
-- First initialization creates the databases before Laravel runs migrations.
SELECT 'GRANT SELECT ON public.bookings TO export_ro'
WHERE to_regclass('public.bookings') IS NOT NULL
\gexec
SELECT 'GRANT SELECT, INSERT, UPDATE ON public.export_watermarks TO export_ro'
WHERE to_regclass('public.export_watermarks') IS NOT NULL
\gexec
COMMIT;
SQL
    done
)
