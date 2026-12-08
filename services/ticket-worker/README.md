# Ticket worker

The Python 3.12 worker consumes confirmed bookings from Redis 7 and issues one ticket per booking. Booking-service calls its private lookup for the customer-facing ticket endpoint. This implements Checkpoint 1 of FR-TKT and IR-14.

## Local setup

Set `REDIS_BOOKING_PRODUCER_PASSWORD`, `REDIS_TICKET_WORKER_PASSWORD`, and `TICKET_HMAC_KEY` in the ignored root `.env`. Generate an independent random value for each, for example with `python -c "import secrets; print(secrets.token_hex(32))"`. The signing key requires at least 32 UTF-8 bytes. Keep it across restarts and restores so replay produces the same reference.

```powershell
docker compose up -d --build --wait redis ticket-worker
docker compose exec -T ticket-worker python -m pytest -q -p no:cacheprovider
curl.exe http://127.0.0.1:8094/ready
curl.exe http://127.0.0.1:8094/metrics
```

| Worker environment | Default or source |
| --- | --- |
| `REDIS_HOST`, `REDIS_PORT`, `REDIS_USERNAME` | `redis`, `6379`, `ticket_worker` |
| `REDIS_PASSWORD` | Compose supplies `REDIS_TICKET_WORKER_PASSWORD` |
| `STREAM`, `GROUP` | `seatly:booking.confirmed`, `tickets`. Override with `TICKET_STREAM` and `TICKET_GROUP` |
| `CONSUMER_NAME` | `ticket-worker-<hostname>`. Set `TICKET_CONSUMER_NAME` to reuse a unique consumer identity across container replacements |
| `MANAGEMENT_PORT` | `8081` inside Compose, published at `127.0.0.1:8094` |
| `SERVICE_NAME`, `APP_ENV`, `APP_REVISION`, `LOG_LEVEL` | `ticket-worker`, `local`, `dev`, `info`. Compose reads `TICKET_LOG_LEVEL` |

## Receive a confirmation

Create a booking and check it out with the booking API. The booking relay publishes the stored outbox payload as flat field/value pairs using `booking_producer`. Its Redis command has the following shape.

```text
XADD seatly:booking.confirmed MAXLEN ~ 10000 * message_id <uuid> type booking.confirmed schema_version 1 booking_id <uuid> event_id <id> seat_id <id> amount_minor <integer> currency <currency> confirmed_at <UTC-timestamp> correlation_id <id>
```

The group starts at the stream tail on first creation. The worker drains its own pending deliveries before requesting new entries in batches of ten. Unsupported message types and versions, and messages without a valid booking UUID, are counted, logged, and acknowledged.

For a valid message, the reference is `TKT-` followed by the first 20 uppercase Base32 characters of HMAC-SHA256 over the canonical booking UUID. The worker writes the reference and sets the UTC issue time only if absent, then acknowledges the stream entry. A retry after an interruption finishes the same ticket. Tickets have no TTL. The first issuance emits a JSON confirmation record with booking and correlation IDs. Reclaiming entries held by a different consumer is scheduled for Checkpoint 2.

## Management API

| GET route | Response |
| --- | --- |
| `/internal/tickets/{booking_id}` | `200` with `ticket_ref`, `issued_at`, and a freshly rendered `qr_svg`. Invalid UUIDs return `400`, unissued tickets return `404`, and store failures return `503` |
| `/health` | `200` while the process is alive |
| `/ready` | `200` when Redis answers PING and the configured group exists, otherwise `503` |
| `/metrics` | Prometheus request counts by route/status, acknowledged messages by outcome, new tickets, confirmation-to-issue latency, group lag and pending count |

Booking-service uses `http://ticket-worker:8081` on the Compose network. On the public booking endpoint a worker `404` becomes `202` with `Retry-After: 2`. Repeat the authenticated ticket request after that delay. Once issued, it returns `200`. Replaying the payload or restarting the worker preserves the reference and timestamp. Counters measure the current worker process and restart at zero.

## Redis storage and access

The `redis-data` volume holds the stream, group state and ticket hashes. Redis uses a 256 MiB dataset cap, `noeviction`, AOF with one-second fsync, and RDB snapshots. The host port binds to `127.0.0.1:6379`.

| User | Access |
| --- | --- |
| `booking_producer` | Publish to the configured confirmation stream and ping |
| `ticket_worker` | Create and inspect the group, consume and acknowledge confirmations, access ticket hashes, and ping |
| `probe` | Passwordless PING for the container health check |
| `default` | Disabled |

Redis startup writes password hashes into a mode-600 ACL file on tmpfs. Service accounts have no configuration privileges.

## Production image

Build from the repository root for Linux AMD64:

```powershell
docker build --platform linux/amd64 -t trainee-30248-seatly-ticket-worker:local services/ticket-worker
```

- Two stages: the build stage installs `requirements.txt` (runtime dependencies only, no pytest or fakeredis) into a virtual environment at `/opt/venv`; the runtime stage copies it with `main.py`, `management.py` and `worker.py` onto the digest-pinned `python:3.12-alpine` base. The runtime build applies Alpine package security updates.
- pip is removed from both the virtual environment and the base Python, because the worker never installs packages at runtime.
- The image runs as UID and GID `10001` and works with a read-only root filesystem (`PYTHONDONTWRITEBYTECODE=1`). It listens only on management port `8081`.
- `python` runs as PID 1. `main.py` handles SIGTERM and SIGINT and stops consuming cleanly.
- Supply `REDIS_*`, `TICKET_HMAC_KEY`, `STREAM` and `GROUP` at runtime. The compose dev image (`docker/dev/Dockerfile`) shares this build context, which is why `.dockerignore` also allows its files.
