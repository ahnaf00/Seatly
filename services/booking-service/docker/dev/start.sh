#!/usr/bin/env bash
set -euo pipefail

export DEV_METRICS_SPOOL=/tmp/seatly-booking-observations
: > "$DEV_METRICS_SPOOL"

# Keep structured application stderr and discard the dev server's raw request URLs.
json_logs() {
    sed -un '/^{.*}$/p' >&2
}
PHP_CLI_SERVER_WORKERS=4 php -S 0.0.0.0:8080 -t public public/index.php 2> >(json_logs) &
public_pid=$!
php -S "0.0.0.0:$MANAGEMENT_PORT" -t public public/index.php 2> >(json_logs) &
management_pid=$!
trap 'kill "$public_pid" "$management_pid" 2>/dev/null || true' EXIT
trap 'exit 143' TERM INT
wait -n "$public_pid" "$management_pid"
