#!/bin/sh
set -eu

# Existing event-only checkouts may start PostgreSQL before configuring payments.
[ -n "${PAYMENTS_DB_PASSWORD:-}" ] || exit 0

psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER:-postgres}" --dbname postgres <<'SQL'
\getenv app_user PAYMENTS_DB_USER
\getenv app_password PAYMENTS_DB_PASSWORD
\getenv app_db PAYMENTS_DATABASE
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'app_user', :'app_password')
WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = :'app_user')
\gexec
SELECT format('CREATE DATABASE %I OWNER %I', name, :'app_user')
FROM (VALUES (:'app_db'), ('payments_test')) AS databases(name)
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = name)
\gexec
REVOKE CONNECT ON DATABASE :"app_db", payments_test FROM PUBLIC;
SQL
