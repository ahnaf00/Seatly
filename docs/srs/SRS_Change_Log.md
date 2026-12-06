# Seatly — SRS Change Log (v1.0 → v1.4)

| Field | Value |
| --- | --- |
| Document ID | SEATLY-SRS-CL-001 |
| Applies to | SEATLY-SRS-001 *Software Requirements Specification & Requirements Justification* |
| Baseline → revision | v1.0 (2 Dec 2026) → v1.1 (2 Dec 2026, D2) → v1.2 (5 Dec 2026) → v1.3 (6 Dec 2026) → **v1.4** (6 Dec 2026) |
| Trigger | v1.1: architecture and design review of SRS v1.0 before any application code is written. v1.2: the trainer's December 2026 schedule update and the new Documentation Guideline. v1.3: the admin control center scope added by the owner (Redmine Story #660660). v1.4: a missing export grant found while implementing the Week 1 data path (Redmine Task #659613). |
| Owner / author | Ahnaf Anan (`trainee-30248`) |
| Approver | Engineering lead (client representative), at Checkpoint 1 (Fri 4 Dec 2026) |
| Status | **CR-01…CR-23 applied in SRS v1.1; CR-24 applied in SRS v1.2; CR-25 applied in SRS v1.3; CR-26 applied in SRS v1.4 — pending lead approval** |

### Revision history

| Version | Date | Author | Change |
| --- | --- | --- | --- |
| 1.0 | 2 Dec 2026 | trainee-30248 | First change log. Registers CR-01…CR-21, which take SRS v1.0 to v1.1. |
| 1.1 | 2 Dec 2026 | trainee-30248 | Adds CR-22 (Technical Specification v1 aligned with SRS v1.1) and CR-23 (change-control rules in `AGENTS.md` and `instructions.md`). Corrects the earlier note that Technical Specification v1 would stay unedited: `instructions.md` requires the SRS and the Phase 1 baseline not to contradict each other. |
| 1.2 | 5 Dec 2026 | trainee-30248 | Adds CR-24 (revised schedule and Documentation Guideline), which takes the SRS to v1.2. Moves the SRS, this log and the archives into the repository under `docs/srs/`, and updates the file register paths. |
| 1.3 | 6 Dec 2026 | trainee-30248 | Adds CR-25 (admin control center and runtime environment badge), which takes the SRS to v1.3. Replaces file copies with Git tags from v1.2 onward (`srs-v1.2` on commit `cb8a29d`). |
| 1.4 | 6 Dec 2026 | trainee-30248 | Adds CR-26 (export login reads its watermark), which takes the SRS to v1.4. |

---

## 1. How to trace a change

1. **In the SRS**, every sentence added or changed in v1.1 carries a tag such as <span class="cr">CR-05</span>.
2. **In this log**, the same ID gives the finding, the change, every SRS item and diagram it touched, how it will be verified, and the WBS task where that happens.
3. **The v1.0 baseline is archived unchanged** in `docs/srs/archive/v1.0/` (moved from `docs/archive/SRS_v1.0/` by CR-24), and the v1.1 source and PDF in `docs/srs/archive/v1.1/`: these two versions predate the repository, so the archive is their only copy in it. The file register in §6 gives SHA-256 checksums for every version.
4. CR-22 onward change related documents, not the SRS text, so the SRS stays at v1.1. Their entries quote the exact before and after text, and §6 gives before/after checksums.
5. **From v1.2 onward, earlier versions are not copied.** Git history keeps them: each released version is tagged `srs-v<version>` (for example `srs-v1.2`) on the commit that introduced it, and §6 records that commit and the file checksum. Show any version with `git show srs-v1.2:docs/srs/SRS.md`. <span class="cr">CR-25</span>
6. Later revisions append new CR IDs here. Existing CR IDs are never renumbered or deleted; a withdrawn change is marked *Withdrawn* with a reason.

**Status values:** *Applied* (in the SRS text, awaiting approval) → *Approved* / *Approved with changes* / *Rejected* (lead decision at CP1) → *Verified* (the verification in §3 has passed; link the Redmine evidence).

---

## 2. Change register (summary)

| CR | Title | Group | Severity | Review finding | Status |
| --- | --- | --- | --- | --- | --- |
| CR-01 | Save the payment outcome before confirming; reconciler becomes Must | Booking-flow correctness | High | A1 | Applied |
| CR-02 | Lapsed seat holds never block a new claim | Booking-flow correctness | High | A2 | Applied |
| CR-03 | Bookings move to `EXPIRED` when the hold lapses unpaid | Booking-flow correctness | Medium | A3 | Applied |
| CR-04 | One client key per booking; server-derived payment key | Booking-flow correctness | High | A4 | Applied |
| CR-05 | Price and event snapshot come from the hold, never the client | Data model | High | A5 | Applied |
| CR-06 | `confirmed_at` column and Asia/Dhaka business date | Data model | Medium | A6 | Applied |
| CR-07 | Export login grant, microsecond timestamps, 5-minute upper bound | Data model | Medium | A7 | Applied |
| CR-08 | `booking-relay` Deployment for the background loops | Service shape | High | A8 | Applied |
| CR-09 | Management port `8081` for internal, health and metrics routes | Service shape | Medium | A9 | Applied |
| CR-10 | SHA-256 booking token sent as a Bearer header | Service shape | Medium | A10 | Applied |
| CR-11 | Tickets store the reference only; `republish` recovers tickets | Service shape | Medium | A11 | Applied |
| CR-12 | Pods hold no AWS credentials; AWS steps run as host timers | Platform decision | High | B1 | Applied |
| CR-13 | Refresh ECR pull credentials at every boot | Platform decision | High | B2 | Applied |
| CR-14 | Boot-time secret sync and K3s secrets encryption | Platform decision | Medium | B3 | Applied |
| CR-15 | Scrape PROD through one tunnel via the K3s API proxy | Platform decision | Medium | B4 | Applied |
| CR-16 | Re-issue the TLS certificate at every start | Platform decision | Medium | B5 | Applied |
| CR-17 | Record that the SLI depends on the DEV VM | Platform decision | Medium | B6 | Applied |
| CR-18 | Back up after the service window, without a write freeze | Platform decision | Medium | B7 | Applied |
| CR-19 | Memory budget includes relay, CronJob slot and DB settings | Platform decision | Medium | B8 | Applied |
| CR-20 | Open question: how the lead approves PROD releases | Open question | Low | B9 | Applied |
| CR-21 | Version 1.1, revision history, CR tags and archive | Administrative | — | — | Applied |
| CR-22 | Align Technical Specification v1 with SRS v1.1 | Related document | Medium | Follow-up | Applied |
| CR-23 | Change-control rules in `AGENTS.md` and `instructions.md` | Related document | Low | Follow-up | Applied |
| CR-24 | Revised schedule and the Documentation Guideline | Requirement change | High | Trainer update | Applied |
| CR-25 | Admin control center and runtime environment badge | Requirement change | Medium | Owner scope | Applied |
| CR-26 | Export login reads its watermark | Requirement correction | Medium | Follow-up | Applied |

