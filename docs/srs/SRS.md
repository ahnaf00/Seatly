# Seatly — Software Requirements Specification & Requirements Justification

| Field | Value |
| --- | --- |
| Document ID | SEATLY-SRS-001 |
| Version | 1.4 — Booking export watermark read permission <span class="cr">CR-26</span> |
| Date | Sunday 6 December 2026 (v1.3: 6 December; v1.2: 5 December; v1.1: 2 December) <span class="cr">CR-26</span> |
| Project | Seatly (`seatly`) — Category 9 Event Ticketing — BJIT Academy YSD Batch 6 DevOps Final Project |
| Owner / author | Ahnaf Anan (`trainee-30248`) |
| Approver | Engineering lead (client representative) |
| Standard | Structured after ISO/IEC/IEEE 29148:2018 (Software Requirements Specification) |
| Status | **For review — no application code is written until this SRS is approved** |
| Related baseline | `docs/01-brd.md`, `docs/02-wbs.md`, `docs/03-project-plan.md`, `docs/04-technical-specification.md` <span class="cr">CR-24</span> |
| Change register | `docs/srs/SRS_Change_Log.md` · v1.0 and v1.1 archived in `docs/srs/archive/`; from v1.2 each version is a Git tag `srs-v<version>` <span class="cr">CR-24</span> |

### Revision history

| Version | Date | Author | Change |
| --- | --- | --- | --- |
| 1.0 | 2 Dec 2026 | trainee-30248 | First full SRS. Derived from the five Final Project PDFs, the OpsFlow handbook and the Phase 1 baseline. |
| 1.1 | 2 Dec 2026 | trainee-30248 | Architecture and design review before coding: change requests CR-01…CR-21 (booking-flow correctness, data model, service shape, platform decisions). Each change is tagged `CR-nn` in the text and registered in the SRS Change Log. |
| 1.2 | 5 Dec 2026 | trainee-30248 | CR-24: revised official schedule (19 working days; Checkpoint 4 and final freeze Thu 24 Dec 17:00; presentation Mon 28 or Tue 29 Dec; no feature freeze) and the new Documentation Guideline (Markdown documents 01–09 under `docs/`, replacing the self-imposed PDF guides). SRS moved to `docs/srs/` in the repository. |
| 1.3 | 6 Dec 2026 | trainee-30248 | CR-25: adds the admin control center (FR-ADM-01…08: token-protected admin APIs in event-service and booking-service, admin UI) and FR-WEB-09 (navigation with a runtime environment badge, and My Tickets). Interface rows IR-16…IR-22. Redmine Story #660660. |
| 1.4 | 6 Dec 2026 | trainee-30248 | CR-26: DR-DATA-01 adds `SELECT` on `export_watermarks` to the `export_ro` grant, which the incremental export (PLT-MH8-01) needs to read its last bound. Found while implementing D3-02. Redmine Task #659613. |

---

## 1. Introduction

### 1.1 Purpose

This document specifies **what** Seatly and its platform must do, **why** each requirement exists, and **how** each one will be proven. It is the single agreed reference for:

- the engineering lead, who accepts checkpoints;
- the trainee, who builds and defends the platform;
- any engineer who must operate, fix or rebuild Seatly later (Must-have 10).

It refines the Phase 1 baseline. The BRD says *what the client needs*. The Technical Specification v1 says *how it will work*. This SRS turns both into **numbered, testable requirements** and links each one to its source and to the checkpoint where it is proven.

### 1.2 Scope

**Seatly** is a small but realistic event-ticketing product. A customer:

1. browses events;
2. reserves a seat, which is held for a limited time;
3. pays with a mock payment;
4. receives a digital ticket with a QR code.

The product exists to exercise a **production-grade DevOps platform**:

- two environments, both reproducible from code;
- Kubernetes;
- a gated CI/CD pipeline with security scanning and promotion by digest;
- observability with an SLO;
- backup and recovery drills;
- security;
- a daily data pipeline into Databricks;
- cost control;
- a complete handover pack.

**In scope:**

- the booking journey (4 services, a web UI and a background worker);
- DEV on a Vagrant VM and PROD on one AWS EC2 node;
- the Jenkins pipeline;
- monitoring;
- backups and drills;
- the daily data report;
- the documentation and evidence required by the Handbook.

**Out of scope** ([HB] §1.3, [BRD]):

- real payments and real customer data;
- paid domains, certificates or third-party services;
- a second PROD node or high availability (described as a future roadmap only);
- product features beyond what the platform tests need.

**Scoring principle** ([HB] §9): application features carry **0 marks**. Platform reliability, automation, security, data, documentation and delivery discipline carry **100 marks**. Every functional requirement below is therefore kept minimal and exists to exercise a platform capability.

### 1.3 Definitions, acronyms and abbreviations

| Term | Meaning |
| --- | --- |
| CP1–CP4 | Checkpoints 1–4: Fri 4 Dec, Fri 11 Dec, Fri 18 Dec, Thu 24 Dec 2026 |
| DEV / PROD | Test copy on a local Vagrant VM / live system on AWS EC2 |
| K3s | Lightweight, CNCF-conformant Kubernetes distribution (single binary) |
| Digest | Immutable SHA-256 identifier of an OCI image manifest (`sha256:…`) |
| Hold | Time-limited exclusive claim on one seat for one booking |
| Outbox | Table written in the same DB transaction as a state change, then relayed to a message broker |
| Idempotency key | Client-supplied key. A repeated request with the same key returns the first stored result. |
| SLI / SLO | Service Level Indicator (measured) / Objective (target) |
| RTO / RPO | Recovery Time Objective (time to restore service) / Recovery Point Objective (data that could be lost) |
| Bronze / Silver / Gold | Medallion layers: raw as-is / cleaned and typed / business aggregates |
| UC Volume | Databricks Unity Catalog Volume (governed file storage) |
| SSM | AWS Systems Manager (Session Manager, Parameter Store) |
| SG | AWS Security Group (stateful virtual firewall) |
| DR-n | Decision Record n (problem, options, decision, why, consequences) |
| MoSCoW | Priority: **M**ust / **S**hould / **C**ould / **W**on't (this time) |
| minor units | Integer currency subunits (e.g. 1 250 = 12.50). Avoids floating-point money errors. |

### 1.4 References

| Tag | Document | Authority |
| --- | --- | --- |
| [HB] | `YSD6_DevOps_Final_Project_Handbook.pdf` (December 2026 update) — engagement, §3 application rules, §4 ten Must-haves, §5–10 <span class="cr">CR-24</span> | **Primary** |
| [DT] | `YSD6_DevOps_Final_Project_Deliverables_and_Timeline.pdf` (4 pp., December 2026 update) — dates, checkpoints, final freeze, holidays <span class="cr">CR-24</span> | **Primary** |
| [DG] | `YSD6_DevOps_Final_Project_Documentation_Guideline.pdf` (2 pp.) — required documents, contents, file names, versions and due dates <span class="cr">CR-24</span> | **Primary** |
| [AWS] | `YSD6_DevOps_Final_Project_AWS_Guideline.pdf` (2 pp.) — access, naming, tags, limits, services, cost | **Primary** |
| [DE] | `YSD6_DevOps_Final_Project_Data_Engineering_Guideline.pdf` (2 pp.) — Must-have 8 with Databricks Free Edition | **Primary** |
| [RM] | `YSD6_DevOps_Final_Project_Redmine_Guideline.pdf` (2 pp.) — hierarchy, ticket and logging rules | **Primary** |
| [OF] | `Project_Handbook.pdf` (OpsFlow, 39 pp.) — process blueprint, used only where it does not conflict with the Primary documents | Secondary |
| [AG] | `AGENTS.md` — trainer-assigned values (region `ap-southeast-1`, CIDR `10.15.0.0/16`) and project guardrails | Assignment |
| [BRD] [PP] [TS] [WBS] | `docs/01-brd.md`, `docs/03-project-plan.md`, `docs/04-technical-specification.md`, `docs/02-wbs.md` <span class="cr">CR-24</span> | Phase 1 baseline |

### 1.5 Document conventions

- **"shall"** marks a binding requirement. **"should"** marks a recommendation. **"may"** marks an option.
- **ID format:**

  | Prefix | Covers |
  | --- | --- |
  | `FR-<COMP>-nn` | Functional |
  | `IR-nn` | Interface |
  | `DR-DATA-nn` | Data |
  | `NFR-<CAT>-nn` | Non-functional |
  | `PLT-MHx-nn` | Platform, by Must-have x |
  | `AWS-nn`, `DAT-nn`, `PM-nn` | Guideline rules |

- **Verification methods:**

  | Code | Method |
  | --- | --- |
  | **T** | Test (automated or scripted) |
  | **D** | Demonstration (live) |
  | **I** | Inspection (code, configuration, console read-only, document) |
  | **A** | Analysis (measurement or calculation) |

- **Checkpoint** is the gate where the requirement is first proven. Later checkpoints may re-verify it.
- **`CR-nn`** tags text added or changed in v1.1. The SRS Change Log gives the reason, the before/after and the verification for each one.
- Values marked *(proposal)* are targets to agree with the lead at CP1 and measure later. The as-built values go in the final Technical Specification v2 ([TS]).

---

## 2. Overall Description

### 2.1 Product perspective — system context

Seatly is a new, self-contained product written by the trainee (selection sheet: "own code", [HB] §3.2). Its only external dependencies are:

- GitHub, for source;
- AWS, for PROD, the image registry, state, backups, secrets and alarms;
- Databricks Free Edition, for the daily report;
- Redmine, for planning and evidence;
- email, for alerts.

![Figure 2-1 System context](../diagrams/01_system_context.svg)

*Figure 2-1 — System context. Seatly is the system of interest. Arrows show the main information flows.*

### 2.2 Product functions (summary)

| # | Function | Realised by |
| --- | --- | --- |
| F1 | Browse events, venues and seat availability | `seatly-web`, `event-service` |
| F2 | Reserve a seat with a time-limited exclusive hold | `booking-service` → `event-service` |
| F3 | Mock checkout that can be retried safely (idempotent) | `booking-service` → `payment-service` |
| F4 | Asynchronous ticket issuance (reference + QR) | `booking-service` outbox → Redis Stream → `ticket-worker` |
| F5 | Ticket retrieval and booking status | `seatly-web` → `booking-service` → `ticket-worker` |
| F6 | Daily synthetic activity | `data/generator` |
| F7 | Daily export → S3 raw → Databricks → checked report | `data/export`, `data/databricks` |
| F8 | Health, readiness, metrics and structured logs on every deployable | all services |
| F9 | Build, scan, promote and roll back by digest | `Jenkinsfile` |
| F10 | Backup, restore, scheduled start/stop and rebuild | `ops/recovery`, `infra/terraform`, `infra/vagrant` |

