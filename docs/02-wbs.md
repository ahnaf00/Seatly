# Seatly work breakdown structure and Redmine plan

**Version 1.2 · 6 December 2026** · v1.2 adds Story W2-C, the admin control center (SRS CR-25, Redmine Story #660660), with Tasks D5-03…D5-05.

**Version 1.1 · 5 December 2026** · v1.0 (2 December) was the baseline. v1.1 applies the revised 19-day schedule: Checkpoint 4 and the final freeze on Thursday 24 December at 17:00, the presentation on Monday 28 or Tuesday 29 December, and no feature freeze. Week 4 is re-planned (D14–D18), D4-03 records the re-baseline, and the planning documents now live in this repository.

**Baseline · 2 December 2026.** Ahnaf Anan owns all work in `YSD_B6_DevOps_Final_Project — trainee-30248 (Ahnaf Anan)` under `YSD_B6_DevOps_Sep2026`. This is a plan for entry and reconciliation in the private subproject. Only the numeric IDs explicitly marked as existing were supplied in the brief. WBS identifiers are planning references.

## Epic and Story register

| Epic and period | Story reference and proposed subject | Client-visible completion |
| --- | --- | --- |
| W1 · Plan the engagement and run Seatly locally · D1–D4 · **existing #659081** | Existing Day 1 Story/Tasks **#659082–#659086** | Preserve all five records. Check their actual subjects, relationships and evidence. |
| W1 | W1-A · Approve the Seatly delivery plan | Four documents and a dated four-Epic Redmine plan are reviewable. |
| W1 | W1-B · Demonstrate booking and reporting locally | Local checkout issues a ticket and a booking extract reaches a real Databricks job through S3 and the Files API. |
| W2 · Run Seatly in reproducible DEV and PROD · D5–D9 | W2-A · Rebuild a working DEV environment | A fresh VM runs the tested services and preserves a booking through a database restart. |
| W2 | W2-B · Run the same application on AWS | The assigned node runs all workloads, can restart unattended and has traceable infrastructure. |
| W2 | W2-C · Operate Seatly through an admin control center (#660660, added by CR-25) | An operator sees events, inventory, bookings and mock sales, and adds an event, behind an admin token, while the customer journey keeps working unchanged. |
| W3 · Release changes safely and show service health · D10–D13 | W3-A · Promote and reverse a service change safely | A tested digest reaches PROD with approval and rolls back under continuous traffic. |
| W3 | W3-B · Detect a service failure before the customer reports it | Dashboards, SLI and alerts identify a failure and its recovery. |
| W3 | W3-C · Publish the first reconciled daily sales report | A private dashboard shows the checked daily booking count and sales total before the Week 4 recovery and replay tests. |
| W4 · Recover Seatly and hand it over · D14–D18 | W4-A · Restore bookings and publish trustworthy sales totals | Verified recovery, failure drills, daily reporting, safe replay and rebuild. |
| W4 | W4-B · Hand over an operable and costed platform | The lead can trace the release and costs, follow the runbook, and see the final AWS cleanup. |

Keep exactly four weekly Epics. The W4 handover Story spans Checkpoint 4, the final freeze and the presentation day. Use an existing Story where its outcome matches. Open a new Story under the listed Epic only for an uncovered outcome. Record the actual IDs against the local references when entered.

## Dated Tasks

Each row is one Task under its Story. Use the **Subject** as the verb-first Redmine subject and append the WBS ID for traceability. Use the three following columns as its description under **Goal**, **Approach** and **Done when**. The listed date is both start and due in December 2026. Hours are estimates, never time entries. Dates for Stories/Epics are the first and last child dates and estimated effort is the sum of child Tasks, including existing Day 1 estimates where applicable. Keep the assignee as Ahnaf, priority Normal unless blocking, and status New until work begins.

### W1 · Checkpoint 1 on Friday 4 December

**D1 · Tue 1 Dec.** Kickoff is represented by #659082–#659086 under #659081. Verify selection, private repository, collaborator access, first commit and Redmine links against those records. Day 2 starts at D2-01.

| ID | Dec | Parent | h | Subject | Goal | Approach | Done when / evidence |
| --- | --- | --- | ---: | --- | --- | --- | --- |
| D2-01 | 02 | W1-A | 4 | Define Seatly scope and architecture | Establish the acceptance baseline. | Cross-check six PDFs, reconcile Day 1 evidence, write BRD and technical v1. | Review links cover all ten must-haves, service ownership and AWS limits. Record outstanding Day 1 evidence and assumptions. |
| D2-02 | 02 | W1-A | 2 | Schedule the engagement in Redmine | Make dependencies, freezes and review dates visible. | Review the project plan and enter the WBS under four Epics after Phase 1 review. | Private Epic tree, dates, estimates and parent links reconcile to this file. |
| D2-03 | 02 | W1-B | 2 | Verify Week 1 prerequisites | Remove access and source blockers early. | Locate source, start local dependencies, check personal Databricks account and trainee AWS/MFA access. | Record working access and first local startup result or a same-day blocker with attempted fixes. |
| D3-01 | 03 | W1-B | 3 | Demonstrate a local booking | Exercise all four services and the customer UI. | Seed synthetic seats, reserve, pay and retrieve a ticket. Retry checkout and test declined payment. | Capture a booking ID, one successful ticket, decline result and passing service tests. |
| D3-02 | 03 | W1-B | 5 | Exercise the full Databricks path | Discover quota and access issues before CP1. | Bootstrap state/raw bucket and scoped identity from code, store the token in SSM, extract actual local booking data, push identical bytes to the Volume and run a small job. | Record dated source controls, S3 key, Volume path, checksum, job run ID and output count. |
| D4-01 | 04 | W1-B | 3 | Verify the Week 1 demonstration | Resolve smoke-run defects and repeat the journey. | Retry the failed step or replay the successful batch and compare identifiers and counts. | A dated successful end-to-end run and the local booking demonstration can be reproduced. |
| D4-02 | 04 | W1-A | 3 | Present Checkpoint 1 evidence | Obtain a decision on the plan and live milestone. | Post a short linked evidence page before the meeting. Show the local app, four documents, Redmine hierarchy and data-path run. | Record lead decision, service-window agreement, follow-ups and first-week cost checks. |
| D4-03 | 05 | W1-A | 3 | Re-baseline the plan to the revised 19-day schedule | Align the plan and documents with the updated Handbook, Deliverables and Timeline and the new Documentation Guideline. | Move the BRD, WBS, project plan and technical specification into `docs/` with the required names, versions and dates. Re-plan Week 4, close the guideline gaps, record SRS CR-24 and update the Redmine calendar. | The four CP1 documents are in GitHub under the required names, dates match the revised schedule, and Redmine matches this WBS. |

### W2 · Checkpoint 2 on Friday 11 December

| ID | Dec | Parent | h | Subject | Goal | Approach | Done when / evidence |
| --- | --- | --- | ---: | --- | --- | --- | --- |
| D5-01 | 07 | W2-A | 4 | Rebuild the DEV VM from Vagrant | Make DEV reproducible. | Provision Ubuntu, K3s and local access. Destroy and recreate the VM. | Fresh node becomes Ready without manual repair. Attach revision, rebuild time and DR-1 measurements. |
| D5-02 | 07 | W2-A | 4 | Package Seatly services | Build tested, small non-root images for all five deployables. | Define component images, run service tests and verify each runtime user. | Archive image sizes, test outputs and user IDs. Record the image design in the technical specification. |
| D5-03 | 06 | W2-C | 6 | Add authenticated admin APIs to the event and booking services | Give the admin panel real data without exposing customer data publicly. | Add /api/admin/* routes to event-service (event list with seat counts, create event with seats) and booking-service (paginated booking list with masked emails, status and sales summary), protected by a separate admin token compared in constant time. Add tests. | Admin routes return 401 without the token and correct data with it, all existing endpoints and tests pass, and the production images still build and run. |
| D5-04 | 06 | W2-C | 5 | Redesign the customer web experience | Give customers a modern, minimal and accessible booking experience. | Apply the new design system and navigation, redesign the four customer screens, and add My Tickets from the tab's session bookings, keeping every API contract and security rule. | FR-WEB-01…09 hold. Type check, lint, unit tests and build pass with zero warnings, and the browser journeys pass. |
| D5-05 | 07 | W2-C | 5 | Build the admin control center | Let an operator monitor events, inventory, bookings and platform status from one place. | Build /admin with overview, events and inventory, bookings monitor and system status, using the admin APIs with a token held only in sessionStorage. Show the environment from runtime configuration. | Admin views show real data, reject a missing or wrong token cleanly, and pass unit and browser tests on the dev and production images. |
| D6-01 | 08 | W2-A | 4 | Run the booking journey on DEV Kubernetes | Prove service isolation and persistence. | Deploy the five workloads, PostgreSQL and Redis with probes, limits and PVCs. Restart database pod. | All services become ready. The same booking and ticket remain retrievable. |
| D6-02 | 08 | W2-A | 4 | Verify a build automatically in DEV | Establish the tested path needed for PROD bootstrap. | Provision Jenkins, Git polling, scan and DEV smoke stages. Preserve the tested OCI manifest. | Link one successful build and one failing gate. Trace DEV digest to commit. |
| D7-01 | 09 | W2-B | 4 | Provision the assigned AWS network and identities | Establish scoped AWS access. | Extend Week 1 Terraform, apply the assigned CIDR, routes, security groups, role boundaries and secret paths. | Attach redacted plan, tags, boundaries and allowed sources. State is remote and locked. |
| D7-02 | 09 | W2-B | 4 | Bootstrap the production node and registry | Bring up exactly one eligible server and publish verified images. | Provision EC2, encrypted gp3 and ECR. Bootstrap K3s and reach it by SSM. Copy passing manifests. | Record node Ready, volume size/type, SSM session, ECR digests and clean follow-up plan. |
| D8-01 | 10 | W2-B | 4 | Deploy the first approved production baseline | Deliver a working PROD journey through the pipeline. | Apply isolated configuration and persistent storage. Release the DEV-verified digest with approval and smoke-test. | PROD booking, running digests, health checks and independent data are recorded. |
| D8-02 | 10 | W2-B | 4 | Recover the platform after scheduled shutdown | Control cost and start daily evidence collection. | Automate working-day start/stop with holiday exclusions. Schedule synthetic activity, export and backup before stop. | Capture a stop/start cycle, unattended healthy startup, first scheduled export and off-node backup or record a defect. |
| D9-01 | 11 | W2-B | 4 | Verify Kubernetes capacity and persistence | Test the 4 GiB constraint and data survival. | Measure requests, limits, peak memory, free disk and a surge replica. Restart a database pod and check a booking. | Show headroom, restart counts and the original records after recovery. Update the Kubernetes and AWS sections of the technical specification. |
| D9-02 | 11 | W2-B | 3 | Present Checkpoint 2 evidence | Demonstrate must-haves 1–3. | Link rebuilds, tagged resources and both booking journeys before the meeting. Review week’s cost and shutdown. | Record live review decision, follow-ups and weekend stop evidence. |

### W3 · Checkpoint 3 on Friday 18 December

| ID | Dec | Parent | h | Subject | Goal | Approach | Done when / evidence |
| --- | --- | --- | ---: | --- | --- | --- | --- |
| D10-01 | 14 | W3-A | 4 | Gate releases on tests and scan results | Block a known bad candidate. | Exercise test/scan failure and triage findings. Set release-tag approval, digest lookup and previous-good reference. | Failed build stops before push/promotion. DR-2, triage and passing run are linked. |
| D10-02 | 14 | W3-A | 4 | Promote one service by digest | Demonstrate a traceable single-service release. | Change one service, approve the validated release, deploy via SSM and run PROD verification automatically. | Approval, commit, ECR and runtime digests match. Other running service digests are recorded. Complete DR-3 and the release-flow section of the technical specification. |
| D11-01 | 15 | W3-B | 4 | Collect service health outside PROD | Keep both environments observable. | Deploy Prometheus/Grafana on DEV, establish secure scrape paths and label metrics. | Capture targets for every service, backlog, pod restarts and a DEV/PROD comparison. |
| D11-02 | 15 | W3-B | 4 | Detect failure and verify holiday shutdown | Notify the operator and respect the holiday. | Exercise Prometheus availability alerts and SNS notification. Configure CloudWatch CPU, status recovery alarm and seven-day logs. Verify stop before 16 Dec. | Attach alert and resolution timestamps, alarm action, log retention, cost check and stop event. |
| D12-01 | 17 | W3-A | 4 | Roll back a bad release under traffic | Verify the customer path remains available. | Probe continuously through a controlled failing update, restore the previous good digest and verify a checkout. | Attach probe count/failures, timing and restored digest. Any failed request reopens the acceptance task. |
| D12-02 | 17 | W3-B | 4 | Measure availability against the agreed objective | Give the lead an auditable service level. | Count expected and successful scheduled probes, check missing data and test tunnel loss. | Show period, numerator, denominator, SLO result and recovery alert. Complete DR-4 and the service-level section of the runbook. |
| D13-01 | 18 | W3-C | 4 | Validate staged daily reporting | Build a multi-day record before CP4. | Extend the scheduled path with typed Bronze/Silver/Gold, privacy rules, date controls, five checks and the private dashboard. | Reconcile a synthetic sales day against the source and preserve each day's run ID, controls and dashboard result. |
| D13-02 | 18 | W3-B | 3 | Present Checkpoint 3 evidence | Demonstrate must-haves 4–5 live. | Post linked evidence for release/rollback, monitoring and SLI. Show the pipeline and live alert. | Lead decision, evidence links, cost review and weekend stop are recorded. |

### W4 · Checkpoint 4 and final freeze on Thursday 24 December, 17:00

| ID | Dec | Parent | h | Subject | Goal | Approach | Done when / evidence |
| --- | --- | --- | ---: | --- | --- | --- | --- |
| D14-01 | 21 | W4-A | 4 | Prove safe replays and business alerts | Demonstrate a trustworthy report during faults. | Fail a quality check, verify email, rerun one date twice, backfill and rebuild Silver/Gold from retained raw. | Previous good report survives failure. Day/step/reason email and matching replay/rebuild totals are linked. Add the re-run and backfill steps to the runbook. |
| D14-02 | 21 | W4-A | 4 | Restore a verified booking backup | Establish a recovery point the client can inspect. | Restore private S3 backup into isolated storage. Compare linked bookings, payments, seats and tickets. | Attach backup time, checksum, latest verified record and DR-5 evidence. |
| D15-01 | 22 | W4-A | 4 | Measure application and node recovery | Establish incident-specific recovery times and data loss. | Exercise pod kill, database restart and node reboot. Track continuous probes and the last durable transaction. | Recovery test report contains failure/start/healthy times, record comparisons and measured RTO/RPO for each drill. |
| D15-02 | 22 | W4-B | 4 | Verify security and attributable costs | Confirm access boundaries and monthly cost. | Review secret handling, role denies, SGs, private data access and Cost Explorer. Reconcile resource inventory and usage. | Attach redacted evidence, dated spend, monthly projection and reviewed risk list. |
| D16-01 | 23 | W4-A | 5 | Rebuild PROD and restore business service | Test complete loss within the one-instance limit. | Preserve state, raw data and backup, replace the node sequentially, restore and complete a fresh booking. | Capture elapsed RTO, recovered watermark/RPO, original and new booking IDs and corrective actions. |
| D16-02 | 23 | W4-B | 3 | Assemble the handover pack and draft the release declaration | Make procedures executable from the evidence and prepare the freeze submission. | Update the final technical specification (architecture v2, hardening roadmap), decision records, `06-runbook.md`, `07-recovery.md` and `08-cost-report.md`. Draft `09-release-declaration.md` and at most eight slides from dated measurements. | A release, restore and cost check can be walked through from the documents. The declaration and slides agree with measured digests, SLI, RTO/RPO and cost. |
| D17-01 | 24 | W4-B | 4 | Verify the documents and tag the final release | Deliver every Checkpoint 4 and final-freeze artefact. | Check documents 01–09 and `docs/adr/` against the Documentation Guideline, including version and date lines. Verify both environments, record revisions and digests, and tag `v1.0-final`. | Every document in `docs/` matches what runs. The final tag, commit and PROD digests are recorded. |
| D17-02 | 24 | W4-B | 3 | Submit Checkpoint 4 and the final freeze | Demonstrate must-haves 6–10 and freeze the release by 17:00. | Post the evidence page linking restore, drills, report history, privacy, re-run and failure email, the documents, the release declaration and slides. Review the week's cost. Stop servers before 25 Dec. | Everything is on Redmine before 17:00. Decision, remaining issues and the stop before 25 Dec are recorded. No changes follow. |

### Presentation day · Monday 28 or Tuesday 29 December

The presentation order is shared after Checkpoint 4. Enter these Tasks dated 28 December and re-date them, with a history note, once the slot is known. The other day carries no project work.

| ID | Dec | Parent | h | Subject | Goal | Approach | Done when / evidence |
| --- | --- | --- | ---: | --- | --- | --- | --- |
| D18-01 | 28 | W4-B | 2 | Restart and verify the platform before the slot | Present a running platform after the holiday. | Start the PROD node and DEV VM, check health and the frozen digests, and complete a synthetic booking before the slot. | Both environments are healthy on the frozen digests before the slot starts. |
| D18-02 | 28 | W4-B | 2 | Demonstrate and defend the platform | Hand over the frozen system. | In about 20 minutes present the problem, solution and results. Show the live journey, a change reaching PROD, health and an alert, and one recovery. Answer questions. Start destroying AWS resources live at the end. | The handover decision and teardown start are recorded. |
| D18-03 | 28 | W4-B | 3 | Close the engagement and verify cleanup | Leave no billable project resources. | Finish teardown, inspect the billable inventory, capture the final cost view with billing lag noted, post the proof, write the reflection, close tickets and complete time logs. | Redmine holds same-day inventory proof, the reflection and closure of every Task, Story and Epic. |

## Redmine operating rules

- Work only in the trainee's private project. Use `New → In Progress → Closed`. Close each Task with dated proof a new reviewer can understand. Mark time honestly and keep only one or two tickets active.
- Log actual hours on Tasks each day, choosing Task Analysis, Task Execution, Task Testing, Task Reporting, Task Rework or Study. Include a one-line account of the work and the actual AI Contributed Hour. Retain original dates and explain a re-plan in ticket history.
- Link the Task, commit/PR, pipeline run or redacted output in both directions. A closed Story or Epic links its children's results. Use a linked Bug for a defect and an Incident with impact, cause and fix for degraded PROD. Record blocked work immediately with a `BLOCKED:` note and the remedies tried.
- Use available time below the eight-hour daily ceiling for review, evidence, cost checks and overruns. Confirm weekday shutdown and scheduled holidays. Preserve Tuesday/Friday cost checks, moving the later check to Thursday 24 December and the final check to the presentation day.

**Source.** Redmine Guideline · Deliverables and Timeline (December 2026 update), §2 day by day and §6 final week · Documentation Guideline, §1 · [Project plan](03-project-plan.md).
