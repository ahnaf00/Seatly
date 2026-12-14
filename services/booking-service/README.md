# booking-service

**Purpose:** Coordinate reservations and checkout so payment, seat confirmation, and booking status agree.

**Owns:** `bookings_db` in PostgreSQL 16, including reservations and the confirmation outbox.

**Talks to:** Serves the UI and generator. Calls event, payment, and ticket lookup. A separate relay publishes committed outbox events to Redis.

**Tech:** PHP 8.3 with Laravel 13 and PostgreSQL 16.

**Status:** Implemented locally through Checkpoint 1.

**Requirements:** FR-BKG-01 through FR-BKG-14, FR-CMN-01 through FR-CMN-07.

## Local runtime

Set `BOOKINGS_DB_PASSWORD` and a Laravel `BOOKINGS_APP_KEY` in the ignored root `.env`. For an existing Compose volume, recreate PostgreSQL with its new environment, then run the idempotent initializer.

```powershell
docker compose up -d --force-recreate --no-deps --wait postgres
docker compose exec -T postgres sh /docker-entrypoint-initdb.d/03-bookings-db.sh
docker compose build booking-service
docker compose run --rm --no-deps booking-service composer install
docker compose run --rm booking-service php artisan migrate --force
docker compose up -d event-service payment-service booking-service
docker compose exec -T booking-service php artisan test
```

## HTTP contract

| Listener | Method and path | Result |
| --- | --- | --- |
| Public, host 8082 | POST /api/bookings | 201 with hold snapshot and a one-time access token |
| Public, host 8082 | GET /api/bookings/{id} | Current booking, with lazy expiry for unpaid holds |
| Public, host 8082 | POST /api/bookings/{id}/checkout | 200 confirmed, 402 declined, 409 expired or busy, 503 retryable downstream failure |
| Public, host 8082 | GET /api/bookings/{id}/ticket | 409 until confirmed, 200 issued ticket, 202 while issuing, 503 if worker unavailable |
| Management, host 8083 | GET /health, /ready, /metrics | Process health, database readiness and Prometheus metrics |

Send `Authorization: Bearer <access_token>` for booking reads, ticket lookup and checkout. Supply an `Idempotency-Key` and a mock `card_token` for checkout. Retry a 503 using the same key and body. A busy checkout includes `Retry-After: 1`.

A PostgreSQL session advisory lock serializes checkout per booking. A matching key and body resumes or replays the stored outcome. Changing the body under the same key returns 422. A different key on a pending checkout returns 409. Checkout problems with HTTP 402 or 409 include the booking ID and the booking state in the JSON `status` field.

| Payment observation | Booking transition |
| --- | --- |
| DECLINED | Release the hold best-effort, mark FAILED, and return 402. |
| APPROVED | Persist the payment before asking event-service to confirm. A successful confirm commits CONFIRMED and one booking.confirmed outbox row together. |
| Confirm returns 409 | Probe with release. A 409 means the hold was already sold to this booking, so complete confirmation. A successful release means the hold was lost, so void the payment and mark EXPIRED. A missing hold also takes the void path. |
| VOIDED on a pending booking | Release the hold best-effort, mark EXPIRED, and return 409. |

All downstream requests forward the correlation ID. A confirmed booking whose ticket is still issuing returns HTTP 202 with `booking_id`, `status=ISSUING`, and `Retry-After: 2`. An issued ticket contains only `booking_id`, `ticket_ref`, `qr_svg`, and `issued_at`.

## Admin API

Read-only, token-protected routes for the Admin Control Center (FR-ADM-01, FR-ADM-04…06). They exist on the public listener only; the management port answers 404.

| ID | Method and path | Result |
| --- | --- | --- |
| FR-ADM-04 | `GET /api/admin/bookings?status=&event_id=&page=&per_page=` | Newest first, `{ data, meta: { page, per_page, total } }`. `per_page` defaults to 20, at most 100 |
| FR-ADM-05 | `GET /api/admin/bookings/summary` | `{ counts: { PENDING, CONFIRMED, FAILED, EXPIRED }, confirmed_sales: [{ currency, amount_minor }], total }` |
| FR-ADM-06 | `GET /api/admin/bookings/{id}` | The list item plus `updated_at` and `outbox: { published_at, attempts, correlation_id }`, or `outbox: null` before confirmation; 404 if unknown |