### 2.3 User classes and characteristics

| User class | Description | Main needs | Interface |
| --- | --- | --- | --- |
| Customer | Synthetic shopper using a desktop browser | Fast, correct booking. Never double-sold. Retry-safe payment. | Seatly web UI (HTTPS) |
| Ticketing operations | Client staff watching sales health | Pending vs confirmed counts, ticket backlog and ticket age | Grafana dashboard |
| Business reviewer | Client manager | Trustworthy daily sales totals, and to be told when data is wrong | Databricks AI/BI dashboard and email |
| Platform operator / engineering lead | Runs, releases and recovers the platform. Approves releases. | Approval gate, dashboards, alerts, runbook, rebuild | Jenkins, Grafana, SSM, runbook |
| Scheduler / generator | Automated actor | Create daily activity and exports without a human | CronJobs, EventBridge |

### 2.4 Operating environment

| Item | DEV | PROD |
| --- | --- | --- |
| Host | Vagrant Ubuntu LTS VM on the trainee workstation (Windows 11), ~4 vCPU / 8 GiB *(proposal, measure)* | One EC2 `t3a.medium` (2 vCPU, 4 GiB), `ap-southeast-1`, gp3 ≤ 30 GB |
| Kubernetes | K3s single node, namespace `seatly-dev` | K3s single node, namespace `seatly-prod` |
| Also hosts | Jenkins, private DEV registry, Prometheus, Grafana, Alertmanager | Workloads only (monitoring lives outside PROD) |
| Access | Host-only network from the workstation | HTTPS 443 from approved CIDRs. Administration only via SSM. |
| Data | Synthetic, independent | Synthetic, independent (nothing is copied from DEV) |
| Client | Modern Chromium or Firefox that trusts the project's private CA | Same |

### 2.5 Design and implementation constraints

| ID | Constraint | Source |
| --- | --- | --- |
| C-01 | At least 4 independent business services plus a customer UI. Each service keeps its own data. At least 2 storage engines. Services call each other directly. At least one background job. More than one programming language. | [HB] §3.1 |
| C-02 | Single AWS region `ap-southeast-1`. VPC `10.15.0.0/16`. | [AWS] p.1, [AG] |
| C-03 | Exactly one `t3a.medium`, gp3 ≤ 30 GB. No EKS, RDS, NAT Gateway, Elastic IP or Load Balancer. | [AWS] p.1 |
| C-04 | Everything built from code. Console clicks count as defects. | [HB] §6.2, [AWS] p.1 |
| C-05 | Name `trainee-30248-seatly-<type>-<role>[-<nn>]` and 5 mandatory tags. Permissions boundary on every custom role. | [AWS] pp.1–2 |
| C-06 | 4 GiB RAM for K3s plus all PROD workloads → one PostgreSQL StatefulSet (3 logical DBs, separate logins) and one Redis (`maxmemory 256mb`). | [AG], [TS] |
| C-07 | Databricks Free Edition, push model through the Files API. Limits: one 2X-Small warehouse, ≤ 5 concurrent tasks, daily quota. | [DE] pp.1–2 |
| C-08 | One private GitHub repo. Every commit references a Redmine ticket. Never rewrite pushed history. | [HB] §5.1 |
| C-09 | Fixed calendar, 19 working days: CP1 4 Dec, CP2 11 Dec, CP3 18 Dec, CP4 and final freeze Thu 24 Dec 17:00 (no feature freeze), final presentation Mon 28 or Tue 29 Dec. Holidays 16 and 25 Dec. <span class="cr">CR-24</span> | [DT] |
| C-10 | No paid third-party services, domains or certificates. | [HB] §1.3 |
| C-11 | Individual work. AI is allowed, but every line must be explainable. | [HB] §10 |

### 2.6 Assumptions and dependencies