**Severity:** *High* — would break a checkpoint acceptance test or create a security hole if coded as written in v1.0. *Medium* — would cause wrong data, wasted resources or a failed drill under some conditions. *Low* — a decision is needed, no design defect.

**Review finding** is the item number in the architecture review of 2 December 2026 (A = fix before writing application code, B = decide before infrastructure work). Each CR's *Finding* row restates that finding in full, so this log does not depend on the review notes. *Follow-up* marks a change found while checking related documents after v1.1.

---

## 3. Change details

### CR-01 — Save the payment outcome before confirming; reconciler becomes Must

| Item | Detail |
| --- | --- |
| Finding | If `booking-service` stopped after the charge was `APPROVED` but before it saved `CONFIRMED`, the booking stayed `PENDING` with money taken. The only fix, FR-BKG-08, was a *Should* at CP3, yet pod-kill and rollback drills hit this window. |
| Change | The booking saves `payment_id` and `payment_status` immediately after the charge returns, **before** it confirms the hold. FR-BKG-08 is raised to **Must** at **CP2**: after 2 min the reconciler looks up the charge by booking and either confirms (→ `CONFIRMED` + outbox) or voids (→ `EXPIRED`). A by-booking charge lookup is added to IR-13. |
| SRS items | FR-BKG-02, FR-BKG-08 (priority S→M, CP3→CP2, verification), IR-13, §8 *Booking behaviour*, §11.3 new risk row, captions of Fig 3-2, 3-3, 5-2 |
| Diagrams | `04_booking_sequence` (save before confirm), `05_booking_state` (reconciler note), `06b_erd_bookings_db` (`payment_status`) |
| Verification | **T**: kill the booking pod between charge and confirm. Within 2 min the booking is either `CONFIRMED` with exactly one ticket, or `EXPIRED` with the charge `VOIDED`. Never `PENDING` with an approved charge. |
| WBS | D3-01 (code + test), D15-01 (pod-kill drill) |

### CR-02 — Lapsed seat holds never block a new claim

| Item | Detail |
| --- | --- |
| Finding | The unique index covers `status IN ('HELD','SOLD')`, but an expired hold stays `HELD` until a sweeper runs, so a free seat answered `409`. |
| Change | Inside the claim transaction, lapsed `HELD` rows for that seat are first marked `EXPIRED`, then the new hold is inserted. Seat availability treats a `HELD` row past `expires_at` as available. The cleanup CronJob becomes optional housekeeping. |
| SRS items | FR-EVT-03, FR-EVT-06, caption of Fig 5-1 |
| Diagrams | `06a_erd_events_db` (`expires_at` note) |
| Verification | **T**: hold a seat with a 1-second TTL, wait, and a second booking claims it (`201`). The concurrent-claim test still gives exactly one `201` and one `409`. |
| WBS | D3-01 |

### CR-03 — Bookings move to `EXPIRED` when the hold lapses unpaid

| Item | Detail |
| --- | --- |
| Finding | `event-service` expired the hold, but nothing told `booking-service`, so unpaid bookings stayed `PENDING` forever and skewed the ticketing-operations "pending vs confirmed" counts. |
| Change | New **FR-BKG-12**: a `PENDING` booking past `hold_expires_at` with no approved payment becomes `EXPIRED` lazily on read or checkout, and by a periodic sweep in `booking-relay`. |
| SRS items | FR-BKG-12 (new), §8 *Booking behaviour*, caption of Fig 3-3 |
| Diagrams | `05_booking_state` (expiry-sweep path) |
| Verification | **T**: create a booking, let the hold lapse, `GET` returns `EXPIRED`. The bookings-by-status metric shows no stale `PENDING`. |
| WBS | D3-01 |

### CR-04 — One client key per booking; server-derived payment key

| Item | Detail |
| --- | --- |
| Finding | The client sent a key per "checkout attempt", but `payments.booking_id` is unique. A second attempt with a new key would hit the constraint and return a 5xx, failing the "retry is safe" acceptance test. |
| Change | The UI keeps **one** key per booking (in `sessionStorage`). `booking-service` stores that key plus a request hash and returns `422` if the key is reused with a different body. It calls payment with its own key, `charge:{booking_id}`. `payment-service` resolves concurrent duplicates with `INSERT … ON CONFLICT DO NOTHING` followed by a read. |
| SRS items | FR-WEB-05, FR-BKG-02, FR-BKG-07, FR-PAY-01, IR-09, IR-11, captions of Fig 3-2, 5-2, 5-3 |
| Diagrams | `04_booking_sequence`, `06b_erd_bookings_db` (`checkout_request_hash`), `06c_erd_payments_db` (key format), `03_container_architecture` (edge label) |
| Verification | **T**: double submit with the same key → one charge; same key with a different body → `422`; two parallel charge calls → one payment row and two successful responses. |
| WBS | D3-01 |

### CR-05 — Price and event snapshot come from the hold, never the client

