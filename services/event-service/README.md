# event-service

**Purpose:** Show available seats and enforce one active hold or sale per event seat.

**Owns:** `events_db` in PostgreSQL 16, including venues, events, seats, and holds.

**Talks to:** Serves event reads to the UI and generator, and hold operations to booking and its relay.

**Tech:** PHP 8.3 with Laravel 13.45 and promphp.

**Status:** Implemented — local (Step 2a)

**Requirements:** FR-EVT-01 through FR-EVT-07, FR-CMN-01 through FR-CMN-07.

## HTTP contract

| ID | Listener | Method and path | Result |
| --- | --- | --- | --- |
| IR-01 | Public | `GET /api/events` | On-sale catalogue with venues, earliest start first |
| IR-02 | Public | `GET /api/events/{id}` | Event with venue, or 404 |
| IR-03 | Public | `GET /api/events/{id}/seats` | Seats and AVAILABLE, HELD or SOLD availability |
| IR-04 | Management | `POST /internal/holds` | 201 new claim, 200 same booking and seat, 409 conflicting claim |
| IR-05 | Management | `POST /internal/holds/{id}/confirm` | 200 SOLD on first confirmation. FR-EVT-05 specifies 409 for a hold already SOLD, RELEASED or EXPIRED |
| IR-06 | Management | `POST /internal/holds/{id}/release` | 200 for HELD, RELEASED or EXPIRED, 409 for SOLD |
| IR-15 | Management | `GET /health` | Process liveness |
| IR-15 | Management | `GET /ready` | Database probe, 200 or 503 |
| IR-15 | Management | `GET /metrics` | Prometheus request count, latency histogram and hold counters |

Send `event_id`, `seat_id`, a UUID `booking_id` and optionally `ttl_s` (60–1800 seconds) as JSON for IR-04. The response contains `hold_id`, `expires_at`, `price_minor`, `currency`, `event_title` and `starts_at`. Errors use `application/problem+json`. All responses echo the supplied or generated `X-Correlation-Id`.

## Local settings

Compose reads the repository-root `.env`. Copy the root `.env.example` on first use.

| Variable | Local setting or purpose |
| --- | --- |
| `POSTGRES_PASSWORD` | Local PostgreSQL administrator password |
| `EVENTS_DB_PASSWORD` | Password for the service login, mapped to `DB_PASSWORD` |
| `EVENT_SERVICE_APP_KEY` | Generated Laravel key, mapped to `APP_KEY` |
| `DB_CONNECTION`, `DB_HOST`, `DB_PORT` | `pgsql`, `postgres`, `5432` |
| `DB_DATABASE`, `DB_USERNAME` | `events_db`, `events_app`. PHPUnit forces `events_test` |
| `APP_ENV`, `APP_DEBUG`, `APP_REVISION` | `local`, `false`, `dev` |
| `SERVICE_NAME`, `LOG_CHANNEL` | `event-service`, `stdout` (one JSON record per line) |
| `MANAGEMENT_PORT` | `8081`, published on host loopback |
| `HOLD_TTL_SECONDS` | Default claim lifetime, 600 seconds |
| `METRICS_STORAGE` | `apcu` locally, `in_memory` in tests |
| `SESSION_DRIVER`, `CACHE_STORE`, `QUEUE_CONNECTION` | `array`, `array`, `sync` |

## Run, seed and test

Run these commands from the repository root in PowerShell. On first use, copy the example and replace both PostgreSQL password placeholders with distinct random local values. The bootstrap creates the service login and its two databases on the first PostgreSQL volume initialization.

```powershell
Copy-Item .env.example .env
docker compose build event-service
# On a fresh checkout without vendor/
docker compose run --rm --no-deps event-service composer install
$key = docker compose run --rm --no-deps event-service php artisan key:generate --show
if ($LASTEXITCODE -ne 0 -or $key -notmatch '^base64:[A-Za-z0-9+/]{43}=$') { throw 'Key generation failed' }
[IO.File]::WriteAllText('.env', [IO.File]::ReadAllText('.env').Replace('EVENT_SERVICE_APP_KEY=CHANGE_ME', "EVENT_SERVICE_APP_KEY=$key"))
docker compose up -d --build
docker compose exec event-service php artisan migrate --seed --force
docker compose exec event-service php artisan test
curl.exe http://localhost:8080/api/events
```

Run `bash services/event-service/scripts/claim-race.sh` from Git Bash. It sends 20 simultaneous claims for event 1, seat 2, checks for one 201 and nineteen 409s, then releases its winning hold. Use `EVENT_ID` and `SEAT_ID` to select another available seat.

## Design notes

The claim transaction checks booking identity, validates the event and venue, expires a lapsed claim and inserts the new hold. PostgreSQL's partial unique index covers HELD and SOLD rows. On a uniqueness violation the transaction rolls back before looking up the winner by booking ID. Confirm and release lock the hold row. Dates are UTC and prices use integer minor units.

Availability projects every seat in one query. A lapsed HELD row reads as AVAILABLE immediately. The optional `docker compose exec event-service php artisan holds:expire` command persists outstanding expirations.

The public listener is on 8080. Management routes check the actual server port, so a forged Host header cannot grant access. The local management listener runs multiple PHP workers for contention tests. The two Artisan servers have separate APCu segments. On scrape, the management server drains public request observations from a locked container-local file into its registry.
