# event-service

**Purpose:** Show available seats and enforce one active hold or sale per event seat.

**Owns:** `events_db` in PostgreSQL 16, including venues, events, seats, and holds.

**Talks to:** Serves event reads to the UI and generator, and hold operations to booking and its relay.

**Tech:** PHP 8.3 with Laravel 13.45 and promphp.

**Status:** Implemented — local runtime (Step 2a) and production image (Step 2b)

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

## Admin API

Token-protected routes for the Admin Control Center (FR-ADM-01…03). They exist on the public listener only; the management port answers 404.

| ID | Method and path | Result |
| --- | --- | --- |
| FR-ADM-02 | `GET /api/admin/events` | Every event in any status, earliest first, with `venue` and `seat_counts: { total, available, held, sold }` |
| FR-ADM-02 | `GET /api/admin/events/{id}/seats` | Same shape as IR-03, for any status, or 404 |
| FR-ADM-03 | `GET /api/admin/venues` | Venues with `seat_count`, by name |
| FR-ADM-03 | `POST /api/admin/events` | 201 with the new event in the list shape, 422 on validation errors |

- **Authentication:** send `Authorization: Bearer <ADMIN_API_TOKEN>`. A missing or wrong token returns 401 with `WWW-Authenticate: Bearer`. If the configured token is empty or shorter than 32 characters, every admin route returns 503 ("Admin API is disabled."). The token is compared in constant time and never logged.
- **Seat counts** apply the same rules as IR-03: SOLD is sold, HELD is held until it lapses, and everything else is available.
- **Create event body:** `title` (1–120 characters), `starts_at` (ISO-8601 with an offset, in the future), `price_minor` (0–100000000), `currency` (three capital letters), `status` (`DRAFT` or `ON_SALE`), and either `venue_id` (an existing venue, whose seats the event uses) or `venue: { name, city, sections: [{ label, rows, seats_per_row }] }`. A new venue has at most 10 sections and 500 seats; rows are numbered `1..rows` and seats `1..seats_per_row`. Everything is written in one transaction.

```powershell
$h = @{ Authorization = "Bearer $env:ADMIN_API_TOKEN" }
Invoke-RestMethod http://localhost:8080/api/admin/events -Headers $h
$body = @{ title = 'Harbour Strings'; starts_at = '2027-01-15T19:30:00+08:00'; price_minor = 2800
           currency = 'SGD'; status = 'DRAFT'; venue_id = 1 } | ConvertTo-Json
Invoke-RestMethod http://localhost:8080/api/admin/events -Method Post -Headers $h -ContentType 'application/json' -Body $body
```

Load the token into the shell from the ignored root `.env` first, for example `$env:ADMIN_API_TOKEN = (Select-String '^ADMIN_API_TOKEN=(.+)$' .env).Matches[0].Groups[1].Value`.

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
| `ADMIN_API_TOKEN` | Shared admin secret, at least 32 characters; empty disables `/api/admin/*` (see [Admin API](#admin-api)) |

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

## Production image

Build from the repository root for Linux AMD64:

```powershell
docker build --platform linux/amd64 -t trainee-30248-seatly-event-service:local services/event-service
```

With Compose PostgreSQL running and the catalogue migrated, run alongside the dev service:

```powershell
$dbContainer = docker compose ps -q postgres
$network = docker inspect --format '{{range $name, $config := .NetworkSettings.Networks}}{{$name}}{{end}}' $dbContainer
docker run --rm --name seatly-event-prod --network $network `
  --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges `
  -p 18080:8080 -p 127.0.0.1:18081:8081 `
  -e APP_KEY -e DB_PASSWORD -e DB_CONNECTION=pgsql -e DB_HOST=postgres `
  -e DB_PORT=5432 -e DB_DATABASE=events_db -e DB_USERNAME=events_app `
  trainee-30248-seatly-event-service:local
```

Set `APP_KEY` and `DB_PASSWORD` in the calling environment before running Docker. For local Compose, use `EVENT_SERVICE_APP_KEY` and `EVENTS_DB_PASSWORD` from the root `.env` respectively. Supply secrets at runtime.

- Public port `8080` serves `/api/*`. Management port `8081` serves `/internal/*`, `/health`, `/ready`, and `/metrics`. Probe `/health` for liveness and `/ready` for PostgreSQL readiness.
- `/tmp` is the writable mount for process and nginx temporary files. The image runs as UID and GID `10001`.
- `PHP_FPM_MAX_CHILDREN` defaults to four static workers. Set it to a positive integer to adjust the pool for the container's memory budget.
- The image defaults to `APP_ENV=production`, `APP_DEBUG=false`, `LOG_CHANNEL=stderr`, and `METRICS_STORAGE=apcu`. Set `APP_REVISION`, `LOG_LEVEL`, or `HOLD_TTL_SECONDS` at runtime as needed. Both ports share the same PHP-FPM pool and APCu metrics. Leave `DEV_METRICS_SPOOL` unset.

## Design notes

The claim transaction checks booking identity, validates the event and venue, expires a lapsed claim and inserts the new hold. PostgreSQL's partial unique index covers HELD and SOLD rows. On a uniqueness violation the transaction rolls back before looking up the winner by booking ID. Confirm and release lock the hold row. Dates are UTC and prices use integer minor units.

Availability projects every seat in one query. A lapsed HELD row reads as AVAILABLE immediately. The optional `docker compose exec event-service php artisan holds:expire` command persists outstanding expirations.

The public listener is on 8080. Management routes check the actual server port, so a forged Host header cannot grant access. The local management listener runs multiple PHP workers for contention tests. The two Artisan servers have separate APCu segments. In the dev runtime, the management server drains public request observations from a locked container-local file into its registry on scrape.
