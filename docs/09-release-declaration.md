# Seatly release declaration

**Version 0.1 (draft) · 18 December 2026** · D16-02, Redmine #660629.

This declaration identifies the PROD release and brings together its service level, recovery results, cost and open issues.

Fill in the final values at the final freeze on Thursday 24 December at 17:00. Add the freeze checklist under D17-01 (#660630). Submit the declaration and at most eight slides on Redmine under D17-02 by the deadline.

## Release identity

| Field | Value | Where to read it |
| --- | --- | --- |
| Release tag | To record at the final freeze | Git tags. Verify the planned final tag `v1.0-final` against the deployed commit. Read the deployment tag from the Jenkins release parameter `PROD_RELEASE_TAG`. |
| Git commit | To record at the final freeze | Full commit in the Jenkins release build description. Compare it with the commit referenced by the final tag. |
| Approval/ticket | To record at the final freeze | Revision confirmed at the Jenkins PROD approval step and the corresponding Redmine release decision. |
| PROD deploy time | To record at the final freeze | UTC verification timestamp in the successful release build’s `ci-results/prod/deploy-<revision>.txt`. |

Freeze demonstration agreement: To record at the final freeze. Identify the approved digest and the recorded change to show.

## Versions and digests in PROD

| Component | Image | Digest in PROD | Same digest in DEV |
| --- | --- | --- | --- |
| Web frontend | `seatly-web` | To record at the final freeze | To record at the final freeze |
| Events | `event-service` | To record at the final freeze | To record at the final freeze |
| Bookings and booking relay | `booking-service` | To record at the final freeze | To record at the final freeze |
| Payments | `payment-service` | To record at the final freeze | To record at the final freeze |
| Ticket worker | `ticket-worker` | To record at the final freeze | To record at the final freeze |
| PostgreSQL | `postgres` | To record at the final freeze | To record at the final freeze |
| Redis | `redis` | To record at the final freeze | To record at the final freeze |
| Web metrics exporter | `nginx-prometheus-exporter` | To record at the final freeze | To record at the final freeze |

Use the release build’s archived `deploy/kubernetes/overlays/prod/release/kustomization.yaml` for the image pins. Check them against the running image IDs. The deploy report covers the application pods and the web exporter. Read the PostgreSQL and Redis image IDs from their running pods.

Compare the five built images with the archived DEV `deploy/kubernetes/overlays/dev/release/digest-record.json` and `ci-results/prod/promotion-*.json`. For the three third-party images, compare with the DEV release component and running containers. Enter the verified DEV digest beside its PROD counterpart.

## Service level

Availability target: at least 99% successful one-minute browse probes during scheduled service hours (`docs/01-brd.md:51`, NFR-AVL-01).
Measured PROD availability: **To record at Checkpoint 4**.

Use `ops/monitoring/sli-report.sh` for the completed PROD reporting window. Record the dates and divide successful home and events probes by scheduled probes across both entries. Count missing probes as failures. Use the report’s adjusted denominator only if every gap has a documented instrumentation incident. State which denominator was used (`docs/06-runbook.md:65`).

## Recovery

The full rebuild and restore RTO target is 60 minutes or less, from service loss to a successful end-to-end probe. The RPO target is at most one scheduled working day of bookings lost. Use the newest verified recovered transaction to measure loss (`docs/srs/SRS.md:482`, `docs/srs/SRS.md:483`).

| Drill | Evidence to record | Measured result |
| --- | --- | --- |
| Isolated restore · D14-02 #660624 | Backup time and checksum, linked record checks and newest verified booking | To record on 21 December |
| Pod failure · D15-01 #660625 | Time to healthy probes and last durable transaction | To record on 22 December |
| Database restart · D15-01 #660625 | Time to healthy probes and last durable transaction | To record on 22 December |
| Node reboot · D15-01 #660625 | Time to healthy probes and last durable transaction | To record on 22 December |
| Full rebuild · D16-01 #660626 | Elapsed time through a fresh booking and loss since the latest recovered booking | To record on 23 December |

Record elapsed time and data loss for each timed drill in `docs/07-recovery.md`. The proposed backup decision [0006](adr/0006-recovery-backups.md) describes the restore checks.

## Cost

Planned engagement spend: approximately USD 14.32 (`docs/03-project-plan.md:73`).
Actual engagement spend: **To record at Checkpoint 4**. Use the dated cumulative spend in `docs/08-cost-report.md` and state the billing cutoff.

## Known issues

- CI uses a long-lived access key. The key is rotated every 90 days and deactivated when no release is planned (`docs/04-technical-specification.md:214`).
- The allowed SSM document lets the CI key run any command as root on the PROD node (`docs/04-technical-specification.md:215`).
- TLS uses a self-signed certificate. The private CA is pending, so the PROD smoke probe skips certificate verification (`docs/04-technical-specification.md:216`).
- The scheduled generator and export are unimplemented. The first scheduled export is a recorded defect (`docs/04-technical-specification.md:217`).
- Rotating an SSM secret updates the Kubernetes Secret at the next boot. Running consumers are not restarted (`docs/04-technical-specification.md:218`).
- The AWS CLI on the node is not version-pinned (`docs/04-technical-specification.md:219`).
- The rendered user data is close to the 16 KB EC2 limit (`docs/04-technical-specification.md:220`).
- A cold boot without a booking-service restart still needs to be observed (`docs/04-technical-specification.md:221`).
- Deployed digests are rescanned only on a subsequent build (`docs/04-technical-specification.md:112`).

The [hardening roadmap](04-technical-specification.md#hardening-roadmap) gives the action and target for each item.

## Handover pack

| Document | File or directory |
| --- | --- |
| 01 · Business requirements | [01-brd.md](01-brd.md) |
| 02 · Work breakdown structure | [02-wbs.md](02-wbs.md) |
| 03 · Project plan | [03-project-plan.md](03-project-plan.md) |
| 04 · Technical specification, architecture v2, hardening roadmap and scan triage | [04-technical-specification.md](04-technical-specification.md) |
| 05 · Decision records | [adr/](adr/) |
| 06 · Operations runbook | [06-runbook.md](06-runbook.md) |
| 07 · Recovery plan and test report | `docs/07-recovery.md` |
| 08 · Cost report | `docs/08-cost-report.md` |
| 09 · Release declaration | [09-release-declaration.md](09-release-declaration.md) |

## Redmine slide outline

1. Release identity — final tag, deployed commit, approval and PROD deploy time.
2. Image versions — running PROD digests and their DEV counterparts.
3. Availability — reporting window, target, measured SLI and treatment of missing probes.
4. Recovery — restore evidence, drill results and full rebuild against RTO and RPO targets.
5. Cost — planned engagement spend and dated actual spend.
6. Known issues — outstanding work and the hardening roadmap.
7. Handover — where to find the specification, operating procedures, decisions and release evidence.

## Sign-off

| Field | Value |
| --- | --- |
| Prepared by | To record at the final freeze |
| Reviewed by | To record at the final freeze |
| Date | To record at the final freeze |
