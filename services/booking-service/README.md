# booking-service

**Purpose:** Coordinate reservations and checkout so payment, seat confirmation, and booking status agree.

**Owns:** `bookings_db` in PostgreSQL 16, including reservations and the confirmation outbox.

**Talks to:** Serves the UI and generator. Calls event, payment, and ticket lookup. Confirmation writes a local outbox event for a future relay.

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

## Manual expiry sweep

Run `docker compose exec -T booking-service php artisan bookings:expire-pending` to expire lapsed unpaid bookings. The command processes up to 100 candidates per transaction, skips bookings locked by another sweep or checkout, and releases holds best-effort after commit. It prints the number expired. Run it again to revisit skipped bookings.

Set `BOOKINGS_HOLD_TTL_SECONDS` for the hold lifetime. The Compose variables `BOOKINGS_EVENT_URL`, `BOOKINGS_PAYMENT_URL` and `BOOKINGS_TICKET_URL` select downstream listeners. `BOOKINGS_CONNECT_TIMEOUT` and `BOOKINGS_TIMEOUT` are seconds. `BOOKINGS_RETRIES` is capped at two and `BOOKINGS_BACKOFF_MS` sets the first delay, doubled for the second retry. Tests use `bookings_test`.