| Item | Detail |
| --- | --- |
| Finding | The hold response (IR-04) returned no price, yet the booking stored `amount_minor`. The only other source was the client, which is a tampering risk. The daily report also needs a "breakdown by event" (BRD), but bookings held only `event_id`. |
| Change | IR-04 returns `price_minor`, `currency`, `event_title` and `starts_at`. The booking stores this snapshot and never accepts an amount from the client. Gold groups by the snapshot's event title. |
| SRS items | FR-EVT-03, FR-BKG-01, IR-04, PLT-MH8-04, captions of Fig 3-2, 5-2 |
| Diagrams | `04_booking_sequence`, `06b_erd_bookings_db` (`event_title`, `event_starts_at`) |
| Verification | **T**: a booking request with an extra `amount` field is ignored; the charge equals the event price. The Gold table shows event titles. |
| WBS | D3-01, D13-01 |

### CR-06 — `confirmed_at` column and Asia/Dhaka business date

| Item | Detail |
| --- | --- |
| Finding | Daily sales are defined by the confirmation date, but `bookings` had no `confirmed_at`, and `updated_at` moves on every later update. No timezone was stated for the business date. |
| Change | New **DR-DATA-06**: `confirmed_at` is set once, in the transaction that sets `CONFIRMED`. Daily sales count `confirmed_at` converted to the business date in **Asia/Dhaka**. |
| SRS items | DR-DATA-06 (new), PLT-MH8-04, §11.4 glossary *Daily sales*, caption of Fig 5-2 |
| Diagrams | `06b_erd_bookings_db`, `04_booking_sequence`, `05_booking_state` (note) |
| Verification | **T**: `confirmed_at` never changes after confirmation. A booking confirmed at 23:30 UTC is reported on the next Dhaka date. |
| WBS | D3-01, D13-01 |

### CR-07 — Export login grant, microsecond timestamps, 5-minute upper bound

| Item | Detail |
| --- | --- |
| Finding | The export login was "read-only", but its watermark table lives in `bookings_db`, so it could not save progress. Second-precision timestamps and an open upper bound can skip rows from slow transactions. |
| Change | Login `export_ro` gets `SELECT` on `bookings` and `INSERT`/`UPDATE` on `export_watermarks` only. Timestamps are `timestamptz` with microsecond precision (e.g. Laravel `timestampsTz(6)`). Each run reads only up to `now() − 5 min` and saves the watermark after a verified upload. |
| SRS items | DR-DATA-01, DR-DATA-03, PLT-MH8-01, caption of Fig 5-2 |
| Diagrams | `06b_erd_bookings_db`, `10_data_pipeline` |
| Verification | **T**: `export_ro` is denied `UPDATE bookings`. A row committed inside the 5-minute margin appears in the next run, exactly once. |
| WBS | D3-02 (smoke), D14-01 (replay) |

### CR-08 — `booking-relay` Deployment for the background loops

| Item | Detail |
| --- | --- |
| Finding | The outbox relay, the reconciler and the expiry sweep had no process, no manifest and no memory budget. Running Laravel's scheduler in both API replicas would run each job twice. |
| Change | New **FR-BKG-14**: the loops run in a separate Deployment, `booking-relay` (same image as `booking-service`, 1 replica), and claim rows with `FOR UPDATE SKIP LOCKED`. It is a second process of the booking service, not a fifth service. |
| SRS items | FR-BKG-14 (new), §4.4 *Producer*, §8 *Containers*, §9 repository tree, captions of Fig 4-1, 7-2 |
| Diagrams | `03_container_architecture`, `04_booking_sequence`, `05_booking_state`, `14_deployment_prod` |
| Verification | **I**: one relay pod; the API pods run no scheduler. **T**: with 2 API replicas each outbox row is published once; after killing the relay pod, publishing resumes. |
| WBS | D3-01, D6-01 |

### CR-09 — Management port `8081` for internal, health and metrics routes

| Item | Detail |
| --- | --- |
| Finding | Public and internal routes shared one port, so the Ingress path rules were the only barrier around `/internal/*`. |
| Change | `/internal/*`, `/health`, `/ready` and `/metrics` listen on port `8081`, which no Ingress references. NetworkPolicy allows only `booking-service` and `booking-relay` to reach `event-service` and `payment-service` on `8081`. |
| SRS items | FR-CMN-01, FR-WEB-08, FR-TKT-06, §4.3 introduction, IR-15, PLT-MH7-04, §8 *Containers*, caption of Fig 4-1 |
| Diagrams | `03_container_architecture` |
| Verification | **T**: a request for an `/internal/...` path through the ingress returns `404`. A connection to `:8081` from a pod outside the allow-list is refused, which also proves K3s enforces NetworkPolicy. |
| WBS | D3-01, D6-01, D15-02 |

### CR-10 — SHA-256 booking token sent as a Bearer header

| Item | Detail |
| --- | --- |
| Finding | bcrypt/argon2 on every authenticated read costs roughly 50–100 ms of CPU. The browser polls for tickets, and PROD has 2 vCPU. The token was also called "one-time", though it is reused for every read. |
| Change | The token is 256 random bits, stored as a SHA-256 hash (a slow hash adds nothing for a high-entropy token), sent as `Authorization: Bearer`, never in a URL, and compared in constant time. |
| SRS items | FR-BKG-01, FR-BKG-11, IR-08, §5.3 *Booking access token* |
| Diagrams | `04_booking_sequence`, `06b_erd_bookings_db` |
| Verification | **T**: a token in the query string is rejected; the database holds only the hash; p95 ticket-poll latency stays within NFR-PERF-01. |
| WBS | D3-01, D15-02 |

### CR-11 — Tickets store the reference only; `republish` recovers tickets

| Item | Detail |
| --- | --- |
| Finding | Redis held the only copy of each ticket, including a stored QR image, and the stream is trimmed (`MAXLEN ~10000`). Recovery depended on the Redis backup alone. |
| Change | The worker stores `ticket_ref` and `issued_at` only and renders the QR code on each lookup. The HMAC key is an SSM secret that survives restores. New **FR-BKG-13**: `republish` re-sends `booking.confirmed` for `CONFIRMED` bookings without a ticket, and becomes the primary ticket-recovery path. |
| SRS items | FR-TKT-02, IR-14, FR-BKG-13 (new), §4.4 *Stream*, §5.1 Redis keys, §5.3 *Secrets*, §11.3 new risk row |
| Diagrams | `03_container_architecture`, `04_booking_sequence`, `12_backup_recovery` |
| Verification | **T**: delete a ticket key and the stream, then run `republish`; the same `ticket_ref` comes back, with one ticket per booking. |
| WBS | D3-01, D14-02, D16-01 |

