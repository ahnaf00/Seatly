# Seatly

Seatly is an event-ticketing system where customers browse events, reserve a seat, pay with a mock card, and download a ticket. Confirmed bookings feed a daily sales report by event.

The local stack includes event, payment, booking, and ticket issuance. Checkout saves the confirmation in the booking outbox. A separate booking relay publishes it to Redis, where the ticket worker picks it up and issues the ticket.

## Repository map

```text
seatly/
├── README.md                          # Project overview and conventions
├── .gitignore                         # Files excluded from Git
├── .gitattributes                     # Line endings and binary formats
├── .editorconfig                      # Editor settings
├── apps/                              # Customer applications
│   ├── README.md                      # Application index
│   └── seatly-web/README.md           # Customer booking UI
├── services/                          # Business services
│   ├── README.md                      # Service index
│   ├── event-service/README.md        # Events, seat availability, and holds
│   ├── booking-service/README.md      # Reservations, checkout, and relay
│   ├── payment-service/README.md      # Mock charges and voids
│   └── ticket-worker/README.md        # Ticket issuance and lookup
├── infra/                             # Machine and cloud provisioning
│   ├── README.md                      # Infrastructure index
│   ├── vagrant/README.md              # Local DEV machine
│   └── terraform/                     # AWS infrastructure
│       ├── README.md                  # Terraform roots
│       ├── bootstrap/README.md        # Remote state bucket
│       └── prod/README.md             # Production resources
├── deploy/                            # Workload deployment
│   ├── README.md                      # Deployment index
│   └── kubernetes/                    # K3s workload definitions
│       ├── base/README.md             # Shared workload settings
│       └── overlays/                  # Environment-specific settings
│           ├── dev/README.md          # Local DEV settings
│           └── prod/README.md         # AWS PROD settings
├── ops/                               # Platform operations
│   ├── README.md                      # Operations index
│   ├── monitoring/README.md           # Availability, dashboards, and alerts
│   ├── recovery/README.md             # Backup, restore, and drills
│   └── node/README.md                 # Host timers and boot-time tasks
├── data/                              # Business reporting pipeline
│   ├── README.md                      # Data pipeline index
│   ├── generator/README.md            # Synthetic bookings and control totals
│   ├── export/README.md               # Incremental batches and handoff
│   └── databricks/README.md           # Quality checks and daily sales
└── docs/                              # Project documentation (Documentation Guideline)
    ├── README.md                      # Documentation index
    ├── 01-brd.md … 04-technical-specification.md  # Planning documents
    ├── adr/README.md                  # Decision Records
    ├── diagrams/                      # Diagram sources (.mmd) and images (.svg)
    └── srs/SRS.md                     # Requirements specification and change log
```

## Service overview

| Service | Language | Data store | Responsibility |
| --- | --- | --- | --- |
| seatly-web | Vue 3 with Vite | Stateless UI | Browse events, reserve a seat, check out, and download a ticket. |
| event-service | PHP 8.3 with Laravel | PostgreSQL 16, `events_db` | Manage the catalogue, seat inventory, and time-limited holds. |
| booking-service | PHP 8.3 with Laravel | PostgreSQL 16, `bookings_db` | Coordinate reservations and checkout. The same image runs the booking relay, which publishes confirmations to Redis. |
| payment-service | Node.js 22 with Express | PostgreSQL 16, `payments_db` | Record mock charges and voids, including outcomes for retries. |
| ticket-worker | Python 3.12 | Redis 7 ticket records | Consume confirmations from Redis Streams, issue one ticket per booking, and serve private lookups. |

## Conventions

- Use GitHub Flow with branches named `feature/RM-<id>-<short-name>`, `fix/RM-<id>-<short-name>`, or `hotfix/RM-<id>-<short-name>`.
- Use `refs #<ticket_id> <summary>` for commit messages. Never rewrite pushed history.
- Tag releases `v1.0.x` and the final freeze `v1.0-final`.
- Never commit secrets. Store them in SSM Parameter Store under `/trainee-30248/seatly/...`.

## Required local tools

Version commands checked on 2026-12-03. The results describe the active workstation shell.