| ID | Assumption / dependency | Impact if false | Owner / when |
| --- | --- | --- | --- |
| AS-01 | Region `ap-southeast-1` and CIDR `10.15.0.0/16` are the trainer-assigned values. Neither appears in the PDFs. | Terraform variables change. Nothing else changes. | Confirm with lead before the first `terraform apply` (D3) |
| AS-02 | The workstation can run an 8 GiB VM alongside the host OS | Reduce the DEV VM to 6 GiB and move Jenkins agents to on-demand | D5 measurement |
| AS-03 | A personal Databricks Free Edition account is available with the trainee's own email | CP1 data smoke test is blocked → raise `BLOCKED:` the same day | D2–D3 |
| AS-04 | The lead agrees the service window (working hours) and the 99% SLO | SLO window and targets are re-baselined | CP1 |
| AS-05 | A private CA is acceptable for demo TLS. Browsers are pre-configured to trust it. | Fall back to HTTP on 80 from approved CIDRs only, recorded as a risk | CP1 |
| AS-06 | The auto-assigned public IPv4 changes at every start (no EIP) | Entry-point and certificate checks after each start are automated | Design rule NFR-AVL-03 |
| AS-07 | The Day 1 repository and tickets exist as recorded (#659081–#659086) | Re-plan in Redmine and report honestly | D2 |
| AS-08 | The DEV VM (Blackbox, Prometheus) runs, and the workstation's public IP is in the approved CIDRs, for the whole service window. <span class="cr">CR-17</span> | Missing probes count against the SLO. Each gap is recorded as an instrumentation incident (NFR-AVL-01). | Operator, every service day |

---

## 3. Functional Requirements

### 3.1 Use cases

![Figure 3-1 Use cases](../diagrams/02_use_cases.svg)

*Figure 3-1 — Use-case model. UC-01…UC-06 are application use cases. UC-07…UC-14 are platform use cases that carry the marks.*

### 3.2 End-to-end booking flow

![Figure 3-2 Booking sequence](../diagrams/04_booking_sequence.svg)

*Figure 3-2 — Booking sequence in three parts. (1) Reserve: a seat hold, or `409` if the seat is taken. (2) Checkout: approved → confirm; declined → release the hold and return `402`; approved but the hold already expired (`409`) → void the charge, mark `EXPIRED`, release. (3) Asynchronous issuance: outbox relay `XADD` → `XREADGROUP` → write `ticket:{booking_id}` then `XACK`. The ticket lookup returns `200` when issued, `202` while still pending. v1.1: the hold returns the price snapshot, the booking saves the payment outcome before confirm, and the payment key is `charge:{booking_id}`.* <span class="cr">CR-01</span> <span class="cr">CR-04</span> <span class="cr">CR-05</span>

![Figure 3-3 Booking state machine](../diagrams/05_booking_state.svg)

*Figure 3-3 — Booking state machine. A booking becomes `CONFIRMED` only when the payment and the seat agree. `EXPIRED` has two causes: the hold expired before checkout (no charge), or the payment was approved but the seat confirm returned `409` (charge voided). Terminal states never change. A retry returns the stored outcome. v1.1 adds the reconciler and the expiry-sweep paths.* <span class="cr">CR-01</span> <span class="cr">CR-03</span>

### 3.3 Customer web UI — `seatly-web` (Vue 3 + Vite)

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-WEB-01 | The UI shall list on-sale events with title, venue, date/time and price. | M | T, D | CP1 |
| FR-WEB-02 | The UI shall show a seat map for an event with each seat's availability (available / held / sold). | M | T, D | CP1 |
| FR-WEB-03 | The UI shall let the customer select one available seat and enter a synthetic name and email to create a reservation. It shall show the hold expiry countdown. | M | T, D | CP1 |
| FR-WEB-04 | The UI shall let the customer pay with a mock card. The card token `tok_decline` shall produce a decline. Any other token shall approve. | M | T, D | CP1 |
| FR-WEB-05 | The UI shall generate **one** `Idempotency-Key` per booking checkout and keep it, with the booking access token, in `sessionStorage`. It shall re-use the key on every retry, so a double-click or refresh never charges twice. <span class="cr">CR-04</span> | M | T | CP1 |
| FR-WEB-06 | The UI shall show the booking status (`PENDING`, `CONFIRMED`, `FAILED`, `EXPIRED`). After confirmation it shall show and let the customer download the ticket reference and QR code, polling until the ticket is issued. | M | T, D | CP1 |
| FR-WEB-07 | The UI shall be served as static files by a non-root web server (e.g. `nginx-unprivileged`). It shall call APIs only through same-origin `/api/*` paths, with no hard-coded hosts. | M | I | CP2 |
| FR-WEB-08 | The web runtime shall expose `/health`, `/ready` and `/metrics` privately on the management port `8081` (not through the ingress). `/metrics` may come from an exporter sidecar. <span class="cr">CR-09</span> | M | T | CP2 |
| FR-WEB-09 | The UI shall provide top navigation (Events, My Tickets, Admin), an API reachability indicator and an environment badge read at runtime from `/config.json` (never baked into the build, so one image serves DEV and PROD). My Tickets shall list the bookings held in the current tab's session and re-read each with its own token. <span class="cr">CR-25</span> | S | T, D | CP2 |

### 3.4 Event service — `event-service` (Laravel, `events_db`)

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-EVT-01 | The service shall own venues, events, seats and seat holds. No other service shall write to `events_db`. | M | I | CP1 |
| FR-EVT-02 | The service shall provide public read APIs for events, event detail and seat availability. | M | T | CP1 |
| FR-EVT-03 | The service shall create a seat hold for `(event_id, seat_id, booking_id)` with a TTL (default 10 min *(proposal)*). It shall use a transactional claim plus a unique constraint, so that **at most one active hold or sale exists per event/seat**. In the same transaction it shall first mark any lapsed hold on that seat (`HELD` and `expires_at < now()`) as `EXPIRED`, so an expired hold never blocks a new claim. The response shall return `hold_id`, `expires_at` and the authoritative `price_minor`, `currency`, `event_title` and `starts_at`. <span class="cr">CR-02</span> <span class="cr">CR-05</span> | M | T (concurrency test) | CP1 |
| FR-EVT-04 | Repeating a hold request for the same `booking_id` shall return the existing hold (idempotent). A different booking requesting a held or sold seat shall get `409 Conflict`. | M | T | CP1 |
| FR-EVT-05 | The service shall confirm a hold to `SOLD` only if it is still `HELD` and not expired. Otherwise it shall return `409`. | M | T | CP1 |
| FR-EVT-06 | The service shall release a hold on request. Seat availability (IR-03) shall treat a `HELD` row past `expires_at` as available. A periodic cleanup (Kubernetes CronJob) may mark lapsed holds `EXPIRED`, but correctness shall not depend on it. <span class="cr">CR-02</span> | M | T | CP1 |
| FR-EVT-07 | Seed data (venues, events, seats) shall be created by migrations/seeders. Nothing is entered by hand. | M | I | CP1 |

### 3.5 Booking service — `booking-service` (Laravel, `bookings_db`)

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-BKG-01 | The service shall create a booking in `PENDING` after a successful seat hold. It shall store the price, currency, event title and start time returned by `event-service`, never values sent by the client. It shall return the booking ID (UUID) and a booking access token: 256 random bits, shown once, stored only as a SHA-256 hash. <span class="cr">CR-05</span> <span class="cr">CR-10</span> | M | T | CP1 |
| FR-BKG-02 | Checkout shall store the client `Idempotency-Key` and a hash of the request, then call `payment-service` with the booking ID, the stored amount and the server-derived key `charge:{booking_id}`. It shall save `payment_id` and the payment outcome on the booking **before** it confirms the hold with `event-service`. <span class="cr">CR-01</span> <span class="cr">CR-04</span> | M | T | CP1 |
| FR-BKG-03 | The service shall set `CONFIRMED` **and** insert a `booking.confirmed` outbox row in **one database transaction**. | M | T, I | CP1 |
| FR-BKG-04 | An outbox relay shall publish unpublished rows to the Redis Stream `seatly:booking.confirmed` and mark them published. It shall retry until successful, so no confirmation is lost if Redis is down. | M | T (Redis down) | CP2 |
| FR-BKG-05 | On payment decline the service shall release the hold and set `FAILED`. No ticket shall ever be issued for `FAILED`. | M | T | CP1 |
| FR-BKG-06 | If the hold has expired after an approved payment, the service shall void the charge, record the outcome, release the reservation and set `EXPIRED`. | M | T | CP1 |
| FR-BKG-07 | A repeated checkout with the same key, or a retry on a terminal booking, shall return the **stored outcome** without new side effects. The same key with a different request body shall get `422`. <span class="cr">CR-04</span> | M | T | CP1 |
| FR-BKG-08 | The service shall reconcile bookings left `PENDING` after a timeout (default 2 min *(proposal)*): look up the charge by booking (IR-13); if approved, confirm the hold → `CONFIRMED` + outbox, otherwise void the charge → `EXPIRED`. Raised from Should to **Must**: pod-kill and rollback drills hit the window between charge and confirm. <span class="cr">CR-01</span> | M | T (kill between charge and confirm) | CP2 |
| FR-BKG-09 | The service shall return the ticket for a `CONFIRMED` booking by calling the private `ticket-worker` lookup. While issuance is in progress it shall return `202 Accepted`. | M | T | CP1 |
| FR-BKG-10 | The service shall expose business metrics: bookings by status, checkout latency, outbox lag. These feed the operations dashboard (UC-06). | M | T | CP3 |
| FR-BKG-11 | All booking API reads shall require the booking access token. Unauthenticated access to other customers' bookings shall be impossible (no IDOR). The token is sent as `Authorization: Bearer`, never in a URL, and compared in constant time. <span class="cr">CR-10</span> | M | T | CP4 |
| FR-BKG-12 | The service shall mark a `PENDING` booking `EXPIRED` once `hold_expires_at` has passed and no approved payment exists: lazily on read or checkout, and by a periodic sweep. Operations counts shall therefore never show stale `PENDING` bookings. <span class="cr">CR-03</span> | M | T | CP1 |
| FR-BKG-13 | The service shall provide a `republish` command that re-sends `booking.confirmed` for `CONFIRMED` bookings without a ticket. It is the primary ticket-recovery path after a Redis loss, a stream trim or a restore. <span class="cr">CR-11</span> | M | T, D | CP2 |
| FR-BKG-14 | The background loops (outbox relay FR-BKG-04, reconciler FR-BKG-08, expiry sweep FR-BKG-12) shall run in a separate Deployment `booking-relay` (same image, 1 replica). They shall claim rows with `FOR UPDATE SKIP LOCKED`, so no loop runs twice and none competes with API pods. <span class="cr">CR-08</span> | M | I, T | CP2 |

### 3.6 Payment service — `payment-service` (Node.js / Express, `payments_db`)

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-PAY-01 | The service shall accept **one mock charge per booking/idempotency key**. It shall return the stored outcome on retry (HTTP 200 with the original body). Concurrent duplicates are resolved by `INSERT … ON CONFLICT DO NOTHING` followed by a read, never by a 5xx. <span class="cr">CR-04</span> | M | T | CP1 |
| FR-PAY-02 | The service shall approve or decline deterministically from the mock card token (`tok_decline` → `DECLINED`). It shall never process real card data. | M | T | CP1 |
| FR-PAY-03 | The service shall store amounts as integer minor units with an ISO-4217 currency code. Every charge and void shall be written to an append-only ledger. | M | T, I | CP1 |
| FR-PAY-04 | The service shall void an approved charge exactly once (idempotent). | M | T | CP1 |
| FR-PAY-05 | The service shall be reachable only inside the cluster (no ingress route). | M | I, T | CP2 |

### 3.7 Ticket worker — `ticket-worker` (Python)

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-TKT-01 | The worker shall consume `seatly:booking.confirmed` through consumer group `tickets` (`XREADGROUP`). | M | T | CP1 |
| FR-TKT-02 | The worker shall generate a **stable** ticket reference (HMAC of the booking ID; the key is a secret in SSM and must survive restores) and store `ticket_ref` and `issued_at` in `ticket:{booking_id}`. The QR code is rendered from `ticket_ref` on each lookup, not stored. <span class="cr">CR-11</span> | M | T | CP1 |
| FR-TKT-03 | The worker shall write the ticket **before** `XACK`. Re-processing the same message shall produce the same ticket, giving **exactly one ticket per booking**. | M | T (crash between write and ack) | CP2 |
| FR-TKT-04 | The worker shall reclaim abandoned pending messages (`XAUTOCLAIM` after an idle timeout). | M | T | CP2 |
| FR-TKT-05 | The worker shall log a structured "confirmation sent" record (notification simulated). | M | I | CP1 |
| FR-TKT-06 | The worker shall serve, on the management port `8081`, the private HTTP lookup `GET /internal/tickets/{booking_id}`, plus `/health`, `/ready` (Redis reachable, consumer group present) and `/metrics` (backlog length, ticket age). <span class="cr">CR-09</span> | M | T | CP1 |
| FR-TKT-07 | The worker shall issue a ticket within **60 s** of confirmation for a healthy synthetic checkout. | M | A | CP3 |

### 3.8 Common service requirements (all deployables)

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-CMN-01 | Every deployable shall expose `/health` (liveness: process OK) and `/ready` (readiness: can serve or consume, including required local dependencies). These, `/metrics` and every `/internal/*` route shall be served on a separate management port (`8081`) that no Ingress references. The public port serves public routes only. <span class="cr">CR-09</span> | M | T | CP1 |
| FR-CMN-02 | Every deployable shall expose `/metrics` in Prometheus exposition format with at least request count/latency/error (RED) or job metrics. | M | T | CP1 |
| FR-CMN-03 | Every deployable shall log structured JSON to stdout with `ts`, `level`, `service`, `env`, `revision`, `correlation_id`, `msg`. It shall never log tokens, passwords, card tokens or customer PII. | M | I, T | CP1 |
| FR-CMN-04 | A correlation ID (`X-Correlation-Id`, generated if absent) shall be passed across REST calls and stream messages. The booking ID links logs, messages and the report. | M | T | CP2 |
| FR-CMN-05 | Each service shall have automated unit and integration tests, run by the pipeline. | M | T | CP1 |
| FR-CMN-06 | All configuration shall come from environment variables or mounted secrets (12-factor). The same image shall run in DEV and PROD. | M | I | CP2 |
| FR-CMN-07 | Service-to-service calls shall use timeouts and bounded retries with backoff. A downstream failure shall return a clear error, not hang. | S | T | CP2 |

### 3.9 Synthetic activity generator — `data/generator`

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-GEN-01 | The generator shall run once per working day (Kubernetes CronJob during service hours). It shall create synthetic bookings through the **public API journey**, with a known mix of approved/declined/expired outcomes. | M | T, D | CP1 |
| FR-GEN-02 | The generator shall record expected daily totals (count and sum of confirmed bookings), which are later reconciled against the report. | M | T | CP3 |
| FR-GEN-03 | The generator shall use synthetic identities only (no real names or emails). | M | I | CP1 |

### 3.10 Admin control center — `/api/admin/*` and `seatly-web` `/admin` <span class="cr">CR-25</span>

Serves the *ticketing operations* user class (§2). All admin data comes from real records; nothing is simulated.

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| FR-ADM-01 | Every `/api/admin/*` route shall require `Authorization: Bearer <ADMIN_API_TOKEN>`, compared in constant time. A missing or wrong token returns 401; an unset or shorter-than-32-character token disables the admin API with 503. The token comes only from the environment and is never logged, stored server-side or put in a URL. | M | T | CP2 |
| FR-ADM-02 | event-service shall list all events in every status with venue and seat counts (total, available, held, sold), computed with the same availability rule as IR-03, and return any event's seats. | M | T | CP2 |
| FR-ADM-03 | event-service shall create an event (title, start time in the future, `price_minor`, currency, `DRAFT` or `ON_SALE`) at an existing venue, reusing its seats, or at a new venue with a generated layout of at most 10 sections and 500 seats, in one transaction, and list venues with seat counts. | M | T | CP2 |
| FR-ADM-04 | booking-service shall list bookings newest first, filtered by status and event, paginated (default 20, maximum 100), with the email masked and without name, raw email, token hash, idempotency key or request hash. | M | T | CP2 |
| FR-ADM-05 | booking-service shall summarise booking counts by status and confirmed mock sales per currency in integer minor units. | M | T | CP2 |
| FR-ADM-06 | booking-service shall return one booking's lifecycle (timestamps, payment status) and its confirmation outbox state (published time, attempts, correlation ID, or none when not recorded). | M | T | CP2 |
| FR-ADM-07 | The UI shall provide an admin area behind a token gate (token held only in `sessionStorage`) with an overview, events and inventory (including event creation and a seat-map inspector), a bookings monitor with an order inspector, and a system status page. Planned platform tools are labelled as planned, never shown as live. | M | T, D | CP2 |
| FR-ADM-08 | Admin routes shall exist only under `/api/admin/*` on the public port (never on the management port `8081`), and the ingress shall route `/api/admin/events` and `/api/admin/venues` to event-service and `/api/admin/bookings` to booking-service. Existing customer routes and responses shall not change. | M | T, I | CP2 |

---

## 4. External Interface Requirements

### 4.1 User interface

| Screen | Route | Content |
| --- | --- | --- |
| Event list | `/` | Cards: title, venue, date, price, "Choose seats" |
| Seat map | `/events/:id` | Grid by section/row, availability colours, hold form (name, email) |
| Checkout | `/bookings/:id/checkout` | Amount, mock card selector, hold countdown, Pay |
| Booking & ticket | `/bookings/:id` | Status badge. When `CONFIRMED`: ticket reference, QR, download. |

UI rules: responsive, accessible labels and contrast (WCAG 2.1 AA intent). Errors are shown in plain language (seat taken, payment declined, hold expired).

### 4.2 Logical / container architecture

![Figure 4-1 Container architecture](../diagrams/03_container_architecture.svg)

*Figure 4-1 — Containers, synchronous REST calls, asynchronous stream and data ownership. The same manifests run in `seatly-dev` and `seatly-prod`. v1.1: `booking-relay` runs the background loops, and internal routes use the management port 8081.* <span class="cr">CR-08</span> <span class="cr">CR-09</span>

### 4.3 REST API catalogue

All APIs use JSON over HTTP inside the cluster. TLS terminates at the ingress. Errors follow `application/problem+json` (`type`, `title`, `status`, `detail`, `correlation_id`). Public routes are exposed by the ingress. `/internal/*`, `/health`, `/ready` and `/metrics` are **never** routed by the ingress. They listen on the management port `8081`, and NetworkPolicy lets only the documented callers reach it. <span class="cr">CR-09</span>

| ID | Service | Method & path | Exposure | Purpose / key responses |
| --- | --- | --- | --- | --- |
| IR-01 | event | `GET /api/events` | Public | List on-sale events → 200 |
| IR-02 | event | `GET /api/events/{id}` | Public | Event + venue → 200 / 404 |
| IR-03 | event | `GET /api/events/{id}/seats` | Public | Seat availability → 200 |
| IR-04 | event | `POST /internal/holds` | Internal | `{event_id, seat_id, booking_id, ttl_s}` → 201 `{hold_id, expires_at, price_minor, currency, event_title, starts_at}` / 200 (same booking) / 409 <span class="cr">CR-05</span> |
| IR-05 | event | `POST /internal/holds/{id}/confirm` | Internal | → 200 SOLD / 409 expired or lost |
| IR-06 | event | `POST /internal/holds/{id}/release` | Internal | → 200 (idempotent) |
| IR-07 | booking | `POST /api/bookings` | Public | `{event_id, seat_id, customer{name,email}}` → 201 `{id, status:PENDING, hold_expires_at, access_token}` / 409 |
| IR-08 | booking | `GET /api/bookings/{id}` | Public + `Authorization: Bearer` token <span class="cr">CR-10</span> | → 200 booking / 401 / 404 |
| IR-09 | booking | `POST /api/bookings/{id}/checkout` | Public + token + `Idempotency-Key` | `{card_token}` → 200 CONFIRMED / 402 FAILED / 409 EXPIRED (repeat → stored outcome) / 422 key reused with a different body <span class="cr">CR-04</span> |
| IR-10 | booking | `GET /api/bookings/{id}/ticket` | Public + token | → 200 ticket / 202 issuing / 409 not confirmed |
| IR-11 | payment | `POST /internal/charges` | Internal + `Idempotency-Key: charge:{booking_id}` <span class="cr">CR-04</span> | `{booking_id, amount_minor, currency, card_token}` → 201 APPROVED / 402 DECLINED / 200 replay |
| IR-12 | payment | `POST /internal/charges/{id}/void` | Internal | → 200 VOIDED (idempotent) |
| IR-13 | payment | `GET /internal/charges/{id}`, `GET /internal/charges/by-booking/{booking_id}` | Internal | → 200 / 404. The by-booking lookup serves the reconciler. <span class="cr">CR-01</span> |
| IR-14 | ticket-worker | `GET /internal/tickets/{booking_id}` | Internal | → 200 `{ticket_ref, qr_svg, issued_at}` / 404. `qr_svg` is rendered on read. <span class="cr">CR-11</span> |
| IR-15 | all | `GET /health`, `GET /ready`, `GET /metrics` | Private, port `8081` (Prometheus, probes) <span class="cr">CR-09</span> | 200 / 503; Prometheus text |
| IR-16 | event | `GET /api/admin/events` | Public + admin token <span class="cr">CR-25</span> | All events with seat counts → 200 / 401 / 503 |
| IR-17 | event | `GET /api/admin/events/{id}/seats` | Public + admin token <span class="cr">CR-25</span> | Seats of any event → 200 / 404 |
| IR-18 | event | `GET /api/admin/venues` | Public + admin token <span class="cr">CR-25</span> | Venues with seat counts → 200 |
| IR-19 | event | `POST /api/admin/events` | Public + admin token <span class="cr">CR-25</span> | Event at an existing or new venue → 201 / 422 |
| IR-20 | booking | `GET /api/admin/bookings` | Public + admin token <span class="cr">CR-25</span> | Paginated bookings, masked email → 200 |
| IR-21 | booking | `GET /api/admin/bookings/summary` | Public + admin token <span class="cr">CR-25</span> | Counts by status, confirmed sales → 200 |
| IR-22 | booking | `GET /api/admin/bookings/{id}` | Public + admin token <span class="cr">CR-25</span> | Lifecycle and outbox state → 200 / 404 |

### 4.4 Message contract — Redis Stream

| Item | Specification |
| --- | --- |
| Stream | `seatly:booking.confirmed`, trimmed with `MAXLEN ~ 10000` (the outbox in `bookings_db` remains the durable source of truth; lost or trimmed messages are re-sent with `republish`, FR-BKG-13) <span class="cr">CR-11</span> |
| Producer | `booking-service` outbox relay, running in the `booking-relay` Deployment <span class="cr">CR-08</span>, Redis ACL user `booking_producer` (`XADD` on this stream only) |
| Consumer | Group `tickets`, consumer `ticket-worker-<pod>`, ACL user `ticket_worker` (`XREADGROUP`, `XACK`, `XAUTOCLAIM`, `HSET/HGETALL ticket:*`) |
| Fields | `message_id` (uuid), `type`=`booking.confirmed`, `schema_version`=`1`, `booking_id`, `event_id`, `seat_id`, `amount_minor`, `currency`, `confirmed_at` (UTC ISO-8601), `correlation_id` |
| Semantics | At-least-once delivery plus an idempotent consumer, giving an effectively-once ticket |
| Versioning | Additive fields only within `schema_version` 1. A breaking change needs a new version and a dual-read period. |

### 4.5 Software and communication interfaces

| Interface | Protocol | Notes |
| --- | --- | --- |
| Browser → ingress | HTTPS 443 (TLS 1.2+) | Private CA. Approved source CIDRs only (SG + optional ingress allow-list). |
| Service → PostgreSQL | TCP 5432 in cluster | One login per DB. Default `CONNECT` revoked from `PUBLIC`. |
| Service → Redis | TCP 6379 in cluster | ACL users. `requirepass` disabled for the default user. |
| Jenkins → PROD K3s API | SSM port-forward to 6443 | Namespace-scoped ServiceAccount token. 6443 is never public. |
| Prometheus → PROD metrics | One SSM port-forward to 6443 | Kubernetes service discovery through the API-server proxy with a read-only ServiceAccount. Target-down alert when the tunnel drops. <span class="cr">CR-15</span> |
| Export job → S3 / Databricks | HTTPS 443 | A host systemd timer assumes the export role (raw bucket write + token read); pods hold no AWS credentials. Databricks Files API PUT. <span class="cr">CR-12</span> |
| EC2 → AWS APIs | HTTPS 443 outbound | SSM agent, ECR pull, CloudWatch agent, S3 |

---

## 5. Data Requirements

### 5.1 Logical data model

**`events_db`** — owned by `event-service`

![Figure 5-1 events_db](../diagrams/06a_erd_events_db.svg)

*Figure 5-1 — events_db. A partial unique index on `seat_holds(event_id, seat_id) WHERE status IN ('HELD','SOLD')` enforces one active claim. A lapsed `HELD` row is marked `EXPIRED` inside the claim transaction before the insert.* <span class="cr">CR-02</span>

**`bookings_db`** — owned by `booking-service`

![Figure 5-2 bookings_db](../diagrams/06b_erd_bookings_db.svg)

*Figure 5-2 — bookings_db. No cross-database foreign keys: references to other services are by ID only. v1.1 adds the event/price snapshot, `payment_status`, `confirmed_at`, `checkout_request_hash` and microsecond timestamps.* <span class="cr">CR-01</span> <span class="cr">CR-04</span> <span class="cr">CR-05</span> <span class="cr">CR-06</span> <span class="cr">CR-07</span>

**`payments_db`** — owned by `payment-service`

![Figure 5-3 payments_db](../diagrams/06c_erd_payments_db.svg)

*Figure 5-3 — payments_db. Unique `idempotency_key` and unique `booking_id` enforce one charge per booking. The key is server-derived: `charge:{booking_id}`.* <span class="cr">CR-04</span>

**Redis keys:** `seatly:booking.confirmed` (stream) · `ticket:{booking_id}` (hash: `ticket_ref`, `issued_at`; the QR is rendered on read <span class="cr">CR-11</span>) · no TTL on tickets. Persistence: AOF `everysec` plus RDB snapshot.

### 5.2 Data requirements

| ID | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- |
| DR-DATA-01 | Each logical DB shall have its own login with privileges on its own DB only. A cross-DB login attempt shall fail (tested). The export login `export_ro` has `SELECT` on `bookings` and `SELECT`/`INSERT`/`UPDATE` on `export_watermarks` only. The watermark read supplies the next incremental bound. <span class="cr">CR-07</span> <span class="cr">CR-26</span> | M | T | CP2 |
| DR-DATA-02 | Money shall be stored as integer minor units plus currency. Floats are forbidden for money. | M | I | CP1 |
| DR-DATA-03 | All tables shall carry `created_at`/`updated_at` (UTC, `timestamptz` with microsecond precision, e.g. Laravel `timestampsTz(6)`). `bookings.updated_at` is indexed for the incremental export. <span class="cr">CR-07</span> | M | I | CP1 |
| DR-DATA-04 | Schema changes shall be versioned migrations and backward-compatible for one release (expand → migrate → contract), so rollback is safe. | M | I, T | CP3 |
| DR-DATA-05 | Only synthetic data shall be used in every environment. DEV data is never copied to PROD. | M | I | CP2 |
| DR-DATA-06 | `bookings.confirmed_at` shall be set once, in the transaction that sets `CONFIRMED`. Daily sales count bookings by `confirmed_at` converted to the business date in **Asia/Dhaka**. <span class="cr">CR-06</span> | M | T | CP1 |

### 5.3 Data classification and retention

| Data | Class | Where | Handling | Retention |
| --- | --- | --- | --- | --- |
| Customer name, email | PII (synthetic) | `bookings_db`, raw export | Never logged. Dropped or masked **before Silver**. | DB: life of env. Raw: until handover destroy. |
| Booking access token | Secret | `bookings_db` (hash only) | SHA-256 of a 256-bit random value (a slow hash is unnecessary for a high-entropy token and would cost CPU on every poll). Plain value shown once. <span class="cr">CR-10</span> | Life of env |
| Mock card token | Confidential (mock) | `payments_db` | Mock only. Never real PAN. | Life of env |
| Booking, payment, ticket records | Business | DBs, Redis, backups | Backed up daily, encrypted at rest | Backups: 14 days *(proposal)* / until destroy |
| Raw daily exports | Business (immutable) | S3 `…-s3-data-raw`, UC Volume | Never edited or deleted (versioning on) | Until handover destroy |
| Application logs | Operational | stdout → CloudWatch | No PII or secrets | **7 days** |
| Secrets (DB passwords, Redis ACL, Databricks token, ticket HMAC key, intermediate CA key; the root CA key stays offline) <span class="cr">CR-11</span> <span class="cr">CR-16</span> | Secret | SSM Parameter Store SecureString | Injected at runtime, never in Git, images or logs | Rotated on leak |

---

## 6. Non-Functional Requirements

| ID | Category | Requirement | Pri | Verify | CP |
| --- | --- | --- | --- | --- | --- |
| NFR-PERF-01 | Performance | p95 latency of public API calls shall be ≤ 500 ms at 5 concurrent synthetic users on PROD *(proposal)*. | S | A | CP3 |
| NFR-PERF-02 | Capacity | All PROD workloads plus K3s shall fit in 4 GiB with **zero OOMKills** during checkout plus a rolling update plus a backup. Node available memory shall stay ≥ 10% *(proposal)*. | M | A | CP2/CP3 |
| NFR-PERF-03 | Capacity | Every container shall declare CPU/memory requests and limits based on measurement. PHP worker counts shall be bounded. Starting values: php-fpm `pm=static` with a small fixed pool; PostgreSQL `max_connections ≈ 40`, `shared_buffers = 128MB`. The budget includes `booking-relay`, one CronJob at a time and one surge pod (Fig 7-2). <span class="cr">CR-19</span> | M | I | CP2 |
| NFR-AVL-01 | Availability | SLI = successful 1-minute synthetic browse probes ÷ scheduled probes during service hours. SLO = **99%** *(proposal)*. Missing samples count as failures or as a documented instrumentation incident. | M | A | CP3 |
| NFR-AVL-02 | Availability | Rolling updates shall cause **0 failed probes** (maxUnavailable 0, maxSurge 1, readiness-gated). | M | T, D | CP3 |
| NFR-AVL-03 | Availability | After every EC2 start or reboot, K3s, storage, secrets, workloads and tunnels shall recover with **no manual step**. Entry point and certificate are verified automatically, including fresh ECR pull credentials and a server certificate for the new public IP. <span class="cr">CR-13</span> <span class="cr">CR-16</span> | M | D | CP2 |
| NFR-REL-01 | Reliability | Ticket issuance ≤ 60 s for a healthy checkout. Exactly one ticket per confirmed booking. | M | T, A | CP3 |
| NFR-REL-02 | Recovery | Full PROD rebuild plus restore, **RTO ≤ 60 min** *(proposal)*, measured from loss to a successful end-to-end probe. | M | A, D | CP4 |
| NFR-REL-03 | Recovery | **RPO ≤ 1 scheduled working day** (daily backup before stop). Measured as the newest verified recovered transaction. | M | A | CP4 |
| NFR-REL-04 | Resilience | Pod kill, DB restart and EC2 reboot shall each recover automatically. Each is timed and recorded. | M | D, A | CP4 |
| NFR-SEC-01 | Security | No secrets in Git, images, manifests, Terraform state, Jenkins output or evidence. Gitleaks or equivalent scan passes. | M | I, T | CP4 |
| NFR-SEC-02 | Security | Images shall be minimal, multi-stage, non-root (`runAsNonRoot`, read-only root FS where feasible, dropped capabilities). | M | I | CP2 |
| NFR-SEC-03 | Security | Trivy gate: no unapproved Critical/High findings. Exceptions are time-limited with owner and compensating control in the triage table. | M | T | CP3 |
| NFR-SEC-04 | Security | Public exposure limited to 443 from approved CIDRs. 22, 6443, 5432, 6379, Jenkins, Grafana and metrics are closed publicly. | M | I, T | CP2 |
| NFR-SEC-05 | Security | Least privilege per stage: node role, pipeline role, export role, backup role, scheduler role. Each has a tested denied action. | M | T | CP4 |
| NFR-OBS-01 | Observability | Grafana shall show for both environments: RED per service, readiness, pod restarts, PostgreSQL/Redis health, worker backlog, ticket age. | M | D | CP3 |
| NFR-OBS-02 | Observability | Alerts for availability and for collector/tunnel loss shall be proven in both firing and resolved state. | M | D | CP3 |
| NFR-MNT-01 | Maintainability | The monorepo layout (§9) shall be stable. Each component has a README (purpose, run, test, config). Code is linted in CI. | M | I | CP2 |
| NFR-MNT-02 | Maintainability | Every important choice has a Decision Record (problem, options, decision, why, consequences). | M | I | CP4 |
| NFR-PRT-01 | Portability | DEV and PROD use the same images (by digest) and the same Kustomize base. Only overlays differ. | M | I | CP2 |
| NFR-PRT-02 | Portability | Images are built for `linux/amd64` (matches `t3a.medium`). | M | I | CP2 |
| NFR-CST-01 | Cost | Monthly PROD estimate ≈ **USD 19** at 20 days × 8 h ([PP]). Cost Explorer is checked ≥ twice a week and recorded. | M | A | CP4 |
| NFR-CST-02 | Cost | EC2 is stopped outside service hours, at weekends and on holidays (16 and 25 Dec) automatically. | M | D | CP2 |
| NFR-USE-01 | Usability | A first-time user can complete a booking in ≤ 5 screens without instructions. | C | D | CP1 |

---

## 7. Platform (DevOps) Requirements

Each Must-have from [HB] §4 is decomposed into testable platform requirements. The **Justification** column records why the requirement exists. §10 explains the technology choices.

### 7.1 MH1 — A live system and a test copy (CP2)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH1-01 | DEV shall run on a Vagrant Ubuntu VM on the trainee workstation with single-node K3s (`seatly-dev`). | [HB] §4 #1 requires DEV on a local VM, so changes are tried there first. | D |
| PLT-MH1-02 | PROD shall run on the single assigned `t3a.medium` in `ap-southeast-1` with K3s (`seatly-prod`). | [HB] §4 #1, [AWS] limits. | D |
| PLT-MH1-03 | DEV and PROD shall have independent configuration, credentials and data. A synthetic booking succeeds in each. | Prevents test actions from corrupting live data ([OF] env separation). | D |

![Figure 7-1 DEV deployment](../diagrams/07_deployment_dev.svg)

*Figure 7-1 — DEV deployment. One Vagrant VM holds K3s (`seatly-dev`), the delivery tools (Jenkins, private DEV registry) and the monitoring stack (Prometheus, Grafana, Alertmanager, Blackbox), all outside PROD. Images are copied to ECR by digest. PROD is reached only through SSM.*

![Figure 7-2 PROD deployment](../diagrams/14_deployment_prod.svg)

*Figure 7-2 — PROD node memory budget (proposal). Planned limits total ≈ 2.4 GiB (services ≈ 2.1 GiB + `booking-relay` 128 Mi + one CronJob slot 128 Mi) against a 2.6 GiB target, leaving about 0.6 GiB for one surge pod. The CronJobs (generator, export, backup dump) run one at a time; AWS uploads run as host timers. Values are measured on D9 and recorded in Technical Specification v2.* <span class="cr">CR-08</span> <span class="cr">CR-12</span> <span class="cr">CR-19</span>

### 7.2 MH2 — Nothing built by hand (CP2; timed at CP4)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH2-01 | `vagrant destroy -f && vagrant up` shall rebuild DEV fully: K3s, Jenkins, registry and monitoring. | [HB] §4 #2: someone else can rebuild from the instructions. | D |
| PLT-MH2-02 | All AWS resources shall be created by Terraform with remote state in `trainee-30248-seatly-s3-iac-state` (encrypted, versioned, locked). The backend is created by a separate `bootstrap` root. | [AWS] p.1 ("never by hand"). Remote state enables safe re-runs and handover. | I, D |
| PLT-MH2-03 | EC2 bootstrap (cloud-init/user-data) shall install K3s and its dependencies with no manual SSH. | A manual step is a defect ([HB] §6.2). | D |
| PLT-MH2-04 | Kubernetes objects shall be defined in `deploy/kubernetes` (Kustomize base + overlays) and applied by the pipeline or bootstrap. | Same definitions in both environments give parity. | I |
| PLT-MH2-05 | `terraform plan` immediately after `apply` shall show no changes (no drift). | Proves state equals reality. | T |

### 7.3 MH3 — Containers on Kubernetes (CP2)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH3-01 | All 5 deployables, PostgreSQL and Redis shall run as containers on K3s in both environments. | [HB] §4 #3. | D |
| PLT-MH3-02 | Stateless services shall use Deployments (≥ 2 replicas where memory allows). PostgreSQL and Redis shall use StatefulSets with PVCs. | Survive a pod loss. Keep data across restarts. | I, D |
| PLT-MH3-03 | Every workload shall have liveness and readiness probes and requests/limits. | Self-healing plus scheduler fit in 4 GiB ([OF]). | I |
| PLT-MH3-04 | A database pod restart shall keep the same booking retrievable. | Proves persistence ([BRD] MH3). | D |
| PLT-MH3-05 | The K3s `servicelb` shall be disabled. The Traefik ingress listens on the host. No cloud LB is used. | [AWS] forbids a Load Balancer. | I |
| PLT-MH3-06 | ECR pull credentials (12-hour tokens) shall be refreshed at every boot and on a timer, through the K3s image credential provider or a timer that rewrites `registries.yaml`. <span class="cr">CR-13</span> | The node is stopped overnight, so the token has always expired at start. Without a refresh the first restarted pod cannot pull its image. | D |

### 7.4 MH4 — Safe, automatic releases (CP3)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH4-01 | Jenkins (in DEV, not internet-facing) shall poll Git and run: checkout → tests → build → Trivy gate → DEV deploy + smoke → ECR copy → tag/approval → PROD deploy → verify → rollback on failure. | [HB] §4 #4: no manual steps except approval. | D |
| PLT-MH4-02 | Each changed service shall be built **once**. DEV and PROD shall run the **same digest**. ECR digest = DEV digest (verified). | "The same build that passed DEV" ([HB] §4 #4). | T, I |
| PLT-MH4-03 | The pipeline shall stop on any test failure or on unapproved Critical/High Trivy findings. Triage table archived. | "Security-checked" ([HB] §4 #4). | T |
| PLT-MH4-04 | PROD deploy shall require a `v1.0.x` tag **and** manual approval in Jenkins. | Client approval is the only manual step. | D |
| PLT-MH4-05 | A failed PROD verification shall automatically restore the previous digest with **zero failed probes**. A manual rollback job also exists. | "Rolled back without downtime". | D |
| PLT-MH4-06 | Credentials shall live only in the Jenkins credential store. Pipeline history is retained as evidence. | Security plus evidence ([OF]). | I |
| PLT-MH4-07 | ECR repositories: `trainee-30248-seatly-ecr-<service>`, scan-on-push enabled, lifecycle policy keeps the last N images. | Naming rule plus cost control. | I |

![Figure 7-3 CI/CD](../diagrams/09_cicd_pipeline.svg)

*Figure 7-3 — CI/CD: build once, promote by digest, `v1.0.x` tag plus approval gate. Every failed gate stops the pipeline; Trivy findings go to triage; a rejected approval means not released. A failed PROD verification rolls back automatically to the previous good digest and raises an alert. A manual rollback job is also available.*

### 7.5 MH5 — We know before customers do (CP3)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH5-01 | Prometheus, Grafana and Alertmanager shall run **outside PROD** (on DEV) and scrape DEV and PROD (PROD through one SSM tunnel to the K3s API, using Kubernetes service discovery and the API-server proxy with a read-only ServiceAccount). <span class="cr">CR-15</span> | A collector on the only PROD node would die with it ([TS] DR-4). | D |
| PLT-MH5-02 | Blackbox probes shall run every 1 min against the PROD and DEV customer entry points. They are the SLI source. | Customer-perspective measure. | A |
| PLT-MH5-03 | Alerts: availability (repeated probe failure), target/tunnel down, pod crash-loop, high memory. Delivered by email. Firing **and** resolved proven. | [HB] §4 #5: "alerted when something breaks". | D |
| PLT-MH5-04 | CloudWatch: EC2 metrics, application log group with **7-day** retention, status-check **auto-recovery alarm** → SNS → email. | Independent signal when the node itself fails. | D, I |
| PLT-MH5-05 | Measured SLI vs agreed SLO reported for a defined window (numerator, denominator, missing data). | "Agree a service level you measure". | A |
| PLT-MH5-06 | No Container Insights and no paid observability tools. Metrics endpoints are never public. | Cost and security rules ([OF], [AWS]). | I |

![Figure 7-4 Monitoring](../diagrams/11_monitoring.svg)

*Figure 7-4 — Monitoring topology. Prometheus, Grafana, Alertmanager and Blackbox run on the DEV VM. They scrape DEV directly and PROD through one SSM tunnel to the K3s API (API-server proxy <span class="cr">CR-15</span>), and Blackbox probes the PROD entry point every minute. Alerts go to email. CloudWatch is the independent path for the PROD node: logs (7-day retention), metrics and the status-check alarm → SNS → email.*

### 7.6 MH6 — Data safe, failures rehearsed (CP4)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH6-01 | A daily backup **after the service window closes and before the stop**, when no traffic or generator runs (a natural quiesce that replaces an application-level write freeze): `pg_dump` per DB plus roles, Redis RDB, checksums and UTC timestamp → `trainee-30248-seatly-s3-backup` (private, encrypted, versioned). The upload runs as a host timer under the backup role. Tickets missing after a restore are regenerated with `republish` (FR-BKG-13). <span class="cr">CR-12</span> <span class="cr">CR-18</span> | Off-instance copy survives node loss ([HB] §4 #6). | D, I |
| PLT-MH6-02 | Restore shall be proven into isolated DBs and verified: booking IDs, counts, sums, ticket↔payment agreement. | "A restore is proven". | D |
| PLT-MH6-03 | Drills: pod kill, DB restart, EC2 reboot, full rebuild + restore. Each is timed and its RTO/RPO recorded in the Recovery Test Report. | "Break parts on purpose… tell us how long". | A |
| PLT-MH6-04 | A Recovery Plan shall document the step-by-step procedure for each failure class. | Handover ([DT] CP4). | I |

![Figure 7-5 Backup & recovery](../diagrams/12_backup_recovery.svg)

*Figure 7-5 — Backup and recovery in three panels. A: daily backup to S3 after the service window, before the stop (no write freeze needed <span class="cr">CR-18</span>). B: restore verification into isolated DBs. C: rebuild from the newest verified backup, timed against the RTO (≤ 60 min). RPO ≤ 1 working day. Drills exercise each path.*

### 7.7 MH7 — It is secure (CP4)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH7-01 | Secrets in SSM Parameter Store SecureString under `/trainee-30248/seatly/...`, injected into Kubernetes Secrets by a boot script on the node (node role, decrypt on the project path only), with K3s `--secrets-encryption` on and restricted RBAC. Jenkins never handles secret values. <span class="cr">CR-14</span> | [HB] §4 #7 "no secrets in code or images". [AWS] secrets rule. | I |
| PLT-MH7-02 | Admin access only through SSM Session Manager. **No port 22** open. No SSH keys. IMDSv2 required. | "Nothing public that does not have to be". | I, T |
| PLT-MH7-03 | Separate IAM roles per duty (node, pipeline, export, backup, scheduler). Each carries the 5 tags and the permissions boundary. Each has a tested denied action. | Least privilege ([AWS]). | T |
| PLT-MH7-04 | Kubernetes NetworkPolicies: default-deny in the namespace. Allow only the documented service-to-service and DB paths. Port-level rules: only `booking-service` and `booking-relay` reach `event-service` and `payment-service` on `8081`; a refused connection is tested. <span class="cr">CR-09</span> | Limits blast radius inside the cluster. | T |
| PLT-MH7-05 | TLS on the public entry (private CA). The server certificate is re-issued at every start for the current public IP, signed by an intermediate CA held in SSM; the root CA key stays offline. EBS, S3 and backups encrypted at rest. <span class="cr">CR-16</span> | Data in transit and at rest. | I |
| PLT-MH7-06 | `.gitignore` excludes `*.tfstate*`, `.env*`, kubeconfigs and keys. A secret scan runs in CI. | Prevents leaks ([HB] §10). | T |
| PLT-MH7-07 | Pods shall hold no AWS credentials: IMDSv2 with hop limit 1 keeps pods off the instance role. AWS-facing steps (raw upload, Files API push, backup upload, SSM reads) run as host systemd timers that assume the export or backup role. The in-cluster CronJob only writes the extract or dump to a node-local path. <span class="cr">CR-12</span> | A compromised pod cannot steal AWS credentials, and each duty keeps its own tested role. | T |

![Figure 7-6 AWS network](../diagrams/08_aws_network.svg)

*Figure 7-6 — AWS network: VPC `10.15.0.0/16`, public subnet `10.15.1.0/24`, and a security group with inbound 443 only (no port 22). Admin access is SSM only, over the agent's outbound connection. The node pushes data to Databricks through the Files API and uses regional managed services (ECR, S3, SSM, CloudWatch, SNS, EventBridge Scheduler). No NAT Gateway, Elastic IP or Load Balancer.*

### 7.8 MH8 — Business data works for us (CP1 smoke test, CP4 acceptance)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH8-01 | A daily incremental export by `updated_at` watermark (with booking-ID tie-breaker), using the `export_ro` login (DR-DATA-01), runs **during working hours before shutdown**. Each run reads only up to `now() − 5 min`, so slow transactions are not skipped, and saves the watermark only after a verified upload. <span class="cr">CR-07</span> <span class="cr">CR-12</span> | [DE]: servers stop in the evening. Incremental keeps quota use small. | D |
| PLT-MH8-02 | Raw files written **unchanged** to `trainee-30248-seatly-s3-data-raw/orders/date=YYYY-MM-DD/`. Never edited or deleted (versioning on). | "Raw data is kept, so any report can be rebuilt" ([HB] §4 #8). | I |
| PLT-MH8-03 | The same bytes are pushed to a private UC Volume through the Databricks **Files API** (push model). The token is read from `/trainee-30248/seatly/databricks-token` by the host timer under the export role. <span class="cr">CR-12</span> | Free Edition cannot pull from private S3 ([DE]). | D |
| PLT-MH8-04 | Bronze (as-is + lineage) → Silver (typed, deduped, PII masked, `MERGE` on `booking_id`) → Gold (daily sales by event, by `confirmed_at` business date in Asia/Dhaka, event title from the booking snapshot). <span class="cr">CR-05</span> <span class="cr">CR-06</span> | Clean data and a safe re-run without duplicates. | T |
| PLT-MH8-05 | **5 checks** gate publication: not empty (or recorded reason), unique IDs, required fields, sensible values, totals match source. On failure the job fails, the report is not updated, and an email states the day, step and reason. | [DE] mandatory checks and alerting. | T, D |
| PLT-MH8-06 | Jobs, tables and dashboard defined in a Databricks Asset Bundle, deployed with the CLI. One small daily run after upload. ≤ 5 concurrent tasks. | "Defined as code". Free Edition quotas. | I |
| PLT-MH8-07 | Proven: re-run the same day twice → same numbers. Backfill a past date. Drop Silver/Gold and rebuild from raw → same report. | Idempotence and rebuildability ([DE] evidence list). | D |
| PLT-MH8-08 | A data-flow diagram plus a short data runbook (re-run, backfill, fix a failed day). | [DE] evidence item 6. | I |

![Figure 7-7 Data pipeline](../diagrams/10_data_pipeline.svg)

*Figure 7-7 — Daily data pipeline (push model). The generator books through the public API. The export CronJob writes the extract to a node-local path; a host timer under the export role uploads it with a manifest (sha256) to S3, then pushes the same bytes to the UC Volume via the Files API <span class="cr">CR-12</span>. Bronze → Silver → 5 checks → Gold → dashboard. A failed check stops publication and sends an email.*

### 7.9 MH9 — The bill is under control (CP4)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH9-01 | EventBridge Scheduler (Terraform) stops the EC2 after working hours and starts it on the next working day. It skips weekends and 16 and 25 Dec. Each stop is recorded. | [HB] §6.2, [AWS] cost rules. | D |
| PLT-MH9-02 | Cost Explorer (filtered by Owner tag) checked ≥ 2×/week, recorded in Redmine. Monthly projection kept current. | "Know what it costs now and per month". | A |
| PLT-MH9-03 | ECR lifecycle policy, 7-day logs, gp3 ≤ 30 GB, no EIP/NAT/LB. | Keep cost low. | I |
| PLT-MH9-04 | A **Cost Report** at CP4. At handover, `terraform destroy` is started live, followed by an inventory proof that nothing billable remains (snapshots, volumes, bucket versions, images, logs). | [HB] §8, §8.1. | D, I |

### 7.10 MH10 — We can run it without you (CP4)

| ID | Requirement | Justification | Verify |
| --- | --- | --- | --- |
| PLT-MH10-01 | Handover pack: Operations Runbook, Recovery Plan & Test Report, Cost Report, final Technical Specification (as built), Architecture v2 + hardening roadmap, all Decision Records, Trivy triage table. | [DT] CP4 list. | I |
| PLT-MH10-02 | Documents 01–09 shall live in the repository under `docs/` in Markdown, with the names, contents, version and date lines and due dates of the Documentation Guideline (`01-brd.md` … `09-release-declaration.md`, decision records in `docs/adr/`), diagrams kept as source and image. <span class="cr">CR-24</span> | [DG] §§1–2. | I |
| PLT-MH10-03 | Release declaration (versions/digests in PROD, SLI, RTO/RPO, cost, known issues) plus ≤ 8 slides on Redmine at the final freeze, Thu 24 Dec 17:00. <span class="cr">CR-24</span> | [HB] §7, §8, [DT] §6. | I |

### 7.11 AWS guideline rules

| ID | Requirement | Source | Verify |
| --- | --- | --- | --- |
| AWS-01 | Personal IAM user with MFA and a fresh access key. Keys are never shared or committed. A leak is an incident (rotate and report). | [AWS] p.1, [HB] §10 | I |
| AWS-02 | Every resource named `trainee-30248-seatly-<type>-<role>[-<nn>]` (lowercase, hyphens, < 63 chars). | [AWS] p.2 | I |
| AWS-03 | 5 tags on every resource via provider `default_tags`. Propagated resources (root volume, ENI) verified. | [AWS] p.1 | I |
| AWS-04 | Permissions boundary `BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY` on every custom role. | [AWS] p.1 | I |
| AWS-05 | Only allowed services: EC2/VPC/EBS, S3, ECR, IAM (own roles), SSM, CloudWatch/SNS, Lambda/EventBridge, Cost Explorer. | [AWS] p.2 | I |
| AWS-06 | On "access denied", check Owner tag → prefix → instance type/storage → boundary, then send the exact error to the trainer. | [AWS] p.1 | — |

### 7.12 Project-management and Git rules

| ID | Requirement | Source | Verify |
| --- | --- | --- | --- |
| PM-01 | Redmine: 4 Epics `W1 – <goal>`…`W4 – <goal>` → Stories → Tasks ≤ 8 h. Parent always set. Start/due date, estimate and priority always set. | [RM] | I |
| PM-02 | Every ticket: verb-first subject. Description with **Goal / Approach / Done when**. | [RM] | I |
| PM-03 | Status New → In Progress → Closed with evidence (Evidence Test). Only 1–2 tickets In Progress. Never delete tickets. | [RM], [HB] §6.1 | I |
| PM-04 | Time logged daily on Tasks only, with activity type and one-line comment. Honest AI hours. | [RM] | I |
| PM-05 | `BLOCKED:` note the same day. Bug and Incident trackers used as defined. Checkpoint evidence page before each checkpoint. | [RM] | I |
| PM-06 | One private GitHub repo, lead added Day 1, first commit = application code only. Commits `refs #<id> <summary>`. GitHub Flow. Tags `v1.0.x`, `v1.0-final`. Never rewrite pushed history. | [HB] §5.1, [DT] | I |

---

## 8. Architecture Overview

| View | Figure | Key decisions |
| --- | --- | --- |
| Context | 2-1 | Seatly is the only system the trainee builds. Everything else is an external dependency. |
| Containers | 4-1 | 4 business services + web + worker. Database-per-service as logical DBs with separate logins. Redis for the stream and tickets. `booking-relay` runs the outbox, reconcile and expiry loops; internal routes on port 8081. <span class="cr">CR-08</span> <span class="cr">CR-09</span> |
| Booking behaviour | 3-2, 3-3 | Hold → pay → confirm. Compensation by void. Transactional outbox. Idempotent consumer. Reconciler and expiry sweep. <span class="cr">CR-01</span> <span class="cr">CR-03</span> |
| DEV deployment | 7-1 | One VM hosts K3s, Jenkins, registry and monitoring (the load PROD cannot carry). |
| PROD deployment | 7-2 | One K3s node sized within 4 GiB. Serialized batch jobs. |
| Network | 7-6 | One public subnet, IGW, no NAT. SG allows only 443 from approved CIDRs. SSM for everything administrative. |
| Delivery | 7-3 | Build once, scan, promote by digest, approval, automatic rollback. |
| Observability | 7-4 | Collector outside PROD. CloudWatch as an independent second signal. |
| Recovery | 7-5 | Logical backups off-node, isolated restore verification, timed drills. |
| Data | 7-7 | Push model, immutable raw, medallion, 5 gating checks. |

**Future HA state (roadmap only — not built, priced in the CP4 Cost Report):**

- a second AZ with 3-node K3s or EKS;
- RDS Multi-AZ and ElastiCache;
- an ALB with ACM certificates;
- NAT for private subnets.

All are forbidden now by [AWS]. They are documented in Architecture v2 as the production-hardening path.

---

## 9. Project Structure

The private GitHub repository root is the new folder `seatly/`. Its layout follows [TS] exactly. Laravel, Vue and the other frameworks are installed **inside their own component folders**, so each part stays modular and understandable on its own.

![Figure 9-1 Repository structure](../diagrams/13_repo_structure.svg)

*Figure 9-1 — Top-level repository structure.*

```text
seatly/
├── README.md                     # What Seatly is, quick start, links to docs
├── .gitignore                    # tfstate, .env*, kubeconfig, *.pem, vendor/, node_modules/
├── Jenkinsfile                   # CI/CD entry point (stages in §7.4)
├── apps/
│   └── seatly-web/               # Vue 3 + Vite customer UI
│       ├── src/{views,components,api,router}/
│       ├── tests/                # Vitest unit + Playwright smoke
│       ├── nginx.conf            # non-root static serving + /health
│       └── Dockerfile            # multi-stage: node build → nginx-unprivileged
├── services/
│   ├── event-service/            # Laravel REST API → events_db
│   │   ├── app/  routes/api.php  database/{migrations,seeders}/
│   │   ├── tests/{Unit,Feature}/
│   │   └── Dockerfile            # multi-stage: composer → php-fpm/nginx non-root
│   ├── booking-service/          # Laravel REST API → bookings_db; same image runs booking-relay (CR-08)
│   │   └── (same layout as event-service)
│   ├── payment-service/          # Node.js/Express → payments_db
│   │   ├── src/  migrations/  test/
│   │   └── Dockerfile
│   └── ticket-worker/            # Python Redis Streams consumer + private HTTP
│       ├── seatly_worker/  tests/
│       └── Dockerfile
├── infra/
│   ├── vagrant/                  # Vagrantfile + provision scripts (K3s, Jenkins, registry, monitoring)
│   └── terraform/
│       ├── bootstrap/            # S3 state bucket (one-time root)
│       └── prod/                 # VPC, subnet, SG, IAM+boundary, EC2, ECR, S3, SSM, CloudWatch, SNS, EventBridge
├── deploy/
│   └── kubernetes/
│       ├── base/                 # Deployments, StatefulSets, Services, Ingress, NetworkPolicies, CronJobs
│       └── overlays/{dev,prod}/  # replicas, limits, hosts, image digests — no secret values
├── ops/
│   ├── monitoring/               # Prometheus rules, scrape config, Grafana dashboards (JSON), Alertmanager
│   ├── recovery/                 # backup.sh, restore.sh, drill scripts, verification queries
│   └── node/                     # host systemd timers: uploads, ECR auth, secrets sync, TLS (CR-12–CR-16)
├── data/
│   ├── generator/                # daily synthetic bookings via the public API
│   ├── export/                   # incremental export → S3 raw → Files API push
│   └── databricks/               # Asset Bundle: jobs, notebooks/SQL, checks, dashboard
└── docs/                         # 01–09 documents, adr/, diagrams/, srs/ (CR-24)
```

| Folder | Responsibility | Primary consumer |
| --- | --- | --- |
| `apps/` | Customer-facing UI only | Customer, pipeline |
| `services/` | One folder per independently deployable business service, with its own tests and Dockerfile | Pipeline, K8s |
| `infra/` | Machines and cloud resources as code (Vagrant, Terraform) | Operator |
| `deploy/` | Kubernetes desired state, shared base plus per-environment overlays | Pipeline |
| `ops/` | Day-2 operations: monitoring as code, backup/restore, drills | Operator |
| `data/` | Generator, export and the Databricks bundle (Must-have 8) | Scheduler, Databricks |
| `docs/` | All plans, specs, decisions, runbooks, reports, PDFs | Lead, future engineer |

**Workspace note:** the current planning folder (`DevOps_Final_Project/`) keeps the PDFs and planning docs. Phase 2 creates `seatly/` as the Git repository. The planning docs are then copied into `seatly/docs/`. No PDF from the academy is committed.

---

## 10. Requirements Justification

### 10.1 Why each requirement group exists

| Group | Source | Rationale | How it is proven | CP |
| --- | --- | --- | --- | --- |
| ≥ 4 services, own data, 2 storage engines, direct calls, background job, > 1 language (C-01) | [HB] §3.1 | Makes the platform problems real: multiple images, pipelines, DBs and failure modes. | Inspection of repo and manifests. Live journey. | CP1 |
| Seat hold + unique claim (FR-EVT-03) | [BRD] acceptance "two requests for the last seat → at most one confirmed" | Concurrency correctness is the core risk of ticketing. It also proves that database integrity survives restarts and restores. | Concurrent-claim test | CP1 |
| Idempotent checkout and payment (FR-BKG-07, FR-PAY-01) | [BRD], [HB] §4 #8 ("run again safely without duplicates") | Retries happen during rollbacks, pod kills and network blips. Idempotency makes them safe. | Repeat-request tests | CP1 |
| Outbox + idempotent worker (FR-BKG-03/04, FR-TKT-03) | [HB] §3.1 background job, [BRD] "confirmed booking survives worker restart" | Avoids the dual-write problem (DB commit OK, publish lost). Makes recovery drills deterministic. | Kill worker / Redis mid-flow | CP2 |
| Health/ready/metrics/JSON logs everywhere (FR-CMN) | [HB] §4 #5 | Kubernetes self-healing and zero-downtime rollouts depend on correct probes. Monitoring depends on metrics. | Probe and scrape tests | CP1 |
| Two environments from code (MH1/MH2) | [HB] §4 #1–2 | Changes are tested before customers see them. Any engineer can rebuild. | Destroy/rebuild demo | CP2 |
| Digest promotion + Trivy + approval + rollback (MH4) | [HB] §4 #4 | A tag can be moved, a digest cannot, so what was tested is what runs. Scanning blocks known vulnerabilities. | Digest trace, failed gate, rollback under probes | CP3 |
| Monitoring outside PROD + CloudWatch (MH5) | [HB] §4 #5, [TS] DR-4 | With one PROD node, an in-node collector would fail silently with it. | Alert firing and resolved | CP3 |
| Off-node logical backups + drills (MH6) | [HB] §4 #6 | Snapshots alone don't prove restorability. Measured RTO/RPO are what the client asked for. | Restore + timed drills | CP4 |
| SSM-only admin, no public ports, boundary, per-duty roles (MH7) | [HB] §4 #7, [AWS] | Removes the largest attack surface (SSH, K8s API). Limits blast radius. | Denied-action tests, SG inspection | CP4 |
| Push pipeline, immutable raw, 5 checks, MERGE (MH8) | [DE] | Free Edition can't pull from private S3. Raw-plus-MERGE makes any day re-runnable and rebuildable. | 6 evidence items | CP1/CP4 |
| Scheduled stop, cost checks, destroy (MH9) | [HB] §6.2, [AWS] | A single always-on node is the main cost driver. Stopping it saves ~75% of compute hours. | Stop/start history, Cost Explorer | CP4 |
| Handover documents (MH10) | [HB] §4 #10, [DT], [DG] <span class="cr">CR-24</span> | Another engineer must operate the platform without the author. | Walkthrough by the lead | CP4 |
| 4 GiB memory guardrail (C-06) | [AWS] limits, [AG] | 3 PostgreSQL instances plus Redis plus 5 services plus K3s will not fit. One instance with 3 logical DBs keeps isolation (separate logins) within budget. | Memory measurement, zero OOMKills | CP2 |

### 10.2 Technology choices and alternatives

| Area | Choice | Alternatives considered | Why this choice |
| --- | --- | --- | --- |
| Web UI | **Vue 3 + Vite** | React, Angular | Trainee preference and fluency. Small static bundle served by unprivileged nginx (tiny memory). |
| Event & booking APIs | **Laravel (PHP 8.3)** | Symfony, Django | Trainee strength. Migrations, validation, queues and tests built in. Fast to deliver so time goes to the platform. |
| Payment service | **Node.js 22 / Express** | Go, Spring Boot | Adds the required second runtime language with a small footprint. Easy idempotency middleware. Go is an equal option (DR-6). |
| Ticket worker | **Python 3.12** | PHP queue worker, Node | Third language. Mature `redis` and `qrcode` libraries. Clean separation of async work. |
| Relational store | **PostgreSQL 16** (1 StatefulSet, 3 DBs) | MySQL, 3 separate instances, RDS | Strong transactions and partial unique indexes for seat claims. RDS is forbidden. One instance fits 4 GiB. |
| Second store / broker | **Redis 7** Streams (`maxmemory 256mb`, noeviction, AOF) | RabbitMQ, Kafka | Streams give consumer groups, ack and reclaim at far lower memory than Kafka/RabbitMQ. Also stores tickets. |
| Kubernetes | **K3s** (DEV and PROD) | kind, minikube, kubeadm, EKS | Single binary, low memory, survives reboot as a systemd service, identical in both environments. EKS is forbidden (DR-1). |
| IaC | **Terraform** + S3 backend | CloudFormation, Pulumi | Industry standard. `default_tags` enforces the 5 tags. Readable plans for review. |
| DEV VM | **Vagrant** + VirtualBox | Multipass, WSL2 | Declarative and reproducible (`destroy && up`). Mandated by the OpsFlow pattern. |
| CI/CD | **Jenkins** (in DEV) | GitHub Actions, GitLab CI | Runs privately inside DEV (no inbound exposure). Declarative `Jenkinsfile`. Approval `input` step. Credential store. |
| Image scan | **Trivy** | Grype, ECR basic scan | Free, fast, CI-friendly exit codes. Scans OS and language packages. |
| Registry | DEV private registry → **ECR** | Docker Hub | ECR is allowed and private. Copying by manifest preserves the digest. |
| Monitoring | **Prometheus + Grafana + Alertmanager + Blackbox** | CloudWatch only, Datadog | Free. Kubernetes-native. Runs outside PROD. CloudWatch is kept as an independent host-level signal. |
| Secrets | **SSM Parameter Store** SecureString | Secrets Manager, Vault | Free tier. Mandated path convention. No extra server. |
| Data platform | **Databricks Free Edition** (Asset Bundles, Files API) | Spark on EC2, Athena | Mandated by [DE]. Bundles make jobs reviewable code. |
| Ingress / TLS | **Traefik (K3s built-in)** + private CA | nginx-ingress + Let's Encrypt | Built in (no extra memory). Paid domains are not allowed. Let's Encrypt needs a domain. |

---

## 11. Traceability, Assumptions, Risks, Glossary

### 11.1 Traceability matrix (Must-have → requirements → evidence → checkpoint)

| Must-have | Requirement IDs | Deliverable / evidence | WBS tasks | CP |
| --- | --- | --- | --- | --- |
| 1 Live + test copy | PLT-MH1-01..03, NFR-PRT-01 | Two environment-labelled booking journeys | D5-01, D6-01, D8-01 | CP2 |
| 2 Built from code | PLT-MH2-01..05, AWS-02..04 | Rebuild transcript, Terraform plan/state, tags | D5-01, D7-01, D7-02, D16-01 | CP2 / CP4 |
| 3 Containers on K8s | PLT-MH3-01..06, FR-CMN-01..02, NFR-SEC-02 | Workloads ready, digests, PVCs, DB-pod restart | D5-02, D6-01, D9-01 | CP2 |
| 4 Safe releases | PLT-MH4-01..07, NFR-SEC-03, NFR-AVL-02, DR-DATA-04 | Failed gate, digest trace, approval, rollback probes | D6-02, D10-01, D10-02, D12-01 | CP3 |
| 5 Visible health | PLT-MH5-01..06, NFR-OBS-01..02, NFR-AVL-01 | Dashboards, alert fire/resolve, SLI report | D11-01, D11-02, D12-02 | CP3 |
| 6 Recovery | PLT-MH6-01..04, NFR-REL-02..04, FR-BKG-13 | Restore proof, drill timings, Recovery Test Report | D14-02, D15-01, D16-01 | CP4 |
| 7 Security | PLT-MH7-01..07, NFR-SEC-01..05, AWS-01, FR-BKG-11 | Redacted IAM/SG/secret checks, denied actions, scan | D7-01, D15-02 | CP4 |
| 8 Daily data | PLT-MH8-01..08, FR-GEN-01..03, DR-DATA-03, DR-DATA-06 | W1 smoke run. Run history, failure email, replay, rebuild. | D3-02, D4-01, D8-02, D13-01, D14-01 | CP1 / CP4 |
| 9 Cost | PLT-MH9-01..04, NFR-CST-01..02 | Stop/start history, Cost Explorer, Cost Report, destroy proof | D8-02, D11-02, D15-02, D18-03 | CP4 / presentation day <span class="cr">CR-24</span> |
| 10 Handover | PLT-MH10-01..03, NFR-MNT-01..02 | Runbook, recovery plan, cost report, TS v2, ADRs, documents 01–09 | D16-02, D17-01, D17-02 | CP4 / final freeze 24 Dec <span class="cr">CR-24</span> |
| App (enabler) | FR-WEB, FR-EVT, FR-BKG, FR-PAY, FR-TKT | Local booking demo with ticket, decline, retry | D3-01, D4-01 | CP1 |

### 11.2 Open questions for the engineering lead (resolve at CP1)

1. Confirm region `ap-southeast-1` and CIDR `10.15.0.0/16` (AS-01).
2. Agree the service window (proposal: Sun–Thu 09:00–18:00 Asia/Dhaka) and the 99% SLO (AS-04).
3. Approve private-CA TLS on 443 for the demo (AS-05). Provide the approved client source CIDRs.
4. Is a separate DEV registry acceptable, or should DEV pull from ECR (copying preserves the digest either way)?
5. Confirm the assigned budget (planning estimate ≈ USD 19/month).
6. How will the lead approve PROD releases, given that Jenkins runs on the trainee's host-only DEV VM (approval on screen at the demo, or a time-boxed tunnel)? <span class="cr">CR-20</span>

### 11.3 Key risks

| Risk | Likelihood / impact | Mitigation |
| --- | --- | --- |
| 4 GiB PROD RAM exhausted during rollout/backup | M / H | Measured limits, bounded PHP workers, one surge pod, serialized jobs, D9 pressure test |
| Public IP changes at each start (no EIP) | H / M | Automatic entry-point and certificate check, tunnels by instance ID, approved CIDR for clients |
| Databricks Free Edition quota or limits | M / M | Daily-only small batch, ≤ 5 tasks, early smoke test (D3) |
| Workstation too small for DEV + Jenkins + monitoring | M / M | Measure on D5, stop Jenkins agents when idle, size the VM explicitly |
| Schedule slip before a checkpoint | M / H | WBS buffers, `BLOCKED:` the same day, smallest complete journey first |
| Secret leak | L / H | SSM only, secret scan in CI, `.gitignore`, rotate and report |
| Ticket or confirmation lost in Redis (trim, restore, crash) | L / M | Outbox is the record; `republish` (FR-BKG-13); reconciler (FR-BKG-08) <span class="cr">CR-01</span> <span class="cr">CR-11</span> |
| SLI gaps when the DEV VM or workstation is down, or its public IP changes | M / M | AS-08; each gap recorded as an instrumentation incident <span class="cr">CR-17</span> |

### 11.4 Glossary (domain)

| Term | Meaning |
| --- | --- |
| Event | A performance at a venue at a date/time, with a price |
| Seat | A physical seat (section/row/number) at a venue |
| Hold | Temporary exclusive claim on a seat for one booking |
| Booking | A customer's order for one seat at one event |
| Ticket | Proof of a confirmed booking: stable reference plus QR code |
| Daily sales | Count and sum of bookings confirmed on a business date (Asia/Dhaka, from `confirmed_at`), by event <span class="cr">CR-06</span> |

### 11.5 Approval

| Role | Name | Decision | Date | Signature / Redmine link |
| --- | --- | --- | --- | --- |
| Author | Ahnaf Anan (trainee-30248) | Submitted | 2 Dec 2026 | |
| Reviewer / Approver | Engineering lead | ☐ Approved ☐ Approved with changes ☐ Rejected | | |
