#!/usr/bin/env bash
set -euo pipefail

printf '0' > /tmp/seatly-booking-relay-state
php artisan bookings:relay --no-interaction &
relay_pid=$!
php -S "0.0.0.0:${MANAGEMENT_PORT:-8081}" -t public public/index.php 2>/dev/null &
http_pid=$!

stop_children() {
    kill -TERM "$relay_pid" "$http_pid" 2>/dev/null || true
    wait "$relay_pid" || true
    wait "$http_pid" || true
}
trap stop_children EXIT
trap 'exit 0' TERM INT
wait -n "$relay_pid" "$http_pid"
