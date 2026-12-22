# Documentation

**Version 1.0 · 22 December 2026**

**Purpose:** Give the client, operators and the engineering lead the plan, the design, the decisions and the procedures to run Seatly without its author.

**Owns:** Project documentation.

**Talks to:** Read by operators and the engineering lead. Linked from each checkpoint evidence page in Redmine.

**Tech:** Markdown. Diagrams as Mermaid source (`.mmd`) with an exported image (`.svg`).

**Status:** Documentation index v1.0. The BRD is v1.2, the WBS is v1.2 and the project plan is v1.4. The technical specification is v1.10 and the SRS is v1.4. Accepted decision records: [0001](adr/0001-php-service-image.md) v1.0, [0002](adr/0002-jenkins-ci-user.md) v1.0, [0003](adr/0003-production-access-model.md) v1.0, [0004](adr/0004-images-and-scan.md) v1.0, [0005](adr/0005-monitoring-placement.md) v1.0, [0006](adr/0006-recovery-backups.md) v1.0, [0007](adr/0007-kubernetes-distribution.md) v1.0. [Decision record index](adr/README.md) v1.0. The runbook is v0.6 and the recovery report is v0.5. The cost report is v0.3. The release declaration is v0.7 (draft). The PROD rebuild passed on 22 December 2026. Record the final values for document 9 by the final freeze on Thursday 24 December 2026 at 17:00 Dhaka.

**Requirements:** PLT-MH10-01 through PLT-MH10-03.

Each document starts with its version and date and is updated whenever the platform changes. Names and contents follow the Documentation Guideline.

| # | Document | File | Due |
| --- | --- | --- | --- |
| 1 | Business Requirements | [01-brd.md](01-brd.md) | CP1 · Fri 4 Dec |
| 2 | Work Breakdown Structure | [02-wbs.md](02-wbs.md) | CP1 · Fri 4 Dec |
| 3 | Project Plan | [03-project-plan.md](03-project-plan.md) | CP1 · Fri 4 Dec |
| 4 | Technical Specification | [04-technical-specification.md](04-technical-specification.md) | v1 at CP1, final at CP4 |
| 5 | Decision Records | [adr/](adr/) | As decided, all by CP4 |
| 6 | Operations Runbook | [06-runbook.md](06-runbook.md) | CP4 · Thu 24 Dec |
| 7 | Recovery Plan and Test Report | [07-recovery.md](07-recovery.md) | CP4 · Thu 24 Dec |
| 8 | Cost Report | [08-cost-report.md](08-cost-report.md) | CP4 · Thu 24 Dec |
| 9 | Release Declaration | [09-release-declaration.md](09-release-declaration.md) | Final freeze · Thu 24 Dec, 17:00 |

Slides (at most eight) and the clean-up proof with reflection are submitted on Redmine, not stored here.

- [diagrams/](diagrams/) Diagram sources and images used by the documents.
- [srs/](srs/) Software requirements specification (v1.4), its change log and archived versions.
