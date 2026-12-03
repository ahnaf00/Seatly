#!/usr/bin/env bash
set -euo pipefail

# Each listener has a separate APCu segment. Forward public RED observations
# through a local spool which the management listener drains on scrape.
export DEV_METRICS_SPOOL=/tmp/seatly-public-observations
: > "$DEV_METRICS_SPOOL"
# Artisan also emits console progress. Pass only the application's JSON lines.
json_lines() {
    sed -un 's/^[[:space:]]*\({.*}\)[[:space:]]*$/\1/p'
}
php artisan serve --host=0.0.0.0 --port=8080 --tries=1 --no-reload --no-ansi > >(json_lines) &
public_pid=$!
PHP_CLI_SERVER_WORKERS=4 php artisan serve --host=0.0.0.0 --port="$MANAGEMENT_PORT" --tries=1 --no-reload --no-ansi > >(json_lines) &
management_pid=$!
trap 'kill "$public_pid" "$management_pid" 2>/dev/null || true' EXIT
trap 'exit 143' TERM INT
wait -n "$public_pid" "$management_pid"