| Tool | Required | Found | OK? |
| --- | --- | --- | --- |
| Git | Recent | 2.55.0.windows.5 | Yes |
| PHP and Composer | 8.3.x and 2.x | Docker dev image | Host installation optional |
| Node.js and npm | Node 22.x | Docker image for Node workloads | Host installation optional |
| Python | 3.12.x | Docker image for Python workloads | Host installation optional |
| Docker CLI | Recent | 29.7.2 | Yes |
| Vagrant | Recent | 2.4.9 | Yes |
| Terraform | 1.x | 1.17.0 | Yes |
| kubectl | Recent | 1.36.1 | Yes |
| AWS CLI | 2.x | 2.38.1 | Yes |

## Run locally

Use Docker Desktop with Linux containers and Compose. Set the database credentials, Laravel keys, two Redis passwords, and a persistent ticket signing key in the ignored root `.env`. Follow the [event-service first-run instructions](services/event-service/README.md#run-seed-and-test) and [ticket-worker setup](services/ticket-worker/README.md#local-setup).

```powershell
docker compose up -d --build
docker compose exec event-service php artisan migrate --seed --force
curl.exe http://localhost:8080/api/events
```

The management listener is available at `http://127.0.0.1:8081/health`. PostgreSQL data persists in a named volume.

Open the app at http://localhost:8088. The `ingress` container routes `/api/events` and `/api/bookings` to the services and everything else to `seatly-web`, as the DEV Kubernetes ingress does. For UI work with hot reload, run `npm run dev` in `apps/seatly-web` instead (http://localhost:5173).

### Admin Control Center

The admin panel at http://localhost:8088/admin needs `ADMIN_API_TOKEN` in the root `.env` (64 hex characters from a secure generator such as `openssl rand -hex 32`; see `.env.example`). Compose passes it to event-service and booking-service; leaving it empty disables `/api/admin/*` with 503. Sign in with the same value. Recreate the two services after changing it: `docker compose up -d event-service booking-service`.

The ingress routes `/api/admin/events` and `/api/admin/venues` to event-service and `/api/admin/bookings` to booking-service (`deploy/local/ingress/nginx.conf`). The [DEV Kubernetes overlay](deploy/kubernetes/overlays/dev/README.md) implements the same three admin routes (FR-ADM-08). The web container's environment badge comes from `SEATLY_ENVIRONMENT` (`local`, `dev` or `prod`) at start-up, so the same image runs everywhere.

### Week 1 data-path smoke test

Use a synthetic booking in the running stack. Set up the [Terraform state bucket](infra/terraform/bootstrap/), [raw bucket and export role](infra/terraform/prod/) and [Databricks workspace](data/databricks/). The [export runbook](data/export/) sets up the local database role and runs the D3-02 smoke test. It saves dated controls, checksums, remote locations and the Databricks result under `data/out/evidence/`.

## Run from production images

`compose.prod.yaml` swaps every application service for its production image: multi-stage builds, UID `10001`, read-only root filesystem, private `/tmp` and no Linux capabilities. Ports, databases and Redis stay the same.

```powershell
docker compose -f compose.yaml -f compose.prod.yaml up -d --build
```

| Image | Base | Listens on |
| --- | --- | --- |
| `trainee-30248-seatly-event-service` | `php:8.3-fpm-alpine`, nginx, supervisord | `8080` API, `8081` management |
| `trainee-30248-seatly-booking-service` | `php:8.3-fpm-alpine`, nginx, supervisord | API mode `8080` and `8081`; relay mode `8081` |
| `trainee-30248-seatly-payment-service` | `node:22-alpine` without npm | `8081` |
| `trainee-30248-seatly-ticket-worker` | `python:3.12-alpine` without pip | `8081` |
| `trainee-30248-seatly-seatly-web` | `nginxinc/nginx-unprivileged:1.30-alpine` | `8080` app, `8081` management |

Production images do not run migrations on start-up. Run them as a separate step, as described in each service's "Production image" section. Return to the dev images with `docker compose up -d --build`.

See the [project documentation index](docs/).
