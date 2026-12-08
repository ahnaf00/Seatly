#!/usr/bin/env bash
set -euo pipefail
root=$(pwd -P)
reports=$root/ci-results/tests
mkdir -p "$reports"
network=seatly-ci-$(cat /proc/sys/kernel/random/uuid)
db="$network-pg"
cleanup() {
  docker rm -f "$db" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null 2>&1 || true
}
trap cleanup EXIT
docker network create "$network" >/dev/null
docker run -d --name "$db" --network "$network" --network-alias test-db \
  --tmpfs /var/lib/postgresql/data:rw -e POSTGRES_HOST_AUTH_METHOD=trust postgres:16.11-alpine >/dev/null
for attempt in {1..60}; do
  docker exec "$db" pg_isready -h 127.0.0.1 -U postgres >/dev/null && break
  sleep 1
done
for name in events_test bookings_test payments_test; do docker exec "$db" createdb -U postgres "$name"; done
run_test() {
  local service=$1 image=$2 command=$3
  docker run --rm --network "$network" --user "$(id -u):$(id -g)" \
    -v "$root:/src:ro" -v "$reports:/reports" -e HOME=/tmp/home \
    -e "SERVICE_DIR=$service" -e DB_HOST=test-db -e DB_USERNAME=postgres -e DB_PASSWORD= \
    -e DB_DATABASE=payments_test -e APP_ENV=testing \
    --entrypoint sh "$image" -ec 'mkdir -p "$HOME" /tmp/project; cp -R "/src/$SERVICE_DIR/." /tmp/project/; cd /tmp/project; exec sh -ec "$1"' sh "$command"
}
for name in event-service booking-service; do
  docker build -f "services/$name/docker/dev/Dockerfile" -t "seatly-ci-test/$name:local" "services/$name"
  run_test "services/$name" "seatly-ci-test/$name:local" \
    "touch .env; composer install --no-interaction --no-progress --prefer-dist; export APP_KEY=base64:\$(php -r 'echo base64_encode(random_bytes(32));'); php artisan test --log-junit=/reports/$name.xml"
done
run_test services/payment-service node:22-alpine \
  'npm ci --no-audit --no-fund; npm run migrate; node --test --test-reporter=spec --test-reporter-destination=stdout --test-reporter=junit --test-reporter-destination=/reports/payment-service.xml'
worker_base=$(awk '$1 == "FROM" && $3 == "AS" && $4 == "build" { print $2; exit }' services/ticket-worker/Dockerfile)
run_test services/ticket-worker "$worker_base" \
  'python -m venv /tmp/worker; /tmp/worker/bin/pip install -q -r requirements-dev.txt; /tmp/worker/bin/python -m pytest -q --junitxml=/reports/ticket-worker.xml'
run_test apps/seatly-web node:22-alpine \
  'npm ci --no-audit --no-fund; npm run test:unit -- --testTimeout=30000 --hookTimeout=30000 --reporter=default --reporter=junit --outputFile.junit=/reports/seatly-web.xml'
