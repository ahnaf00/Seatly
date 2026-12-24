# Documentation

**Version 1.1 · 24 December 2026**

**Purpose:** Give the client, operators and the engineering lead the plan, the design, the decisions and the procedures to run Seatly without its author.

**Owns:** Project documentation.

**Talks to:** Read by operators and the engineering lead. Linked from each checkpoint evidence page in Redmine.

**Tech:** Markdown. Diagrams as Mermaid source (`.mmd`) with an exported image (`.svg`).

**Status:** The PROD rebuild passed on 22 December 2026. The release declaration remains a draft until the final checks on Thursday 24 December 2026 at 17:00 Dhaka.

**Requirements:** PLT-MH10-01 through PLT-MH10-03.

Each document starts with its version and date and is updated whenever the platform changes. Names and contents follow the Documentation Guideline.

| # | Document | File | Version · date | Due |
| --- | --- | --- | --- | --- |
| 1 | Business Requirements | [01-brd.md](01-brd.md) | 1.2 · 22 Dec 2026 | CP1 · Fri 4 Dec |
| 2 | Work Breakdown Structure | [02-wbs.md](02-wbs.md) | 1.2 · 6 Dec 2026 | CP1 · Fri 4 Dec |
| 3 | Project Plan | [03-project-plan.md](03-project-plan.md) | 1.4 · 22 Dec 2026 | CP1 · Fri 4 Dec |
| 4 | Technical Specification | [04-technical-specification.md](04-technical-specification.md) | 1.13 · 24 Dec 2026 | v1 at CP1, final at CP4 |
| 5 | Decision Records | [adr/](adr/) | Index 1.0 · 21 Dec 2026 | As decided, all by CP4 |
| 6 | Operations Runbook | [06-runbook.md](06-runbook.md) | 0.7 · 24 Dec 2026 | CP4 · Thu 24 Dec |
| 7 | Recovery Plan and Test Report | [07-recovery.md](07-recovery.md) | 0.5 · 22 Dec 2026 | CP4 · Thu 24 Dec |
| 8 | Cost Report | [08-cost-report.md](08-cost-report.md) | 0.3 · 22 Dec 2026 | CP4 · Thu 24 Dec |
| 9 | Release Declaration | [09-release-declaration.md](09-release-declaration.md) | 0.10 (draft) · 24 Dec 2026 | Final freeze · Thu 24 Dec, 17:00 |

### Accepted decision records

| Record | Version · date |
| --- | --- |
| [0001 · PHP service production image](adr/0001-php-service-image.md) | 1.0 · 5 Dec 2026 |
| [0002 · Jenkins CI user with an access key](adr/0002-jenkins-ci-user.md) | 1.0 · 21 Dec 2026 |
| [0003 · Production access model](adr/0003-production-access-model.md) | 1.0 · 22 Dec 2026 |
| [0004 · Images, scan gate and release by digest](adr/0004-images-and-scan.md) | 1.1 · 24 Dec 2026 |
| [0005 · Monitoring outside PROD](adr/0005-monitoring-placement.md) | 1.3 · 24 Dec 2026 |
| [0006 · Recovery backups](adr/0006-recovery-backups.md) | 1.0 · 22 Dec 2026 |
| [0007 · Kubernetes distribution](adr/0007-kubernetes-distribution.md) | 1.0 · 22 Dec 2026 |

### Supporting documents

- [Option 2 daily booking export](option2-auto-export.md) · v1.0 · 24 Dec 2026.
- [Monitoring](../ops/monitoring/README.md) · v1.2 · 24 Dec 2026.

Slides (at most eight) and the clean-up proof with reflection are submitted on Redmine, not stored here.

- [diagrams/](diagrams/) Diagram sources and images used by the documents.
- [srs/](srs/) Software requirements specification (v1.4 · 6 Dec 2026), its change log and archived versions.
