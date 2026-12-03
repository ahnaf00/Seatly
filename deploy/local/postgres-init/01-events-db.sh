#!/bin/sh
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres <<'SQL'
\getenv app_user EVENTS_DB_USER
\getenv app_password EVENTS_DB_PASSWORD
\getenv app_db EVENTS_DATABASE
CREATE ROLE :"app_user" LOGIN PASSWORD :'app_password';
CREATE DATABASE :"app_db" OWNER :"app_user";
CREATE DATABASE events_test OWNER :"app_user";
REVOKE CONNECT ON DATABASE :"app_db", events_test, postgres, template1 FROM PUBLIC;
SQL