- **Authentication:** send `Authorization: Bearer <ADMIN_API_TOKEN>`. A missing or wrong token returns 401 with `WWW-Authenticate: Bearer`; an empty or short configured token returns 503 ("Admin API is disabled."). A customer's booking token is never accepted here.
- **Privacy:** items contain `id, event_id, event_title, seat_id, amount_minor, currency, status, payment_status, hold_expires_at, created_at, confirmed_at, customer_email_masked`. The customer name, raw email, access-token hash and checkout key and hash are never returned. Emails are masked as the first character, `***`, then the domain (`a***@example.test`).
- **Correlation ID** comes from the `booking.confirmed` outbox payload. It is `null` when no confirmation was recorded.

```powershell
$h = @{ Authorization = "Bearer $env:ADMIN_API_TOKEN" }
Invoke-RestMethod 'http://localhost:8082/api/admin/bookings?status=CONFIRMED&per_page=5' -Headers $h
Invoke-RestMethod http://localhost:8082/api/admin/bookings/summary -Headers $h
```

## Automatic ticket delivery

From a running demo stack, install the locked dependencies and start the relay. Both booking processes use the same development image. Build `booking-service` first on a fresh checkout.

```powershell
docker compose exec -T booking-service composer install --no-interaction
docker compose up -d --wait booking-relay
```

The relay runs `php artisan bookings:relay`. The `--once` option processes at most one pending row and returns a nonzero exit code on failure. Checkout remains independent of Redis. The relay picks up earlier unpublished rows as well as new confirmations.

Each transaction claims one row using `FOR UPDATE SKIP LOCKED`, sends its stored fields with the `booking_producer` account, then sets `published_at` after Redis returns a stream ID. If a publish fails, the row stays pending and its attempt count increases. The loop backs off for up to eight seconds outside the transaction. A crash after Redis accepts the event can redeliver the original message ID. The worker preserves the reference and first issue time. On a new Redis connection the relay checks worker readiness before publishing so a newly created consumer group sees the first confirmation.

The relay serves `/health`, `/ready`, and `/metrics` on its internal port 8081. Readiness tracks a recent successful polling cycle. Metrics expose the pending row count, age of the oldest pending row in seconds, and failed publication attempts recorded in the outbox. For example, inspect them inside the Compose network:

```powershell
docker compose exec -T ticket-worker python -c "from urllib.request import urlopen; print(urlopen('http://booking-relay:8081/metrics').read().decode())"
```

## Manual expiry sweep

Run `docker compose exec -T booking-service php artisan bookings:expire-pending` to expire lapsed unpaid bookings. The command processes up to 100 candidates per transaction, skips bookings locked by another sweep or checkout, and releases holds best-effort after commit. It prints the number expired. Run it again to revisit skipped bookings.

Set `BOOKINGS_HOLD_TTL_SECONDS` for the hold lifetime. `DB_CONNECT_TIMEOUT` sets the PostgreSQL connect timeout in seconds and defaults to 2. The Compose variables `BOOKINGS_EVENT_URL`, `BOOKINGS_PAYMENT_URL` and `BOOKINGS_TICKET_URL` select downstream listeners. `BOOKINGS_CONNECT_TIMEOUT` and `BOOKINGS_TIMEOUT` are seconds. `BOOKINGS_RETRIES` is capped at two and `BOOKINGS_BACKOFF_MS` sets the first delay, doubled for the second retry. Tests use `bookings_test`.

## Production image

Build from the repository root for Linux AMD64:

```powershell
docker build --platform linux/amd64 -t trainee-30248-seatly-booking-service:local services/booking-service
```

One image runs both workloads, chosen by the command:

| Mode | Command | Ports |
| --- | --- | --- |
| API (default) | `/usr/bin/supervisord -c /etc/supervisor/supervisord.conf` | `8080` serves `/api/*`. `8081` serves `/health`, `/ready` and `/metrics`. |
| Relay | `/usr/bin/supervisord -c /etc/supervisor/supervisord-relay.conf` | `8081` only. Runs `php artisan bookings:relay` beside a management listener and pins `SERVICE_NAME=booking-relay`. |

- The image runs as UID and GID `10001`. Mount `/tmp` as the only writable path; the root filesystem can be read-only. The relay keeps its readiness heartbeat in `/tmp`.
- Supply `APP_KEY`, `DB_*`, the downstream URLs and, for the relay, `REDIS_*` at runtime. Never bake secrets into the image.
- Routes are not cached at build time: `routes/internal.php` chooses the `/ready` and `/metrics` handlers from `SERVICE_NAME`, so the API and relay modes need different routes from the same image.
- A stopped child process stops the container, so the orchestrator restarts it.
- Run migrations as a separate step before rolling out: `php artisan migrate --force`.

To run the whole stack from production images, see [Run from production images](../../README.md#run-from-production-images).
