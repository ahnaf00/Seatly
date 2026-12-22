# Seatly project plan

**Version 1.4 · 22 December 2026** · Records standing release approval after the DEV gates and the gate results used for the frozen release demo (#660630).

**Version 1.3 · 15 December 2026** · v1.3 records how monitoring handles the scheduled stops (Redmine #660615 and #660616).

**Version 1.2 · 6 December 2026** · v1.2 records the risk of the admin control center scope (SRS CR-25).

**Version 1.1 · 5 December 2026** · v1.0 (2 December) was the Checkpoint 1 baseline. v1.1 applies the revised schedule, adds risk impact and an engagement cost estimate, and replaces the PDF guides with the official document set.

**Planning baseline · 2 December 2026 · owner Ahnaf Anan.** Deliver a reproducible event-ticketing platform within 19 working days, from 1–29 December. The review boundary for Phase 1 is the four planning documents. The live demonstrations below are future checkpoint work.

## Starting point and source decisions

The project brief identifies Category 9 as approved and records W1 Epic #659081 and Day 1 Story/Tasks #659082–#659086. This working directory contained the two instruction files and six PDFs at intake. Application source, Git history, live tickets, AWS access and Databricks runs have not been verified here. At the start of D2, find the private repository and confirm the selection row, application-only first commit, engineering lead access, application readiness and Day 1 evidence against the existing tickets. Log and re-plan missing work in place. Preserve published history.

The five YSD6 final-project PDFs govern acceptance. The 39-page OpsFlow handbook supplies procedures for VM rebuilds, scan triage, digest promotion, monitoring, recovery drills and release records. Seatly follows the individual December engagement, the final-project Redmine workflow and the assigned AWS footprint. The revised official calendar (December 2026 update) has no feature freeze. Checkpoint 4 and the final freeze fall on **Thursday 24 December at 17:00**, when everything is submitted and changes stop. The final presentation is on **Monday 28 or Tuesday 29 December**, with the order shared after Checkpoint 4. Sources: Deliverables and Timeline (December 2026 update), §§1, 2 and 6 · OpsFlow reference, §§3–5 and 9–11.

## Delivery calendar

| When | Exit condition | Live review and evidence |
| --- | --- | --- |
| D1 · Tue 1 Dec | Kickoff baseline | Verify existing selection, repository and Redmine evidence on D2. |
| D2–D4 · 2–4 Dec · CP1 | Local application, approved plan, populated four-Epic Redmine plan and tested personal Databricks account | Show the booking journey, four planning documents and one real export → S3 → Files API → Volume → job run. Link source counts, object key and Databricks run in the checkpoint page. |
| D5–D9 · 7–11 Dec · CP2 | Both clusters and all workloads reproducible from code | Rebuild DEV, show PROD provisioning and tags, open Seatly in both environments and show persistence after a pod restart. |
| D10–D13 · 14–18 Dec · CP3 | Approved single-service promotion and monitored health | Trace commit → tests → scan → DEV → digest → PROD. Demonstrate rollback under continuous probes, then alert firing, resolution and measured SLI. |
| D14–D17 · 21–24 Dec · CP4 and final freeze | Reliable reporting, tested recovery, cost, handover pack and frozen release | Open the daily report, replay a date, show a failed check and its email, restore records, present drill timings, access review, final specification, decisions, recovery plan and test report, operations runbook and cost report. By **17:00 on 24 Dec**: tag `v1.0-final` and submit the release declaration (versions and digests, measured SLI, RTO/RPO, cost, known issues) and at most eight slides on Redmine. No changes afterwards. Stop servers before 25 Dec. |
| D18 · Mon 28 or Tue 29 Dec · presentation day | Live handover and closure | Restart the platform after the holiday and verify it before the slot. In about 20 minutes show results, the live journey, a change reaching PROD, health and an alert, and one recovery; answer questions; begin teardown live. Post same-day clean-up proof, reflection, ticket closure and time logs. |

The four Epics cover the four checkpoints. W4 also parents the presentation-day Tasks. Weekends and 16 December (Victory Day) and 25 December (Christmas) have no work scheduled. Record shutdown before both holidays and every weekend. Prepare a short linked Redmine evidence page **before** each checkpoint, linking the documents due at it. The client checks each milestone against the running platform and the Redmine evidence. A missed gate carries a recorded delay and must pass before the next gate.

## Work control

Ahnaf owns every task, Git change, demonstration and technical explanation. The lead approves checkpoints and the service objective. Passing the DEV gates is the client's standing approval for a tagged release to go to PROD. Use only the private trainee subproject. The [WBS](02-wbs.md) supplies the parent, dates, estimates and completion tests to enter into Redmine. Check existing tickets before adding any. Use real ticket numbers for Git references.

Start the day by naming the intended outcome and blockers on the active Task. Keep at most two tickets in progress. At the daily cut-off push completed work, update percent done, attach redacted, reproducible evidence, log actual time and AI hours accurately and verify scheduled shutdown. Record blocked work early with a `BLOCKED:` note, attempted remedies and a revised date. Close Stories after their Tasks and Epics after their Stories. Check the actual course cut-off with the lead.

Maintain one private GitHub repository. Use short-lived `feature/RM-<id>-<short-name>`, `fix/...` or `hotfix/...` branches, ticket-linked PRs, passing checks and merge commits. Use `refs #<ticket_id> <summary>` for each commit including merge commits. Merge to main for DEV, release with `v1.0.x` for gated promotion. Record third-party application provenance, licence and changes when applicable. Record significant decisions with problem, options, decision, reason, consequences and dated evidence.

## Dependencies and risks

| Risk or decision | Impact | When to resolve | Response and evidence |
| --- | --- | --- | --- |
| Day 1 source cannot be located or the local journey is incomplete | High: CP1 cannot pass | D2, before planning the CP1 demo | Check the existing ticket links and repository with the owner. Prioritize the smallest complete journey and the real data path. Tell the lead the same day if CP1 is at risk. |
| Week 1 access or Databricks quota blocks the test | High: CP1 data path and Must-have 8 slip | D2 access checks, D3 smoke run, D4 contingency | Use a personal Free Edition workspace and one tiny dated file. Bootstrap only the required AWS resources from Terraform. Attach exact sanitized errors and retry after permission or quota is available. |
| 4 GiB RAM is insufficient during rollout or backups | High: OOM kills break PROD and rollback | DEV pressure test before CP2 and PROD test before CP3 | Measure node headroom and OOM events with PHP concurrency capped and one surge pod. Serialize rollouts and batch jobs. Reduce memory demand and retest within the single-node allocation. |
| IAM denies compliant provisioning or tagging | Medium: PROD build delayed | Before each apply | Inspect the exact denied action, Owner, name, region, instance/storage settings and role boundary. Record any AWS object without tag support and ask the trainer about enforcement before proceeding with an affected resource. |
| Scheduled stops interrupt exports or monitoring | Medium: missing report days or false alerts | D3 design, D8 schedule, D11 alert test | Confirm academy timezone, work window, evaluator network range and notification destination. Leave time for retries and a verified backup before stop. Report missed runs on the next start. Monitoring runs on the DEV VM, so a PROD stop does not stop it. PROD alerts are sent only Mon–Fri 09:10–17:55 Dhaka and never on 16 or 25 Dec, and while the PROD tunnel is down only the tunnel alert is sent. The PROD node applies its monitoring overlay at first boot (proved at the rebuild #660626). |
| Node loss, backup corruption or duplicate ticket delivery | High: lost bookings or failed CP4 recovery | D9 persistence test, D14–D16 drills | Keep private off-node backups, replay confirmations idempotently and verify restored IDs and amounts. Include single-node downtime in results. |
| Thursday 24 December is overloaded: CP4 evidence, final tag, release declaration, slides and documents all fall due by 17:00 | High: an incomplete freeze cannot be fixed afterwards | Throughout W2–W4 | Write each document as its evidence appears (WBS tasks name the section). Draft the declaration and slides on D16. Keep D17 for verification and submission only, and submit before 17:00. |
| The live demo must show a change reaching PROD after the freeze | Medium: the demo conflicts with "no more changes" | Agree with the lead before 24 Dec | Demonstrate the delivery path with the frozen, already-approved digest and show the recorded change and its DEV gate results. Record the agreed demonstration in the release declaration. |
| The admin control center (Story #660660, CR-25) adds about 16 hours to Week 2, which is already planned at 39 hours, while Checkpoint 1 still needs the D3-02 data path | Medium: CP2 tasks slip | 6–8 Dec | Do the work on 6–7 Dec. Close D3-02 before starting Week 2 platform tasks. Keep the admin work additive so no existing test changes. If Week 2 slips, move the Jenkins work (D6-02) to the start of Week 3, before D10-01, and record the re-plan in the ticket history. |
| Presentation slot date is unknown until after CP4, and the platform must be running after the holiday | Medium: a cold start fails during the slot | D17 stop, D18 restart | Stop servers before 25 Dec. On the slot day, start DEV and PROD early, check health, frozen digests and a synthetic booking before the slot. Re-date the D18 Tasks once the order is shared. |

## Cost control

Working estimate for review in USD. For an illustrative month, allow 20 service days × 8 running hours, a 30 GB gp3 allocation for a full month, and one auto-assigned public IPv4 while running. The compute and disk rates below are **planning allowances**. Replace them with a dated Singapore Linux On-Demand quote and actual usage before the first provision. Confirm the assigned budget with the lead. The separate OpsFlow team budget applies to its November exercise.

| Component | Planning input | Scheduled month |
| --- | --- | ---: |
| EC2 | 160 h × $0.060/h allowance | $9.60 |
| Public IPv4 | 160 h × $0.005/h | $0.80 |
| gp3 | 30 GB-month × $0.12 allowance | $3.60 |
| Other usage | $5 allowance for S3, ECR, CloudWatch, notifications, scheduling, transfer and incidental usage | $5.00 |
| **Planning total** | Excludes tax and credits. Usage and any surplus CPU charges can change the result. | **$19.00** |

**Engagement estimate (1–29 December).** PROD runs from D7 (9 December) to D17 (24 December) and on the presentation day: 12 working days at up to 10 running hours each, with the volume retained from 9 to 29 December.

| Component | Planning input | Engagement |
| --- | --- | ---: |
| EC2 | 120 h × $0.060/h allowance | $7.20 |
| Public IPv4 | 120 h × $0.005/h | $0.60 |
| gp3 | 30 GB × 21 days (≈ 0.7 month) × $0.12 | $2.52 |
| Other usage | S3 state, raw and backup buckets, ECR, CloudWatch, SNS and scheduling, from D3 | $4.00 |
| **Engagement total** | Databricks Free Edition and GitHub carry no charge. Teardown starts live on the presentation day. | **≈ $14.32** |

At review, substitute observed hours, stored GB, image count, log volume, requests and transfer. Record cumulative spend and projected monthly spend. Check owner-filtered Cost Explorer at least twice each delivery week (e.g. Tue/Fri, Mon/Thu during holiday weeks), recording dated evidence even if billing lags. Check other attributable charges against the resource inventory. Review ECR retention, gp3 occupancy and seven-day logs. On the presentation day remove versioned bucket contents and the state backend last, after capturing evidence and confirming teardown scope. [AWS IPv4 pricing](https://aws.amazon.com/vpc/pricing/) · [AWS Pricing Calculator](https://calculator.aws/) · Academy AWS Guideline.

## Documentation and handover

Documents live in this repository under `docs/`, in Markdown, with the names the Documentation Guideline requires. Each starts with its version and date and is updated whenever the platform changes. Diagrams are kept as source (`.mmd`) and image (`.svg`) under `docs/diagrams/`. Each document is written as its evidence appears, in the WBS Task named for it, not at the end.

| # | Document | File | Due |
| --- | --- | --- | --- |
| 1 | Business Requirements | [`01-brd.md`](01-brd.md) | CP1 · 4 Dec |
| 2 | Work Breakdown Structure | [`02-wbs.md`](02-wbs.md) | CP1 · 4 Dec |
| 3 | Project Plan | `03-project-plan.md` (this file) | CP1 · 4 Dec |
| 4 | Technical Specification | [`04-technical-specification.md`](04-technical-specification.md) | v1 at CP1, final at CP4 |
| 5 | Decision Records | [`adr/`](adr/) | As decided, all by CP4 |
| 6 | Operations Runbook | `06-runbook.md` | CP4 · 24 Dec |
| 7 | Recovery Plan and Test Report | `07-recovery.md` | CP4 · 24 Dec |
| 8 | Cost Report | `08-cost-report.md` | CP4 · 24 Dec |
| 9 | Release Declaration | `09-release-declaration.md` | Final freeze · 24 Dec, 17:00 |
| 10 | Presentation slides (at most 8) | On Redmine | Final freeze · 24 Dec, 17:00 |
| 11 | Clean-up proof and reflection | On Redmine | Presentation day |

The technical specification's final version shows architecture v2 as built, and distinguishes the costed future high-availability design. The Trivy triage table is kept with the release records. The SRS and its change log are supporting material under [`srs/`](srs/), changed only through numbered change requests.
