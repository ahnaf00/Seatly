<div align="center">

# Seatly

**Event ticketing on Kubernetes: browse events, hold a seat, pay, and receive a ticket.**

![Release](https://img.shields.io/badge/release-v1.0--final-1f6feb)
![Kubernetes](https://img.shields.io/badge/K3s-Kubernetes-326ce5?logo=kubernetes&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-ap--southeast--1-ff9900?logo=amazonaws&logoColor=white)
![Jenkins](https://img.shields.io/badge/CI%2FCD-Jenkins-d24939?logo=jenkins&logoColor=white)
![Terraform](https://img.shields.io/badge/IaC-Terraform-7b42bc?logo=terraform&logoColor=white)
![Prometheus](https://img.shields.io/badge/monitoring-Prometheus%20%7C%20Grafana-e6522c?logo=prometheus&logoColor=white)

</div>

---

Seatly is a microservice ticketing system. Customers browse events, reserve a seat, pay with a mock card and download a ticket. Every confirmed booking also feeds a daily sales report by event.

The platform runs the same container images in two environments:

- **DEV:** a local K3s virtual machine.
- **PROD:** a single-node K3s cluster on AWS.

A Jenkins pipeline builds each image once, scans it, and promotes it by digest. Monitoring, scheduled backups, rehearsed recovery and a data pipeline into Databricks complete the platform.

## Highlights

| Area | What is in place |
| --- | --- |
| **Reliable booking** | Seat holds, idempotent checkout and a transactional outbox, so each booking issues exactly one ticket. |
| **Build once, promote by digest** | DEV and PROD run byte-identical images. Trivy blocks Critical and High findings. |
| **Locked-down PROD** | No SSH and no open admin ports. Access is through AWS Systems Manager only, with IMDSv2, an encrypted volume and default-deny network policies. |
| **Observability** | Prometheus, Grafana, Alertmanager and an outside Blackbox probe. Metrics and filtered logs also go to Grafana Cloud. |
| **Recovery** | Nightly backups to S3 with checksums. A full PROD rebuild was rehearsed in 24 min 46 s with zero data loss. |
| **Data pipeline** | Incremental export to S3 and Databricks, then the Bronze, Silver and Gold layers, quality checks and a dashboard. |
| **Cost control** | PROD runs only in office hours on a scheduler. The standard month is projected at USD 16.23 against a USD 19.00 plan. |

## Screenshots

<table>
  <tr>
    <td width="50%"><a href="docs/images/app-events.png"><img src="docs/images/app-events.png" alt="Event list with three events on sale"></a></td>
    <td width="50%"><a href="docs/images/app-seat-map.png"><img src="docs/images/app-seat-map.png" alt="Seat map for one event with the seat form"></a></td>
  </tr>
  <tr>
    <td><b>Event list.</b> Events on sale, with live seat counts and prices.</td>
    <td><b>Seat map.</b> Sold seats are crossed out. A customer picks a free seat and holds it while paying.</td>
  </tr>
  <tr>
    <td><a href="docs/images/grafana-dev-prod.png"><img src="docs/images/grafana-dev-prod.png" alt="Grafana dashboard comparing DEV and PROD"></a></td>
    <td><a href="docs/images/prometheus-prod-targets.png"><img src="docs/images/prometheus-prod-targets.png" alt="Prometheus target health for PROD"></a></td>
  </tr>
  <tr>
    <td><b>Grafana.</b> Request and error rates per service, DEV and PROD side by side over the same time range.</td>
    <td><b>Prometheus.</b> Every PROD target is up: the services, the exporters, Traefik and the outside Blackbox probe.</td>
  </tr>
  <tr>
    <td><a href="docs/images/jenkins-artifacts.png"><img src="docs/images/jenkins-artifacts.png" alt="Jenkins job with build artifacts and test trend"></a></td>
    <td><a href="docs/images/gold-dashboard.png"><img src="docs/images/gold-dashboard.png" alt="Daily sales dashboard built on the Gold table"></a></td>
  </tr>
  <tr>
    <td><b>Jenkins.</b> Each build keeps its Trivy reports, image digests and manifests, next to the test trend.</td>
    <td><b>Daily sales.</b> The dashboard reads only the Gold table. Amounts are in minor units.</td>
  </tr>
</table>

Screenshots are from the DEV environment and the project's evidence. Owner labels are masked.

## Contents

1. [System context](#1-system-context)
2. [Use cases](#2-use-cases)
3. [Architecture](#3-architecture)
4. [Booking flow](#4-booking-flow)
5. [Data model](#5-data-model)
6. [Environments](#6-environments)
7. [CI/CD pipeline](#7-cicd-pipeline)
8. [Observability](#8-observability)
9. [Data pipeline](#9-data-pipeline)
10. [Backup and recovery](#10-backup-and-recovery)
11. [Security model](#11-security-model)
12. [Releases](#12-releases)
13. [Service level and cost](#13-service-level-and-cost)
14. [Known limitations](#14-known-limitations)
15. [Getting started](#15-getting-started)
16. [Repository layout](#16-repository-layout)
17. [Documentation](#17-documentation)
18. [Conventions](#18-conventions)
19. [Future high-availability design](#19-future-high-availability-design)

---

## 1. System context

![System context](docs/diagrams/01_system_context.svg)

Seatly sits between three groups:

- **Its users:** customers, administrators and the operator.
- **The services it uses:** AWS for hosting, storage, secrets and alerts; Grafana Cloud for hosted metrics and logs; Databricks for reporting.
- **Its delivery tools:** GitHub for source and Jenkins for CI/CD.

Customers reach the system only over HTTPS.

## 2. Use cases

![Use cases](docs/diagrams/02_use_cases.svg)

- **Customers** browse events, hold a seat, pay and fetch their ticket.
- **Administrators** manage events, venues and bookings through the Admin Control Center.
- **The operator** releases, monitors, backs up and restores the platform.

## 3. Architecture

![Container architecture](docs/diagrams/03_container_architecture.svg)

Traefik ingress terminates TLS on port 443. It routes `/api/events` to event-service, `/api/bookings` to booking-service, and everything else to the web app.

Each service owns its own logical database in one PostgreSQL 16 instance. Redis 7 carries the confirmation stream and the ticket records.

| Service | Stack | Data store | Responsibility |
| --- | --- | --- | --- |
| `seatly-web` | Vue 3, Vite | none | Customer booking UI and the Admin Control Center. |
| `event-service` | PHP 8.3, Laravel | PostgreSQL, `events_db` | Catalogue, seat inventory and time-limited holds. |
| `booking-service` | PHP 8.3, Laravel | PostgreSQL, `bookings_db` | Reservations, checkout and the transactional outbox. |
| `booking-relay` | Same image as booking-service | PostgreSQL, `bookings_db` | Publishes the outbox to Redis, reconciles stuck bookings and expires holds (`FOR UPDATE SKIP LOCKED`). |
| `payment-service` | Node.js 22, Express | PostgreSQL, `payments_db` | Mock charges and voids, with idempotent retries. |
| `ticket-worker` | Python 3.12 | Redis 7 | Reads `seatly:booking.confirmed` as consumer group `tickets`, issues one ticket per booking, then acknowledges the message. |
| PostgreSQL 16 | StatefulSet | Persistent volume | One instance with three logical databases. |
| Redis 7 | StatefulSet | AOF persistence | `maxmemory 256mb` with `noeviction`, so stream data is never dropped silently. |

**Two ports per service:**

- **Port 8080** is the public API. The ingress routes it.
- **Port 8081** is for management: `/health`, `/ready`, `/metrics` and `/internal/*`. The ingress never routes it, so only the cluster can reach those endpoints.

## 4. Booking flow

### Sequence

![Booking sequence](docs/diagrams/04_booking_sequence.svg)

1. **Reserve.** event-service places a time-limited hold on the seat, and booking-service creates a `PENDING` booking.
2. **Check out.** The request needs a Bearer token and an `Idempotency-Key`. payment-service charges under the key `charge:{booking_id}`, so a retry can never charge twice.
3. **Confirm.** The seat becomes `SOLD`. In one database transaction, the booking becomes `CONFIRMED` and an outbox row is written.
4. **Publish.** The relay adds the outbox event to the Redis stream with `XADD`.
5. **Issue.** ticket-worker reads the event with `XREADGROUP`, writes `ticket:{booking_id}`, then sends `XACK`.
6. **Fetch.** `GET` on the ticket returns `202 Accepted` until the ticket exists, then returns the ticket.

### Booking states

![Booking state machine](docs/diagrams/05_booking_state.svg)

- A booking starts as `PENDING`. It ends as `CONFIRMED`, `FAILED` or `EXPIRED`.
- The reconciler resolves any booking still `PENDING` after two minutes.
- The final states never change.

## 5. Data model

Each service owns its own schema, and no service reads another service's tables. Services share data only through their APIs or the Redis stream.

| `events_db` | `bookings_db` | `payments_db` |
| :---: | :---: | :---: |
| ![events_db ERD](docs/diagrams/06a_erd_events_db.svg) | ![bookings_db ERD](docs/diagrams/06b_erd_bookings_db.svg) | ![payments_db ERD](docs/diagrams/06c_erd_payments_db.svg) |
| Venues, events, seats and seat holds | Bookings, outbox events and export watermarks | Payments and ledger entries |

## 6. Environments

| | DEV | PROD |
| --- | --- | --- |
| **Host** | Vagrant VirtualBox Ubuntu VM (about 4 vCPU, 8 GiB) | One EC2 `t3a.medium` (2 vCPU, 4 GiB) with 30 GB of encrypted gp3 storage |
| **Cluster** | K3s, namespace `seatly-dev` | K3s, namespace `seatly-prod` |
| **Images** | Private registry on the DEV VM | Amazon ECR, pulled by digest |
| **Access** | Local | AWS Systems Manager only. No SSH. |
| **Schedule** | On demand | Monday to Friday, 09:00–18:00 (EventBridge Scheduler) |

### DEV

![DEV deployment](docs/diagrams/07_deployment_dev.svg)

The DEV VM hosts:

- the K3s workloads;
- Jenkins, which polls the repository;
- the private image registry;
- the monitoring stack: Prometheus, Grafana, Alertmanager and Blackbox.

The monitoring stack runs outside both clusters, so it keeps watching PROD when PROD is unhealthy.

### PROD node

![PROD deployment](docs/diagrams/14_deployment_prod.svg)

The same Kustomize base runs in PROD, with a PROD overlay on top:

- Secrets come from SSM Parameter Store. K3s encrypts them at rest.
- Grafana Alloy ships metrics and filtered logs to Grafana Cloud.

### AWS network

![AWS network](docs/diagrams/08_aws_network.svg)

The instance sits in a public subnet, behind a security group:

- The only inbound rule is port 443, and only from approved CIDR ranges.
- Ports 22, 6443, 5432 and 6379 are closed.

Terraform defines all of it:

- the network and the instance;
- the ECR repositories;
- the S3 buckets for backups, raw exports and Terraform state;
- CloudWatch Logs (kept 7 days) and an alarm that emails through SNS;
- the EventBridge stop and start schedules.

## 7. CI/CD pipeline

![CI/CD pipeline](docs/diagrams/09_cicd_pipeline.svg)

The `Jenkinsfile` builds every image once. DEV and PROD then deploy the same digest. Nothing is rebuilt for PROD.

| # | Stage | Purpose |
| --- | --- | --- |
| 1 | Checkout | Fetch the commit and record the revision. |
| 2 | Tests | Run each service's test suite. |
| 3 | Build once | Build every image a single time. |
| 4 | Trivy gate | Fail the build on any Critical or High finding without an approved exception. |
| 5 | Publish and preserve manifests | Push to the DEV registry and keep the rendered manifests. |
| 6 | DEV deploy | Roll out to `seatly-dev`. |
| 7 | DEV smoke and digest trace | Run the end-to-end booking test and confirm the running digests match the build. |
| 8 | PROD release decision | Decide whether this commit is a release, using the rules below. |
| 9 | PROD preflight | Check PROD health, capacity and access before any change. |
| 10 | PROD promote to ECR | Copy the tested digests to ECR. |
| 11 | PROD release record | Record the version, commit and digests. |
| 12 | PROD approval | Wait for approval when a person started the release. |
| 13 | PROD deploy over SSM | Apply the overlay through Systems Manager, then verify the rollout. |
| 14 | Rollback | Preflight, approval, and a manual rollback over SSM when needed. |

**Release rules**

- **Automatic release:** a commit on `main` that carries exactly one `v1.0.<n>` tag, Monday to Friday, from 09:10 to before 14:30. A green DEV run is the standing approval.
- **Manual run:** the operator must type the exact revision within 30 minutes.
- **On failure:** PROD rolls back automatically to the last good digest.
- **The `v1.0-final` tag** marks the freeze and never starts a release.

## 8. Observability

![Monitoring](docs/diagrams/11_monitoring.svg)

| Signal | How it is collected |
| --- | --- |
| **Availability (official measure)** | The Blackbox exporter probes the public HTTPS endpoint from outside PROD every minute. |
| **PROD metrics** | DEV Prometheus scrapes PROD through an SSM tunnel to the K3s API proxy, using a read-only service account. |
| **Hosted metrics** (since v1.0.13) | Alloy sends PROD metrics to Grafana Cloud Prometheus. Six hosted alert rules run there, including `SeatlyProdTelemetryDown`. |
| **Logs** (since v1.0.14) | Alloy sends filtered, masked logs to Grafana Cloud Loki, kept 14 days. CloudWatch Logs is the 7-day store of record. |
| **Alerts** | Alertmanager on DEV, and a CloudWatch alarm that emails through SNS. |

## 9. Data pipeline

![Data pipeline](docs/diagrams/10_data_pipeline.svg)

1. **16:30:** the `scheduled-export` CronJob writes new confirmed bookings to a spool on the node.
2. **16:50:** a host timer sends the batch to the raw S3 bucket and to a Databricks Unity Catalog Volume.
3. **Verify:** both copies are checked against their checksums. Only then does the watermark advance and the Databricks job start.
4. **Databricks:**
   - **Bronze** holds the raw batch.
   - **Silver** masks personal data and merges on `booking_id`.
   - Five **quality checks** run.
   - **Gold** holds daily sales by event and feeds a dashboard.

   A failure sends an email.

## 10. Backup and recovery

![Backup and recovery](docs/diagrams/12_backup_recovery.svg)

At 17:30 a host job backs up:

- each database, with `pg_dump`;
- the database roles;
- a copy of the Redis RDB file.

The files go to the backup bucket in S3 with checksums. `ops/recovery/` holds the backup, restore and verification scripts. It also holds a Jenkins job that rebuilds PROD.

**Targets:**

- **Recovery time (RTO):** 60 minutes or less.
- **Data loss (RPO):** 9 hours or less.

| Drill (December 2026) | Result |
| --- | --- |
| Isolated restore (21 Dec) | 10 s. 21 bookings, payments and tickets restored; all 6 checksums matched. |
| Pod kill (21 Dec) | Recovered in about 6 s. |
| Database restart (21 Dec) | Recovered in about 13 s. |
| Node reboot (21 Dec) | Recovered in about 89 s. |
| **Full PROD rebuild (22 Dec)** | **24 min 46 s** in total. Browsing was back at 14 min 0 s. **No data lost.** |

## 11. Security model

- **Hardened images.** Multi-stage builds run as non-root UID `10001`, with a read-only root filesystem, a private `/tmp` and no Linux capabilities.
- **Scan gate.** Trivy blocks Critical and High findings. An exception must record an owner, a due date and a compensating control.
- **Network.** Kubernetes network policies deny all traffic by default and allow only named flows. Management port 8081 is never exposed.
- **Access.** No SSH. The operator reaches PROD through Systems Manager sessions only. The instance enforces IMDSv2.
- **Secrets.** Stored in SSM Parameter Store, synced into Kubernetes Secrets and encrypted at rest by K3s. No secret is ever committed.
- **Data protection.** The EBS volume and the S3 buckets are encrypted. Personal data is masked in the Silver layer and in shipped logs.

The decision records in [`docs/adr/`](docs/adr/) explain these choices.

## 12. Releases

| Tag | Commit | Meaning |
| --- | --- | --- |
| `v1.0.0` | `a8ac6f3` | First release. |
| `v1.0.14` | `419c200` | Last release deployed to PROD (Jenkins build 70, 23 Dec 2026). |
| `v1.0-final` | `b5c51db` | Freeze tag. It marks the commit with the corrected release declaration. |

The [release declaration](docs/09-release-declaration.md) records the release identity, the measured results and the open items at the freeze.

## 13. Service level and cost

**Availability** is measured by the outside probe on 17–18 December 2026.

| Measure | Value |
| --- | --- |
| Objective | 99.00 % |
| Measured | 77.52 % (1,628 of 2,100 probes) |
| Result | **Not met.** Missing probes are counted as failures. |

**Cost** in USD:

| Period | Planned | Actual |
| --- | --- | --- |
| 1–21 Dec | | 4.1333 (billed) |
| 1–23 Dec | 14.32 | 5.8348 (estimated) |
| Standard month | 19.00 | 16.23 (projected) |

The [cost report](docs/08-cost-report.md) has the breakdown.

## 14. Known limitations

| Limitation | Effect or plan |
| --- | --- |
| The public certificate is self-signed. | Browsers show a warning. A real domain and ACM are part of the HA design. |
| The pipeline has no secret scan. | Secrets are kept out of the repository by policy and by `.gitignore` only. |
| The Alloy image has 3 High findings. | An approved exception covers them until 2027-01-31. |
| The daily synthetic data generator is not implemented. | Exports use real bookings from the stack. |
| The outside probe stops when DEV is off. | Those minutes count as failures, which lowers the measured availability. |
| Running pods keep old credentials after a rotation. | Restart the affected pods after each rotation. |
| The backup bucket has no expiry rule. | Old backups must be removed by hand. |

## 15. Getting started

**Prerequisites:**

- Docker Desktop (Linux containers) with Compose
- Git
- For the DEV and PROD environments: Vagrant, Terraform 1.x, kubectl and AWS CLI v2

**Setup:**

1. Copy `.env.example` to `.env`.
2. Fill in:
   - the database credentials;
   - the Laravel keys;
   - the Redis passwords;
   - the ticket signing key;
   - `ADMIN_API_TOKEN`.
3. Never commit `.env`.

```powershell
docker compose up -d --build
docker compose exec event-service php artisan migrate --seed --force
curl.exe http://localhost:8080/api/events
```

| URL | What |
| --- | --- |
| http://localhost:8088 | Web app, through the local ingress |
| http://localhost:8088/admin | Admin Control Center (sign in with `ADMIN_API_TOKEN`) |
| http://127.0.0.1:8081/health | Management health check |

**Production images locally:** these run with the same hardening as PROD.

```powershell
docker compose -f compose.yaml -f compose.prod.yaml up -d --build
```

Production images do not run migrations on start-up. Run them as a separate step; each service README explains how.

**Further guides:**

- **DEV:** [`infra/vagrant/`](infra/vagrant/) and [`deploy/kubernetes/overlays/dev/`](deploy/kubernetes/overlays/dev/)
- **PROD:** [`infra/terraform/`](infra/terraform/) and the [runbook](docs/06-runbook.md)

## 16. Repository layout

![Repository structure](docs/diagrams/13_repo_structure.svg)

```text
seatly/
├── apps/seatly-web/          Vue customer UI and Admin Control Center
├── services/                 event, booking, payment and ticket-worker services
├── deploy/
│   ├── local/                Compose ingress configuration
│   └── kubernetes/           Kustomize base, dev, prod and prod-export overlays, scripts
├── infra/
│   ├── vagrant/              DEV virtual machine
│   └── terraform/            Terraform state bootstrap and PROD resources
├── ops/
│   ├── monitoring/           Prometheus, Alertmanager, Blackbox, Grafana
│   ├── recovery/             Backup, restore, verification and PROD rebuild job
│   └── node/                 Host timers for the export hand-off
├── data/                     Generator, export and Databricks pipeline
├── docs/                     Project documents, decision records and diagrams
├── Jenkinsfile               CI/CD pipeline
├── compose.yaml              Local development stack
└── compose.prod.yaml         Local run of the hardened production images
```

## 17. Documentation

| Document | Version |
| --- | --- |
| [Business requirements](docs/01-brd.md) | 1.2 |
| [Work breakdown structure](docs/02-wbs.md) | 1.2 |
| [Project plan](docs/03-project-plan.md) | 1.4 |
| [Technical specification](docs/04-technical-specification.md) | 1.14 |
| [Runbook](docs/06-runbook.md) | 0.9 |
| [Recovery](docs/07-recovery.md) | 0.5 |
| [Cost report](docs/08-cost-report.md) | 0.4 |
| [Release declaration](docs/09-release-declaration.md) | 1.0 |
| [Software requirements specification](docs/srs/SRS.md) | 1.4 |

**Decision records:**

| ADR | Decision |
| --- | --- |
| [0001](docs/adr/0001-php-service-image.md) | PHP service production image |
| [0002](docs/adr/0002-jenkins-ci-user.md) | Jenkins CI user with an access key |
| [0003](docs/adr/0003-production-access-model.md) | Production access model |
| [0004](docs/adr/0004-images-and-scan.md) | Images, scan gate and release by digest |
| [0005](docs/adr/0005-monitoring-placement.md) | Monitoring outside PROD |
| [0006](docs/adr/0006-recovery-backups.md) | Recovery backups |
| [0007](docs/adr/0007-kubernetes-distribution.md) | Kubernetes distribution |

Every diagram in [`docs/diagrams/`](docs/diagrams/) has two files:

- an editable Mermaid source (`.mmd`);
- a rendered image (`.svg`).

## 18. Conventions

- **Branching:** GitHub Flow. Name branches `feature/RM-<id>-<short-name>`, `fix/RM-<id>-<short-name>` or `hotfix/RM-<id>-<short-name>`.
- **Merging:** every change reaches `main` through a pull request.
- **Commit messages:** `refs #<ticket_id> <summary>`.
- **History:** never rewrite pushed history.
- **Tags:** releases are `v1.0.<n>`; the freeze is `v1.0-final`.
- **Secrets:** never commit them. They live in SSM Parameter Store under the project prefix.

## 19. Future high-availability design

This design is documented but **not built**:

- three K3s server nodes across three Availability Zones;
- an Application Load Balancer with an ACM certificate;
- Amazon RDS Multi-AZ in place of in-cluster PostgreSQL;
- ElastiCache in place of in-cluster Redis;
- one NAT gateway per zone.

The [technical specification](docs/04-technical-specification.md) describes it.