### CR-12 — Pods hold no AWS credentials; AWS steps run as host timers

| Item | Detail |
| --- | --- |
| Finding | With IMDSv2 and hop limit 1, pods cannot use the instance role, yet the export and backup CronJobs needed AWS roles. No mechanism was specified. |
| Change | New **PLT-MH7-07**: pods hold no AWS credentials. The in-cluster CronJob only writes the extract or dump to a node-local path. Host systemd timers assume the export or backup role to upload to S3, push through the Files API and read SSM. |
| SRS items | PLT-MH7-07 (new), PLT-MH6-01, PLT-MH8-01, PLT-MH8-03, §4.5 *Export job*, §9 tree (`ops/node/`), captions of Fig 7-2, 7-7 |
| Diagrams | `10_data_pipeline`, `12_backup_recovery`, `14_deployment_prod` |
| Verification | **T**: from a pod, `aws sts get-caller-identity` fails and IMDS is unreachable. The host timer uploads under the export role, and that role is denied on the backup bucket. |
| WBS | D3-02, D7-01, D8-02, D15-02 |

### CR-13 — Refresh ECR pull credentials at every boot

| Item | Detail |
| --- | --- |
| Finding | ECR tokens last 12 hours and the node is stopped overnight, so the token has always expired at start. The first restarted pod could not pull its image. |
| Change | New **PLT-MH3-06**: refresh pull credentials at boot and on a timer, through the K3s image credential provider or a timer that rewrites `registries.yaml`. NFR-AVL-03 now lists pull credentials among the things that must recover after a start. |
| SRS items | PLT-MH3-06 (new), NFR-AVL-03, §9 tree |
| Diagrams | `14_deployment_prod` (host timers) |
| Verification | **D**: after an overnight stop and a morning start, delete a pod; its image pulls without manual steps. |
| WBS | D7-02, D8-02 |

### CR-14 — Boot-time secret sync and K3s secrets encryption

| Item | Detail |
| --- | --- |
| Finding | "Injected at runtime into Kubernetes Secrets" named no mechanism, and Kubernetes Secrets are not encrypted at rest by default. |
| Change | A boot script on the node (node role, decrypt on the project path only) writes the Kubernetes Secrets. K3s runs with `--secrets-encryption`. Jenkins never handles secret values. |
| SRS items | PLT-MH7-01, §9 tree |
| Diagrams | `14_deployment_prod` (host timers) |
| Verification | **I**: `k3s secrets-encrypt status` shows *Enabled*; Secrets exist after a start; Jenkins logs contain no values. |
| WBS | D7-02, D15-02 |

### CR-15 — Scrape PROD through one tunnel via the K3s API proxy

| Item | Detail |
| --- | --- |
| Finding | An SSM port-forward covers one port, but PROD has many scrape targets, so the design implied many tunnels. |
| Change | Prometheus on DEV uses the single SSM tunnel to the K3s API (`6443`), Kubernetes service discovery and the API-server proxy, with a read-only ServiceAccount. |
| SRS items | PLT-MH5-01, §4.5 *Prometheus → PROD*, caption of Fig 7-4 |
| Diagrams | `11_monitoring` |
| Verification | **D**: all PROD targets are *up* through one tunnel. Cutting the tunnel fires the target-down alert, and restoring it resolves the alert. |
| WBS | D11-01 |

### CR-16 — Re-issue the TLS certificate at every start

| Item | Detail |
| --- | --- |
| Finding | There is no Elastic IP, so the public IP changes at every start, and a certificate issued for yesterday's IP fails. Keeping the root CA key on the node would be a risk. |
| Change | At every start the node issues a server certificate for the current IP, signed by an intermediate CA kept in SSM. The root CA key stays offline. Evaluators trust the root once. |
| SRS items | PLT-MH7-05, NFR-AVL-03, §5.3 *Secrets*, §9 tree |
| Diagrams | `14_deployment_prod` (host timers) |
| Verification | **D**: after a start, `openssl s_client` shows the new IP in the SAN and a valid chain to the project root. |
| WBS | D7-02, D8-02 |

### CR-17 — Record that the SLI depends on the DEV VM

| Item | Detail |
| --- | --- |
| Finding | Blackbox probes run on the DEV VM. A sleeping workstation or a changed home IP would count as downtime against the 99% SLO. |
| Change | New assumption **AS-08** and a new risk row: the DEV VM must run during the service window, the workstation IP must stay approved, and every gap is recorded as an instrumentation incident. |
| SRS items | AS-08 (new), §11.3 new risk row |
| Diagrams | — |
| Verification | **A**: the SLI report lists every instrumentation incident with start, end and cause. |
| WBS | D12-02 |

### CR-18 — Back up after the service window, without a write freeze

| Item | Detail |
| --- | --- |
| Finding | "Quiesce writes, drain worker" named no mechanism, and freezing writes during service hours would hurt the SLO. |
| Change | The daily backup runs after the service window closes and before the stop, when no traffic or generator runs. This natural quiesce replaces the application-level freeze. The upload runs as a host timer under the backup role. Missing tickets after a restore are regenerated with `republish`. |
| SRS items | PLT-MH6-01, caption of Fig 7-5 |
| Diagrams | `12_backup_recovery` |
| Verification | **D**: the backup timestamp falls after the window closes; restore verification matches booking IDs, counts and sums. |
| WBS | D14-02, D16-01 |

### CR-19 — Memory budget includes relay, CronJob slot and DB settings

| Item | Detail |
| --- | --- |
| Finding | Planned limits added up to 2,176 Mi without the relay, the CronJobs or the surge pod, and no PostgreSQL connection or buffer settings were given. |
| Change | Fig 7-2 now plans about 2.4 GiB (services ≈ 2.1 GiB + `booking-relay` 128 Mi + one CronJob slot 128 Mi) against the 2.6 GiB target, leaving about 0.6 GiB for one surge pod. Starting values: php-fpm `pm=static` with a small pool; PostgreSQL `max_connections ≈ 40`, `shared_buffers = 128MB`. |
| SRS items | NFR-PERF-03, caption of Fig 7-2 |
| Diagrams | `14_deployment_prod` |
| Verification | **A**: the D9 pressure test (checkout + rolling update + backup) shows zero OOMKills and ≥ 10% free node memory (NFR-PERF-02). |
| WBS | D9-01 |

