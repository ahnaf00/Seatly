#!/bin/sh
set -eu

: "${DB_PASSWORD:?Set PAYMENTS_DB_PASSWORD}"
lock_hash=$(sha256sum package-lock.json)
stamp=node_modules/.payment-lock-hash
if [ ! -f "$stamp" ] || [ "$(cat "$stamp")" != "$lock_hash" ]; then
    npm ci --silent --no-audit --no-fund
    printf '%s\n' "$lock_hash" > "$stamp"
fi
npm run --silent migrate
exec node --watch --watch-preserve-output src/server.js
