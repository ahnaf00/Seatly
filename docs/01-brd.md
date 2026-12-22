# Seatly business requirements

**Version 1.2 · 22 December 2026** · Clarifies the assigned PROD network ranges (#660630).

**Version 1.1 · 5 December 2026** · v1.0 (2 December) was the Checkpoint 1 baseline. v1.1 adds assumptions and constraints and applies the revised schedule (final freeze Thursday 24 December, 17:00).

**Decision requested at Checkpoint 1, Friday 4 December 2026.** Approve the scope and acceptance tests below for Seatly, the Category 9 Event Ticketing project. Ahnaf Anan (`trainee-30248`) owns delivery. The engineering lead represents the client and accepts the checkpoints. This document records proposed requirements. Acceptance evidence belongs in the trainee’s private Redmine project.

## The client’s problem

A ticketing business needs to release changes without interrupting checkout, recover bookings after a failure and see how many bookings became sales each day. A successful demonstration follows one synthetic booking from a seat reservation to a ticket and then to a reconciled daily total. The platform must remain operable by someone who did not build it.

## Business journey and boundaries

| Actor | Outcome | Acceptance example |
| --- | --- | --- |
| Customer | Browse an event, reserve an available seat, complete mock checkout and retrieve the digital ticket. | Two requests for the same last seat yield at most one confirmed booking. Retrying a successful checkout returns the same payment and ticket. |
| Ticketing operations | Distinguish reservations awaiting payment from confirmed sales and see delayed ticket issuance. | A confirmed booking survives a worker restart. Processing it again yields the same ticket reference. A declined payment produces no ticket. |
| Business reviewer | Open a private daily report and see the date, confirmed booking count, mock sales total and breakdown by event. | The sample day's published count and monetary sum agree with the booking source. A failed check preserves the last good report and sends an actionable email. |
| Platform operator | Release one service, detect a failure, restore service and explain cost. | Follow the release or recovery procedure from the handover pack, then trace the observed result to a Redmine Task. |

Use synthetic customers and mock payments. The engagement covers the booking journey needed to test the platform, the delivery pipeline, environments, reporting and handover. Real payment processing, paid domains or certificates, additional product features and a second production node fall outside scope. Production serves an agreed working-hours window and shuts down daily. The single host limits availability during node or volume failure.

## Acceptance register

| Must-have | Acceptance test | Proof for the client | Gate |
| --- | --- | --- | --- |
| 1. DEV and PROD | Complete a synthetic booking on the local VM and on the assigned AWS node. Verify independent configuration and records. | Two environment-labelled journeys and booking references. | CP2 |
| 2. Rebuild from code | Recreate the VM from Vagrant and provision PROD from Terraform and automated bootstrap. | Rebuild transcript, state location, source revision and clean follow-up plan. | CP2, timed recovery at CP4 |
| 3. Containers on Kubernetes | Show the UI, four business services and both stores running in each cluster. Recreate a database pod and retrieve the booking. | Workload readiness, image identifiers, persistent volumes and before/after record. | CP2 |
| 4. Safe releases | Change one service, pass tests and the scan, verify DEV, approve its release and observe the same digest in PROD. Roll back a bad release while probing the customer path. | Failed gate and successful build links, approval, digest comparison, previous digest restored and zero failed requests during rollback. | CP3 |
| 5. Visible health | View service and workload metrics for both environments. Trigger and resolve an availability alert. Compare observed availability with the agreed target. | Dashboard, alert and recovery timestamps, counted successes and eligible probes. | CP3 |
| 6. Recovery | Restore an off-instance backup and verify business records. Time a pod loss, database restart, reboot and full rebuild on the single host allocation. | Restored IDs and totals, outage timeline, measured recovery time and verified data-loss interval. | CP4 |
| 7. Security | Demonstrate least privilege, restricted ingress, private data and secret handling for every delivery stage. | Redacted IAM, network and secret-access checks including a denied out-of-scope request and a scan report. | CP4 |
| 8. Daily data | Export changed bookings, keep immutable raw files, push to Databricks, run five checks and open the dashboard. Fail a check, replay a date and rebuild from raw. | Week 1 full-path smoke run. At CP4 show dated run history, failed-day email, stable totals on replay and rebuild comparison. | CP1 smoke, CP4 acceptance |
| 9. Cost | Measure actual spend at least twice weekly, estimate monthly cost, verify scheduled stops and post-handover cleanup. | Cost Explorer dates and filter, estimate assumptions, stop/start history, final resource inventory. | CP4; clean-up proof on the presentation day |
| 10. Handover | Operate, release, diagnose and recover Seatly by following versioned instructions. | As-built specification, decision records, runbook, recovery tests, cost report and a timed walkthrough. | CP4 and final freeze, Thu 24 Dec 17:00 |

## Assumptions and constraints

| Area | Assumption or constraint |
| --- | --- |
| Time | 19 working days, 1–29 December 2026. Checkpoints on 4, 11 and 18 December. Checkpoint 4 and the final freeze fall on Thursday 24 December at 17:00, with everything submitted and no changes afterwards. Final presentation on Monday 28 or Tuesday 29 December, with the platform restarted before the slot. No work on 16 and 25 December; servers stop before both. |
| Region and network | AWS `ap-southeast-1`, VPC `10.15.0.0/16`, public subnet `10.15.1.0/24`. These are the trainer-assigned values used by PROD. |
| Compute and services | Exactly one `t3a.medium` (2 vCPU, 4 GiB) with gp3 ≤ 30 GB. No EKS, RDS, NAT gateway, Elastic IP or load balancer. Only the AWS services the AWS Guideline allows. |
| Cost | Kept low by stopping the instance outside working hours and before weekends and holidays. Engagement estimate and assumptions are in the [project plan](03-project-plan.md#cost-control). Checked in Cost Explorer at least twice a week. |
| Access | Own IAM user with MFA. Every custom role carries the five tags and the trainee permissions boundary. Secrets live only in SSM Parameter Store. |
| Data | Synthetic customers and mock payments only. No real personal or card data. |
| Reporting | Databricks Free Edition: one 2X-Small SQL warehouse, at most five concurrent job tasks, a daily quota. Only the day's data is processed, once per day. |

## Proposed service commitments

Agree the service window and targets with the lead at CP1. Initial targets are 99% successful one-minute customer probes during scheduled service hours, ticket issuance within 60 seconds for a healthy synthetic checkout, full rebuild and restore within 60 minutes, and at most one scheduled working day's booking activity at risk under the daily backup policy. Record wall-clock recovery and data loss as well, including across holidays. The release declaration must give measured values and known gaps. Planned target values alone do not establish acceptance.

The [project plan](03-project-plan.md) sets the dates, risks and review procedure. The [technical specification](04-technical-specification.md) defines how the tests work. The [WBS](02-wbs.md) maps each activity to its Redmine parent and evidence.

**Source requirements.** Final Project Handbook (December 2026 update), §§1–10 · Deliverables and Timeline (December 2026 update), §§1–6 · Documentation Guideline, §1 · Data Engineering Guideline, pp. 1–2.