### CR-20 — Open question: how the lead approves PROD releases

| Item | Detail |
| --- | --- |
| Finding | Jenkins runs on the trainee's host-only DEV VM, so the lead cannot reach the approval step on their own. |
| Change | Added as open question 6 in §11.2 for a decision at CP1 (on-screen approval at the demo, or a time-boxed tunnel). |
| SRS items | §11.2 question 6 |
| Diagrams | — |
| Verification | **I**: the lead's decision is recorded in the CP1 Redmine evidence page. |
| WBS | D4-02 |

### CR-21 — Version 1.1, revision history, CR tags and archive

| Item | Detail |
| --- | --- |
| Finding | Changes must be traceable to their reason and recoverable to the earlier baseline. |
| Change | Version 1.1 in the document control table; a new revision-history row; a *Change register* row pointing to this log; a §1.5 convention explaining `CR-nn` tags. v1.0 archived in `docs/srs/archive/v1.0/`. |
| SRS items | Document control table, revision history, §1.5 |
| Diagrams | — |
| Verification | **I**: the archive checksums in §6 match the files. |
| WBS | D2-01 |

### CR-22 — Align Technical Specification v1 with SRS v1.1

| Item | Detail |
| --- | --- |
| Finding | `instructions.md` §1.3 requires later work, the SRS included, not to contradict the Phase 1 baseline. Technical Specification v1 contradicted SRS v1.1 in two places and did not mention three v1.1 design elements. It is not approved until CP1, so it can still be aligned. |
| Change (contradictions) | **Export identity** — before: "using a read-only booking identity"; after: "using the `export_ro` identity, which can read bookings and write only its watermark table" (follows CR-07). **Backup** — before: "before daily stop. Coordinate a short write quiesce and drain the worker during backup to obtain a consistent cross-service restore point."; after: "after the service window closes and before the daily stop. With no traffic and the generator off, this gives a consistent cross-service restore point without a write freeze; tickets missing after a restore are regenerated with `republish`." (follows CR-18, CR-11). |
| Change (additions) | `booking-relay` runs the background loops (CR-08) — in the `booking-service` contract and the pressure-test replica list. Management port `8081` for health, metrics and `/internal/*` (CR-09). Pods hold no AWS credentials; AWS steps run as host timers (CR-12). Header now reads "aligned with SRS v1.1". |
| Documents | `docs/Technical_Specification_v1.md` (7 edits, each tagged CR-22), `docs/pdf-guides/Technical_Specification_v1.pdf` regenerated |
| Verification | **I**: searching the specification for "quiesce" and "read-only booking identity" finds nothing; every CR-22 tag points to a v1.1 requirement. |
| WBS | D2-01 |

### CR-23 — Change-control rules in `AGENTS.md` and `instructions.md`

| Item | Detail |
| --- | --- |
| Finding | `AGENTS.md` allowed only `01_…09_` PDFs plus the SRS PDF in `docs/pdf-guides/`, so the change log and the scope and architecture PDF broke the rule, as the Phase 1 planning PDFs already did. Neither file told later sessions to log SRS changes, so v1.2 could be edited silently. |
| Change | `AGENTS.md`: the PDF Output Folder rule also allows `00_SRS_Change_Log_v<SRS version>.pdf`, `Seatly_Scope_and_Architecture.pdf` and the Phase 1 planning PDFs; a new **SRS Change Control** rule requires a `CR-nn` ID, an in-text tag, a change-log entry, an archive of the previous version, alignment of contradicted baseline documents and regenerated PDFs. `instructions.md` §3.C lists the change log and the archive folder as SRS outputs. |
| Documents | `AGENTS.md`, `instructions.md` |
| Verification | **I**: every file in `docs/pdf-guides/` matches an allowed name. |
| WBS | D2-01 |


### CR-24 — Revised schedule and the Documentation Guideline

| Item | Detail |
| --- | --- |
| Finding | On 5 Dec 2026 the trainer replaced the Handbook and the Deliverables and Timeline and added a Documentation Guideline. The engagement is now 19 working days. Checkpoint 4 and the final freeze fall on Thu 24 Dec at 17:00, with everything submitted and no changes afterwards. There is no feature freeze. The final presentation, live destroy, clean-up proof and reflection move to Mon 28 or Tue 29 Dec, with the order shared after Checkpoint 4. Documents 1–9 must be Markdown files in the repository under `docs/` with fixed names, each starting with its version and date. SRS v1.1 still described the old calendar (C-09) and the self-imposed PDF guides (PLT-MH10-02), and traced handover work to D18–D20. |
| Change | **SRS v1.2.** C-09 states the new calendar. PLT-MH10-02 now requires documents 01–09 in `docs/` per the Documentation Guideline instead of the nine PDF guides, which are withdrawn. PLT-MH10-03 dates the release declaration and slides to the final freeze. §1.4 adds [DG] and marks [HB] and [DT] as the December 2026 update. The baseline paths, §9 tree, §10.1 handover row and traceability rows for Must-haves 9 and 10 use the new names and the re-planned Tasks. Diagram links point to `../diagrams/`. From v1.2 the Markdown source is the controlled format; no PDF is generated. **Related documents.** BRD, WBS, project plan and technical specification moved into the repository as `docs/01-brd.md` … `docs/04-technical-specification.md` (v1.1 each). The WBS re-plans Week 4 (D14–D18) and adds D4-03. Decision records moved from `docs/decisions/` to `docs/adr/`. |
| SRS items | C-09, PLT-MH10-02, PLT-MH10-03, §1.4 [HB] [DT] [DG], header, §9 tree, §10.1 MH10 row, §11 traceability rows 9 and 10 |
| Diagrams | None changed. All sources and images moved to `docs/diagrams/`. |
| Documents | `docs/01-brd.md`, `docs/02-wbs.md`, `docs/03-project-plan.md`, `docs/04-technical-specification.md`, `docs/adr/`, `docs/srs/`, `instructions.md` |
| Verification | **I**: every date in documents 01–04 and the SRS matches the Deliverables and Timeline (December 2026 update); each document starts with a version and date line; the four files exist under the required names in GitHub; the Redmine Epics, Stories and Tasks match the WBS. |
| WBS | D4-03 |

