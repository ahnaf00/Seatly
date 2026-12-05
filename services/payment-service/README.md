# payment-service

**Purpose:** Process mock charges and voids exactly once across checkout retries.

**Owns:** `payments_db` in PostgreSQL 16, including the payment ledger.

**Talks to:** Handles internal requests from booking and its relay.

**Tech:** Node.js 22, Express 5.3.0, PostgreSQL 16, prom-client, and Pino.

**Status:** Implemented — local (Step 3).

**Requirements:** FR-PAY-01 through FR-PAY-05, FR-CMN-01 through FR-CMN-07.

## HTTP contract

| ID | Method and path | Result |
| --- | --- | --- |
| IR-11 | `POST /internal/charges` | 201 APPROVED, 402 DECLINED, 200 replay |
| IR-12 | `POST /internal/charges/{id}/void` | 200 VOIDED on first call and retries, 409 if DECLINED, 404 if missing |
| IR-13 | `GET /internal/charges/{id}` | Payment or 404 |
| IR-13 | `GET /internal/charges/by-booking/{booking_id}` | Payment or 404 |
| IR-15 | `GET /health` | 200 process liveness |
| IR-15 | `GET /ready` | 200 if PostgreSQL responds within one second, otherwise 503 |
| IR-15 | `GET /metrics` | Prometheus request, process, and payment metrics |

Send `booking_id` (UUID), `amount_minor` (integer from 1 through 100000000), `currency` (three uppercase letters), and `card_token` (a mock token matching `^tok_[a-z0-9_]{1,60}$`). Set `Idempotency-Key` to `charge:{booking_id}`. A missing key returns 400. A mismatched key, invalid value, or replay with changed charge details returns 422.

A recorded outcome returns `payment_id`, `booking_id`, `status`, `amount_minor`, `currency`, `created_at`, and `updated_at`. A replay also includes `Idempotent-Replayed: true`. Request and service errors use `application/problem+json`. Each response echoes a valid incoming `X-Correlation-Id` or supplies a generated UUID.

## Run, migrate and test

Set `PAYMENTS_DB_PASSWORD` to a local random value in the ignored root `.env`. On first PostgreSQL initialization, Compose creates `payments_db` and `payments_test`. For an existing PostgreSQL volume that predates payment-service, recreate only the PostgreSQL container to pick up the new environment and run the initializer:

```powershell
docker compose up -d --no-deps --force-recreate --wait postgres
docker compose exec -T postgres sh /docker-entrypoint-initdb.d/02-payments-db.sh
```

Start the service from the repository root:

```powershell
docker compose up -d --build payment-service
curl.exe -i http://127.0.0.1:8091/ready
docker compose exec -T -e DB_DATABASE=payments_test payment-service npm run migrate
docker compose exec -T -e DB_DATABASE=payments_test payment-service npm test
```

Compose publishes the management listener at `127.0.0.1:8091`. The dev container installs locked dependencies in a named volume, applies migrations on startup, and watches the source for changes. The test suite uses `payments_test` and creates unique bookings on each run.

| Service environment | Root Compose variable | Local value or purpose |
| --- | --- | --- |
| `DB_HOST`, `DB_PORT` | `PAYMENTS_DB_HOST`, `PAYMENTS_DB_PORT` | `postgres`, `5432` |
| `DB_DATABASE`, `DB_USERNAME` | `PAYMENTS_DATABASE`, `PAYMENTS_DB_USER` | `payments_db`, `payments_app` |
| `DB_PASSWORD` | `PAYMENTS_DB_PASSWORD` | Password for the payment database role |
| `MANAGEMENT_PORT` | `PAYMENTS_MANAGEMENT_PORT` | `8081` inside the container |
| `APP_ENV`, `APP_REVISION` | `PAYMENTS_APP_ENV`, `PAYMENTS_APP_REVISION` | `local`, `dev` |
| `SERVICE_NAME`, `LOG_LEVEL` | `PAYMENTS_SERVICE_NAME`, `PAYMENTS_LOG_LEVEL` | `payment-service`, `info` |

## Design notes

A unique booking and idempotency key guard charge creation. The service inserts with `ON CONFLICT DO NOTHING` and reads the committed payment after a conflict to compare the charge details. `tok_decline` deterministically records a decline. Other valid mock tokens record an approval.

An approval commits its positive CHARGE entry with the payment. A void locks the payment row and commits the negative VOID entry with the status change. The ledger trigger rejects updates, deletes, and truncation. A unique constraint allows one entry of each type per payment. Migrations run in filename order under a PostgreSQL advisory lock.

Pino emits one structured record per request using the route template. Request bodies and headers stay out of logs. Metrics count committed outcomes and use route templates for HTTP labels.

## Production image

Build from the repository root for Linux AMD64:

```powershell
docker build --platform linux/amd64 -t trainee-30248-seatly-payment-service:local services/payment-service
```

- Two stages: `npm ci --omit=dev` installs production dependencies only, then the runtime stage copies `node_modules`, `src/` and `migrations/` onto `node:22-alpine`.
- npm, npx, corepack and yarn are deleted in the runtime stage. The service needs only `node`; the deleted tools cannot run in the container and do not appear in the Trivy scan. (They still occupy the base layer, so the image is not smaller.)
- The image runs as UID and GID `10001` with `NODE_ENV=production`, and works with a read-only root filesystem. It listens only on management port `8081` (`/internal/*`, `/health`, `/ready`, `/metrics`).
- `node` runs as PID 1. `src/server.js` handles SIGTERM by closing the listener, then the database pool.
- Run migrations as a separate step before rolling out: `node src/migrate.js` with the same `DB_*` environment.