### CR-25 — Admin control center and runtime environment badge

| Item | Detail |
| --- | --- |
| Finding | The owner asked for an admin control center (overview, event and inventory management, a bookings monitor, system status) and a redesigned customer UI with My Tickets and an environment badge. SRS v1.2 had no admin requirements. The public API cannot list all bookings, sum sales or create events, so an admin UI on the existing API would have to show invented data, which the project rules forbid. Exposing all bookings without authentication would break Must-have 7 and NFR-SEC-04. A build-time environment badge would break build once, promote everywhere (PLT-MH4-02). |
| Change | **SRS v1.3.** New §3.10 with FR-ADM-01…08: token-protected `/api/admin/*` routes (constant-time comparison, 401 or 503, fail closed), the admin endpoints in event-service and booking-service, masked customer email and no secret fields, and ingress rules. FR-WEB-09 adds navigation, My Tickets and an environment badge read from runtime `/config.json`. §4.3 adds IR-16…IR-22. No schema change (DR-DATA-04). Existing customer routes and responses are unchanged. **Related documents.** The WBS adds Story W2-C and Tasks D5-03…D5-05. The project plan adds the schedule risk. The technical specification lists the admin contract and runtime configuration. |
| SRS items | Header, revision history, FR-WEB-09, §3.10 FR-ADM-01…08, §4.3 IR-16…IR-22 |
| Diagrams | None changed. |
| Documents | `docs/02-wbs.md`, `docs/03-project-plan.md`, `docs/04-technical-specification.md`, `docs/README.md` |
| Verification | **T**: admin endpoints return 401 without the token and 503 when it is unset; responses contain masked emails and no secret fields; admin seat counts equal the public seat endpoint; every existing service and web test passes unchanged; Playwright covers the admin gate, overview, event creation and bookings monitor on the dev and production images. **I**: `/config.json` changes with `SEATLY_ENVIRONMENT` without a rebuild. |
| WBS | D5-03, D5-04, D5-05 (Story #660660; Tasks #660661, #660662, #660663) |

### CR-26 — Export login reads its watermark

| Item | Detail |
| --- | --- |
| Finding | DR-DATA-01 gave `export_ro` only `INSERT`/`UPDATE` on `export_watermarks`. The incremental export (PLT-MH8-01) must read the saved watermark to know where the next batch starts, and PostgreSQL also needs `SELECT` for an `UPDATE … WHERE` on that table. Under the v1.3 grant the first export would fail. Found while implementing D3-02. |
| Change | **SRS v1.4.** DR-DATA-01: the `export_ro` grant becomes `SELECT` on `bookings` and `SELECT`/`INSERT`/`UPDATE` on `export_watermarks` only. The login still has no write access to `bookings` and no access to other databases. Before: "`export_ro` has `SELECT` on `bookings` and `INSERT`/`UPDATE` on `export_watermarks` only." |
| SRS items | Header, revision history, DR-DATA-01 |
| Diagrams | None changed. |
| Documents | None. The technical specification already describes an export identity that "can read bookings and write only its watermark table". |
| Verification | **T**: exporter tests in `data/export/tests` prove `export_ro` cannot write `bookings` or connect to another database, and the watermark moves only after a verified upload. **D**: the D3-02 smoke run of 6 Dec 2026 read and advanced the watermark (Redmine #659613). |
| WBS | D3-02, D4-01 (Tasks #659613, #659614) |
---

## 4. Requirement ID index

**New requirement and register IDs in v1.1**

| ID | Section | Introduced by |
| --- | --- | --- |
| FR-BKG-12 | §3.5 Booking service | CR-03 |
| FR-BKG-13 | §3.5 Booking service | CR-11 |
| FR-BKG-14 | §3.5 Booking service | CR-08 |
| DR-DATA-06 | §5.2 Data requirements | CR-06 |
| PLT-MH3-06 | §7.3 MH3 | CR-13 |
| PLT-MH7-07 | §7.7 MH7 | CR-12 |
| AS-08 | §2.6 Assumptions | CR-17 |
| §11.2 question 6 | §11.2 Open questions | CR-20 |
| Two risk rows | §11.3 Key risks | CR-01, CR-11, CR-17 |

**Changed IDs** (no ID was removed or renumbered)

| ID | Changed by |
| --- | --- |
| FR-WEB-05 | CR-04 |
| FR-WEB-08 | CR-09 |
| FR-EVT-03 | CR-02, CR-05 |
| FR-EVT-06 | CR-02 |
| FR-BKG-01 | CR-05, CR-10 |
| FR-BKG-02 | CR-01, CR-04 |
| FR-BKG-07 | CR-04 |
| FR-BKG-08 | CR-01 (priority **S → M**, checkpoint **CP3 → CP2**) |
| FR-BKG-11 | CR-10 |
| FR-PAY-01 | CR-04 |
| FR-TKT-02 | CR-11 |
| FR-TKT-06 | CR-09 |
| FR-CMN-01 | CR-09 |
| IR-04, IR-08, IR-09, IR-11, IR-13, IR-14, IR-15 | CR-05, CR-10, CR-04, CR-04, CR-01, CR-11, CR-09 |
| DR-DATA-01, DR-DATA-03 | CR-07 |
| NFR-PERF-03 | CR-19 |
| NFR-AVL-03 | CR-13, CR-16 |
| PLT-MH5-01 | CR-15 |
| PLT-MH6-01 | CR-12, CR-18 |
| PLT-MH7-01, PLT-MH7-04, PLT-MH7-05 | CR-14, CR-09, CR-16 |
| PLT-MH8-01, PLT-MH8-03, PLT-MH8-04 | CR-07 + CR-12, CR-12, CR-05 + CR-06 |

The §11.1 traceability matrix now includes the new IDs: PLT-MH3-06 (MH3), FR-BKG-13 (MH6), PLT-MH7-07 (MH7) and DR-DATA-06 (MH8). FR-BKG-12 and FR-BKG-14 fall under the existing *App (enabler)* row.

**New requirement and register IDs in v1.3** <span class="cr">CR-25</span>

| ID | Section | Introduced by |
| --- | --- | --- |
| FR-WEB-09 | §3.3 Customer web UI | CR-25 |
| FR-ADM-01 … FR-ADM-08 | §3.10 Admin control center | CR-25 |
| IR-16 … IR-22 | §4.3 REST API catalogue | CR-25 |

---

## 5. Diagram changes

| Figure | Source file | Changes | CRs |
| --- | --- | --- | --- |
| 3-2 Booking sequence | `04_booking_sequence.mmd` | Hold returns the price snapshot; client key + request hash stored; payment key `charge:{booking_id}`; payment outcome saved before confirm; `confirmed_at`; relay publishes; Bearer token; QR rendered on read | 01, 04, 05, 06, 08, 10, 11 |
| 3-3 Booking state machine | `05_booking_state.mmd` | Expiry by lazy check or sweep; reconciler note; `confirmed_at` in the outbox note | 01, 03, 06, 08 |
| 4-1 Container architecture | `03_container_architecture.mmd` | New `booking-relay` with its edges; management port 8081 note and labels; ticket hash holds the reference only | 04, 08, 09, 11 |
| 5-1 `events_db` | `06a_erd_events_db.mmd` | `expires_at` note on lapsed holds | 02 |
| 5-2 `bookings_db` | `06b_erd_bookings_db.mmd` | New columns `event_title`, `event_starts_at`, `checkout_request_hash`, `payment_status`, `confirmed_at`; comments on token hash, amount, watermark precision and `export_ro` grant | 01, 04, 05, 06, 07, 10 |
| 5-3 `payments_db` | `06c_erd_payments_db.mmd` | Idempotency key format | 04 |
| 7-2 PROD memory budget | `14_deployment_prod.mmd` | `booking-relay`, CronJob slot, Σ ≈ 2.4 GiB, PostgreSQL settings, host timers | 08, 12, 13, 14, 16, 19 |
| 7-4 Monitoring | `11_monitoring.mmd` | One tunnel to the K3s API, API-server proxy | 15 |
| 7-5 Backup & recovery | `12_backup_recovery.mmd` | After the service window, no freeze; host timer upload; `republish` during rebuild | 11, 12, 18 |
| 7-7 Data pipeline | `10_data_pipeline.mmd` | `export_ro`, 5-minute bound, node-local extract, host timer upload | 07, 12 |

Diagrams 01, 02, 07, 08, 09 and 13 are unchanged.

### Impact on other documents

| Document | Impact |
| --- | --- |
| `docs/BRD.md` | None. The acceptance register is unchanged; CR-01, CR-04, CR-05 and CR-11 make its existing tests achievable. |
| `docs/Technical_Specification_v1.md` | Aligned by **CR-22**: the two contradictions (backup write quiesce, read-only export identity) are fixed and `booking-relay`, port 8081 and credential-free pods are added. Its PDF is regenerated. Technical Specification v2 records the measured, as-built values for CR-01…CR-19. |
| `AGENTS.md`, `instructions.md` | Updated by **CR-23**: PDF naming rule and SRS change-control rule. |
| `docs/WBS.md`, `docs/Project_Plan.md` | No new tasks. The work fits inside the WBS tasks listed per CR in §3. |
| `docs/diagrams/*.svg` | Re-rendered from the edited Mermaid sources (mermaid-cli 12.2.0 with Mermaid 12.4.1, white background — the same renderer output as v1.0). |

---

## 6. File register

<!-- FILE-REGISTER -->
SHA-256 checksums, shortened to the first 16 and last 8 hex digits. Recompute with `sha256sum <file>` (or `Get-FileHash` in PowerShell) to confirm a file has not changed since this log was issued.

**v1.0 baseline (archived, read-only)**

| File | Path | SHA-256 |
| --- | --- | --- |
| SRS source v1.0 | `docs/srs/archive/v1.0/SRS.md` | `a6135ee51530b920…dc28ed4e` |
| SRS PDF v1.0 | `docs/srs/archive/v1.0/00_SRS_and_Requirements_Justification_v1.0.pdf` | `6d9fabbe7b1d5df3…f10667a5` |
| Diagram 03_container_architecture v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/03_container_architecture.mmd` | `00f3593bd0b4474d…e00d59fa` |
| Diagram 04_booking_sequence v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/04_booking_sequence.mmd` | `e6bb09ece0841f5d…44d50b43` |
| Diagram 05_booking_state v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/05_booking_state.mmd` | `170f7594830a0395…ff4edc3c` |
| Diagram 06a_erd_events_db v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/06a_erd_events_db.mmd` | `95db1909d461a0b2…a85899fd` |
| Diagram 06b_erd_bookings_db v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/06b_erd_bookings_db.mmd` | `fef00bb7005d8458…72248f2f` |
| Diagram 06c_erd_payments_db v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/06c_erd_payments_db.mmd` | `e3d3ef8d63834125…4816847c` |
| Diagram 10_data_pipeline v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/10_data_pipeline.mmd` | `90a9a542eeed2cd0…b7dbea32` |
| Diagram 11_monitoring v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/11_monitoring.mmd` | `13dacf03136d1e01…1155a6a0` |
| Diagram 12_backup_recovery v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/12_backup_recovery.mmd` | `66ea5d1275315f22…f48be58f` |
| Diagram 14_deployment_prod v1.0 (.mmd) | `docs/srs/archive/v1.0/diagrams/14_deployment_prod.mmd` | `e74474f463220bbb…21e1a696` |

**v1.1 (archived by CR-24, read-only)**

| File | Path | SHA-256 |
| --- | --- | --- |
| SRS source v1.1 | `docs/srs/archive/v1.1/SRS.md` | `e3b16e0afeca7c83…d011c7e1` |
| SRS PDF v1.1 | `docs/srs/archive/v1.1/00_SRS_and_Requirements_Justification_v1.1.pdf` | `c8c6a9691aed09ed…479623d1` |
| Diagram 03_container_architecture v1.1 (.mmd) | `docs/diagrams/03_container_architecture.mmd` | `d27ec76e21e9250e…1e3dc354` |
| Diagram 04_booking_sequence v1.1 (.mmd) | `docs/diagrams/04_booking_sequence.mmd` | `7003ae089405d74a…d0041207` |
| Diagram 05_booking_state v1.1 (.mmd) | `docs/diagrams/05_booking_state.mmd` | `b642925d3927eafb…404ec2bd` |
| Diagram 06a_erd_events_db v1.1 (.mmd) | `docs/diagrams/06a_erd_events_db.mmd` | `73c4acc632b0fc87…6488cafa` |
| Diagram 06b_erd_bookings_db v1.1 (.mmd) | `docs/diagrams/06b_erd_bookings_db.mmd` | `cead86886adcf326…20961d8b` |
| Diagram 06c_erd_payments_db v1.1 (.mmd) | `docs/diagrams/06c_erd_payments_db.mmd` | `3604084d9056b757…9d74cf6d` |
| Diagram 10_data_pipeline v1.1 (.mmd) | `docs/diagrams/10_data_pipeline.mmd` | `3a1f403b781ec181…f2b8777c` |
| Diagram 11_monitoring v1.1 (.mmd) | `docs/diagrams/11_monitoring.mmd` | `18a09c460257b84f…5acc08d0` |
| Diagram 12_backup_recovery v1.1 (.mmd) | `docs/diagrams/12_backup_recovery.mmd` | `9d238ab45b67c7c8…1dcbfbbb` |
| Diagram 14_deployment_prod v1.1 (.mmd) | `docs/diagrams/14_deployment_prod.mmd` | `cd367fab5eedc855…74d4ce80` |

**Related documents changed by CR-22 and CR-23** (not archived; the before text is quoted in each CR)

| File | Path | CR | SHA-256 before | SHA-256 after |
| --- | --- | --- | --- | --- |
| Technical Specification v1 source | `docs/Technical_Specification_v1.md` | CR-22 | `e2c3e57ccea911b5…f81cc8e7` | `d54a509637dc058b…14714c0e` |
| Technical Specification v1 PDF | `docs/pdf-guides/Technical_Specification_v1.pdf` | CR-22 | `c5d5c8f54d56d037…881f2ce7` | `b60d63b4c1d7c99e…781c86be` |
| Project guardrails | `AGENTS.md` | CR-23 | `876fa41030252ff1…0341565e` | `77dc3f2e2c907d6a…f577f4ae` |
| Project instructions | `instructions.md` | CR-23 | `12cad8abce083022…af8e80f2` | `48ccbe671608d2fc…84a50ae5` |

**v1.2 (in Git history, tag `srs-v1.2`)**

| File | Path | SHA-256 |
| --- | --- | --- |
| SRS source v1.2 | `docs/srs/SRS.md` at commit `cb8a29d` (tag `srs-v1.2`) | `8d69e656fdec93a3…d93206b0` |

**v1.3 (in Git history, tag `srs-v1.3`)**

| File | Path | SHA-256 |
| --- | --- | --- |
| SRS source v1.3 | `docs/srs/SRS.md` at commit `bb8dc83` (tag `srs-v1.3`) | `1f16464d5be3a959…01cb8251` |

**v1.4 (current)**

| File | Path | SHA-256 |
| --- | --- | --- |
| SRS source v1.4 | `docs/srs/SRS.md` | `0f145b917fd2c6da…8488d9a3` |

**Related documents changed by CR-25**

| File | Path | CR | SHA-256 before | SHA-256 after |
| --- | --- | --- | --- | --- |
| Work Breakdown Structure | `docs/02-wbs.md` | CR-25 | `fc5451a8dde1b546…2455e750` | `17d65d399dc336f7…37dba0c0` |
| Project Plan | `docs/03-project-plan.md` | CR-25 | `1e989dd208c7d94c…ecd2f633` | `a06bee0aa4bfb1d1…cd8a6b69` |
| Technical Specification | `docs/04-technical-specification.md` | CR-25 | `a61e3079b343126b…41eefe83` | `7401e73f0c418cc6…966e857b` |

The v1.1 diagram sources above are unchanged in v1.2 and v1.3 and now sit in the repository at the same `docs/diagrams/` paths.

**Related documents changed by CR-24** (the before files are the v1.0 planning documents outside the repository)

| File | Path | CR | SHA-256 before | SHA-256 after |
| --- | --- | --- | --- | --- |
| Business Requirements | `docs/BRD.md` → `docs/01-brd.md` | CR-24 | `5fa66e9a50928b0b…d8547371` | `9edfda79cc4b4a75…373cbe11` |
| Work Breakdown Structure | `docs/WBS.md` → `docs/02-wbs.md` | CR-24 | `0a16912567d02a2c…255dbf95` | `fc5451a8dde1b546…2455e750` |
| Project Plan | `docs/Project_Plan.md` → `docs/03-project-plan.md` | CR-24 | `a8111424e7c8c7f6…f09768ab` | `1e989dd208c7d94c…ecd2f633` |
| Technical Specification | `docs/Technical_Specification_v1.md` → `docs/04-technical-specification.md` | CR-24 | `d54a509637dc058b…14714c0e` | `a61e3079b343126b…41eefe83` |
| Project instructions | `instructions.md` (outside the repository) | CR-24 | `48ccbe671608d2fc…84a50ae5` | `06fa8ca61cdb874a…70b9fac7` |

The `.svg` images are generated from the `.mmd` sources, so the sources are the controlled files. The v1.0 images are in the archive; the v1.1 images sit next to their sources in `docs/diagrams/`.
<!-- /FILE-REGISTER -->

---

## 7. Approval

| Role | Name | Decision | Date | Signature / Redmine link |
| --- | --- | --- | --- | --- |
| Author | Ahnaf Anan (trainee-30248) | Submitted with SRS v1.1 | 2 Dec 2026 | |
| Author | Ahnaf Anan (trainee-30248) | Submitted CR-24 with SRS v1.2 | 5 Dec 2026 | |
| Author | Ahnaf Anan (trainee-30248) | Submitted CR-25 with SRS v1.3 | 6 Dec 2026 | |
| Author | Ahnaf Anan (trainee-30248) | Submitted CR-26 with SRS v1.4 | 6 Dec 2026 | |
| Reviewer / Approver | Engineering lead | ☐ Approved ☐ Approved with changes ☐ Rejected | | |
