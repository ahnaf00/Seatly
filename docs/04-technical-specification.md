# Seatly technical specification

**Version 1.14 (v2, as built) · 24 December 2026** · Records the second Week 4 cost check and marks the multi-zone extras as unpriced (#660631).

**Version 1.13 (v2, as built) · 24 December 2026** · Updates the release, Alloy scan and reporting limits (#660631).

**Version 1.12 (v2, as built) · 23 December 2026** · Records the filtered PROD application logs sent to Grafana Cloud in v1.0.14 (#660630).

**Version 1.11 (v2, as built) · 23 December 2026** · Records the PROD collector that sends metrics to Grafana Cloud in v1.0.13 (#660630).

**Version 1.10 (v2, as built) · 22 December 2026** · Updates diagram notes, repository layout, access, disk use, recovery results and the accepted decision register (#660630).

**Version 1.9 (v2, as built) · 22 December 2026** · v1.9 records the full PROD rebuild result (#660626, #660629).

**Version 1.8 (v2, as built) · 21 December 2026** · v1.8 adds architecture v2 as built, the hardening roadmap, the scan triage summary and the decision records for DR-1 and DR-5 (#660629).

**Version 1.7 (v1, design) · 21 December 2026** · v1.7 records automatic PROD promotion for tagged commits that pass the DEV gates (#660612).

**Version 1.6 (v1, design) · 17 December 2026** · v1.6 links DR-4 to its decision record (#660617).

**Version 1.5 (v1, design) · 14 December 2026** · v1.5 describes the release flow as built (#660612), links DR-3 to its decision record and updates the cold-boot known gap.

**Version 1.4 (v1, design) · 10 December 2026** · v1.4 adds the PROD baseline as implemented in Week 2 (#660605, #660606): cluster bootstrap, secrets, release, backup and power schedule. It also adds the AWS roles and the Jenkins CI user, the known gaps, and the measured capacity (D9-01, #660607), and corrects the SSM path of the admin API token (#660603).

**Version 1.3 (v1, design) · 7 December 2026** · v1.3 records the production image design (WBS D5-02).

**Version 1.2 (v1, design) · 6 December 2026** · v1.2 adds the admin API contract and runtime web configuration (SRS CR-25).

**Version 1.1 (v1, design) · 5 December 2026** · v1.0 (2 December) was the Checkpoint 1 design. v1.1 adds the architecture, deployment and network diagrams, a tool-choice table and links to the decision records. The final version (v2, as built) is due at Checkpoint 4.

**Design for review · 2 December 2026 · aligned with SRS v1.2.** <span class="cr">CR-22</span> The production constraint is one 2-vCPU, 4 GiB `t3a.medium` in `ap-southeast-1`. DEV carries the build and monitoring load. Architecture v1 records the design assumptions. Architecture v2 and the measured capacity table give the observed results.

## Architecture v1

![Container architecture: services, synchronous REST calls, the Redis stream and data ownership](diagrams/03_container_architecture.svg)

*Containers, synchronous REST calls, the asynchronous Redis stream and data ownership. Source: [`diagrams/03_container_architecture.mmd`](diagrams/03_container_architecture.mmd).*

| Boundary | Flow across the boundary | Responsibility |
| --- | --- | --- |
| Customer → Seatly | Approved client browser → HTTPS ingress → Vue web UI and booking/event HTTP routes | Serve the booking journey. Allow only agreed client sources. Keep service administration, health and metrics routes private. |
| Inside each cluster | Booking → event and payment APIs. Booking confirmation → Redis stream → ticket worker. Booking API → worker to retrieve issued ticket. | Each service owns its writes. Retries use a stable booking ID. |
| Workstation → DEV | Vagrant Ubuntu VM → single-node K3s → `seatly-dev` | Host-local browser reaches DEV. Jenkins, Prometheus, Grafana and alerting run in the VM outside PROD. |
| Delivery → PROD | Private GitHub → Jenkins → tests/build/scan → DEV verification → ECR → approved release → PROD K3s | Preserve the tested image digest. Jenkins reaches a restricted deploy identity through SSM. |
| AWS production | Assigned account → VPC `10.15.0.0/16` → public subnet `10.15.1.0/24` → one EC2 node → `seatly-prod` | Internet gateway and route provide outbound access. The node has one encrypted gp3 allocation up to 30 GB total for OS, images and persistent data. |
| Operations | DEV collector → authenticated SSM tunnel → private PROD scrape endpoint. EC2 → CloudWatch → SNS. Backup job → private S3. | Keep monitoring available when PROD fails. Alert separately on missing monitoring data. |
| Business data | Booking database → dated incremental file → private S3 raw object → same bytes via Files API → private Unity Catalog Volume → Bronze → Silver → Gold → sales dashboard | The platform initiates the upload. Source totals and a run identifier travel with the batch. |

## Architecture v2 (as built)

DEV and PROD each run a single K3s node. They share the workload definitions and tested images. PROD seeds its own catalogue. The web UI, event and booking APIs, payment service, ticket worker, booking relay and hold-expiry job run alongside PostgreSQL and Redis. PostgreSQL holds the three service databases. Both stores use local-path volumes, so pod recovery still depends on the node. Namespace policy denies incoming connections by default and permits the documented service paths. The relay publishes booking confirmations to Redis for the ticket worker. (`deploy/kubernetes/base/kustomization.yaml:3`, `deploy/kubernetes/base/postgres.yaml:100`, `deploy/kubernetes/base/redis.yaml:94`, `deploy/kubernetes/base/network-policies.yaml:4`, `docs/04-technical-specification.md`, Architecture v1, `docs/04-technical-specification.md`, PROD baseline as implemented (W2))

**DEV.** The workstation reaches Traefik through local port forwards to the Vagrant Ubuntu VM. The VM hosts the DEV registry and runs Jenkins as a host service. The registry stores images on the guest disk. (`infra/vagrant/README.md`, DEV virtual machine, `infra/vagrant/README.md`, Start DEV, `infra/vagrant/README.md`, Jenkins in DEV)

![DEV deployment on the workstation VM](diagrams/07_deployment_dev.svg)

*As built: Jenkins deploys to PROD through SSM Run Command.*

*DEV deployment. Source: [`diagrams/07_deployment_dev.mmd`](diagrams/07_deployment_dev.mmd).*

**PROD.** Terraform provisions one t3a.medium EC2 instance with a 30 GB encrypted gp3 root volume in the public subnet of the project VPC. The subnet has an internet gateway route. The security group admits HTTPS on 443 from approved networks and permits outbound HTTPS and HTTP for package mirrors. Operators reach the Kubernetes API through an SSM port-forward. IMDSv2 with hop limit 1 keeps ordinary pods off the instance role. At boot the host reads SSM SecureStrings into Kubernetes Secrets. K3s encrypts Secrets at rest. PROD runs Monday to Friday from 09:00 to 18:00 Dhaka, except 16 and 25 December. (`infra/terraform/prod/compute.tf:26`, `infra/terraform/prod/compute.tf:37`, `infra/terraform/prod/compute.tf:46`, `infra/terraform/prod/network.tf:13`, `infra/terraform/prod/security.tf:14`, `docs/adr/0003-production-access-model.md`, Decision, `docs/04-technical-specification.md`, PROD baseline as implemented (W2))

![PROD deployment on the single K3s node](diagrams/14_deployment_prod.svg)

*As built: The public certificate is self-signed. The host backs up at 17:30 Dhaka on working days. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The daily synthetic booking generator is not implemented.*

![AWS network and access paths](diagrams/08_aws_network.svg)

*As built: The security group permits outbound TCP 80 and 443. Jenkins deploys through SSM Run Command.*

*PROD deployment and network design. The private CA and synthetic generator remain open. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The host runs the backup. Sources: [`14_deployment_prod.mmd`](diagrams/14_deployment_prod.mmd), [`08_aws_network.mmd`](diagrams/08_aws_network.mmd).*

**Delivery.** Jenkins polls `main`, tests the applications, builds changed images and scans all five application images. A polled commit on `main` with exactly one `v1.0.<n>` tag goes to PROD automatically after it passes the DEV gates. The release window is Monday to Friday from 09:10 up to but excluding 14:30 Dhaka. Passing the gates is the client's standing approval. Jenkins copies the tested manifests to ECR by digest and uses SSM Run Command to run the deploy script as root. The script uses a namespace-scoped Kubernetes identity. A failed deploy rolls back when a last good release exists. Only manual `dry-run`, `deploy`, `rollback-dry-run` and `rollback` runs require a typed revision within 30 minutes. PROD runs `v1.0.14` (`419c200`). Jenkins build 70 deployed it manually with owner approval on 23 December 2026 at 16:08 Dhaka (10:08 UTC). The freeze tag `v1.0-final` points to the same commit and triggers no release. The freeze is Thursday 24 December at 17:00 Dhaka. See [Build, promote and observe](04-technical-specification.md#build-promote-and-observe), `Jenkinsfile:82`, `Jenkinsfile:148`, `Jenkinsfile:191` and `deploy/kubernetes/scripts/prod-node-run.sh:154`.

[Release flow · current Mermaid source](diagrams/09_cicd_pipeline.mmd) · [Earlier SVG](diagrams/09_cicd_pipeline.svg)

*As built: After DEV passes, Jenkins automatically promotes one numeric release tag on main in the weekday window, copies images by digest to ECR and applies the full PROD overlay through SSM Run Command. The failed-release alert is proposed.*

*Release flow. Passing DEV gives standing approval for automatic releases. The prompt applies only to manual PROD runs. Jenkins deploys by Run Command. The port-forward is the operator path. Source: [`diagrams/09_cicd_pipeline.mmd`](diagrams/09_cicd_pipeline.mmd).*

**Monitoring.** Prometheus, Grafana, Alertmanager and Blackbox Exporter run on the DEV VM outside both clusters. Prometheus scrapes DEV directly and reads PROD metrics through the API-server proxy over SSM. The minute-by-minute HTTPS probes run independently of that tunnel. CloudWatch host alarms reach SNS even if DEV is down. The [operations runbook](06-runbook.md) explains how to count missing probes. Since `v1.0.13` (23 December), the `seatly-alloy` collector in `seatly-prod` also sends a reduced set of PROD metrics to hosted Prometheus in Grafana Cloud. Six Grafana-managed rules there send PROD alert emails. If PROD data stops for 3 minutes, `SeatlyProdTelemetryDown` fires outside PROD, so a failed node is still reported. Since `v1.0.14` the same collector also sends filtered application logs from all six services to Grafana Cloud Logs, which keeps a 14-day copy while CloudWatch remains the 7-day store of record (ADR 0005). Before logs leave PROD, Alloy drops health, readiness and metrics requests and non-JSON lines and masks email addresses, IP addresses, tokens and long numbers. The DEV stack stays the fallback and the outside probe stays the official availability SLI. See `ops/monitoring/README.md`, “PROD in Grafana Cloud (v1.0.13)”. (`docs/adr/0005-monitoring-placement.md`, Decision, `docs/06-runbook.md`, Record an instrumentation incident)

[Monitoring · current Mermaid source](diagrams/11_monitoring.mmd) · [Earlier SVG](diagrams/11_monitoring.svg)

*Monitoring and alert delivery. Source: [`diagrams/11_monitoring.mmd`](diagrams/11_monitoring.mmd).*

**Backup and recovery.** The PROD host backs up the databases, role definitions and Redis files at 17:30 Dhaka before the 18:00 stop. It uploads checksums last. On 21 December the manually started PROD backup finished at 05:53:06 UTC. The isolated restore took 10 s. All 6 checksums matched. It recovered 21 confirmed bookings, 21 payments and 21 tickets, totalling SGD 51600 minor units. Nine linked-record checks found 0 problems. The backup was 3 h 05 min old and the latest confirmation was 5 h 31 min old, both within the 9 h target (#660624). See [Daily backup](../ops/recovery/README.md#daily-backup) and the [isolated restore result](../ops/recovery/README.md#result-on-21-december-2026).

On 21 December recovery took about 6 s after a pod kill, about 13 s after a database restart and about 89 s after a node reboot (upper bound). Data loss was 0 in each drill. No confirmed record was missing, extra or changed (#660625). In the DEV rebuild rehearsal, records matched after 55 s and a new booking had a ticket after 85 s. The one-off redeploy job passed its PROD dry run. On 22 December the full PROD rebuild (#660626) passed. A fresh booking had its ticket 24 min 46 s after failure start, within the 60-minute target. Browse recovered after 14 min 0 s and data loss was 0. See [Recovery, Evidence and results](07-recovery.md#evidence-and-results) and [Rebuild evidence and results](07-recovery.md#rebuild-evidence-and-results).

![Off-node backup, isolated restore and rebuild](diagrams/12_backup_recovery.svg)

*Daily backup and recovery checks. The isolated restore and three drills passed on 21 December. The full PROD rebuild passed on 22 December. Source: [`diagrams/12_backup_recovery.mmd`](diagrams/12_backup_recovery.mmd).*

**Data export.** The manual export script `run-w1-smoke.ps1` reads a consistent booking snapshot. It sends identical bytes to raw S3 and to the private Unity Catalog Volume through the Files API. It verifies both copies and their manifests by checksum before advancing the timestamp and booking-ID watermark. It records a pending job for retry after handoff. Bronze retains batch lineage. Silver removes customer identifiers. Five checks gate publication to Gold, which feeds the dashboard. See [Daily reporting and recovery](#daily-reporting-and-recovery) for the retained runs and replay results. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. See the [release record](09-release-declaration.md#v1012-release-automatic-export). The [export design](option2-auto-export.md) puts extraction in the cluster and upload on the host. The daily synthetic booking generator is not implemented. (`data/export/README.md`, Local database setup, `data/export/README.md`, Run the approved cloud smoke test, `data/databricks/README.md`, Staged reporting (#660620))

### Changes from v1

| Boundary | As-built difference | Source |
| --- | --- | --- |
| Release access | Jenkins uses SSM Run Command with a dedicated CI identity. The MFA role remains available for manual promotion. | `docs/adr/0002-jenkins-ci-user.md`, Decision, `docs/adr/0002-jenkins-ci-user.md`, Alternatives considered |
| Public TLS | Traefik serves its default self-signed certificate. Private CA issuance is open. | `docs/adr/0003-production-access-model.md`, Consequences |
| Batch jobs | The host schedules the backup. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. Its host timer verifies both export copies. | `ops/recovery/README.md`, Daily backup, `data/export/README.md`, Run the approved cloud smoke test, [Cost report, Pod and host identities](08-cost-report.md#77-pod-and-host-identities) |

### Future high-availability design (not built)

After handover, three K3s server nodes could run in private subnets across three availability zones, with one quorum member per zone and web and API replicas spread across zones. An ALB with ACM would front the replicas. RDS Multi-AZ and replicated ElastiCache would move database and Redis failover off the application nodes. A NAT gateway per zone would provide outbound access. This proposal extends the SRS multi-zone option beyond the current single-node allocation. (`docs/srs/SRS.md`, 8. Architecture Overview)

For comparison with the project plan, assume 20 service days × 8 hours = 160 running hours per node. Budget one public IPv4 each for the ALB and NAT in each zone, retained for a full 30-day month (720 hours). Private nodes need no public address. These are USD planning allowances. (`docs/03-project-plan.md`, Cost control)

| Component | Quantity and duration | Monthly allowance |
| --- | --- | --- |
| EC2 | 3 nodes × 160 h × USD 0.060/h | USD 28.80 |
| Public IPv4 | 3 zones × 2 addresses × 720 h × USD 0.005/h | USD 21.60 |
| gp3 | 3 volumes × 30 GB × 720 h / 720 h per planning month × USD 0.12 per GB-month | USD 10.80 |
| Priced subtotal | EC2, public IPv4 and gp3 | USD 61.20 |
| ALB, ACM, NAT, RDS, ElastiCache, storage outside gp3, monitoring, messaging and transfer | Additional service and usage charges | Not priced. Estimate before adopting the multi-zone design. |

Actual usage and spend. The bill for 1 to 21 December was USD 4.1333 against USD 14.32 planned for the engagement. A standard month projects to USD 16.23 including the USD 5.00 allowance, against USD 19.00 planned. The second Week 4 check on 24 December 2026 at 10:38 Dhaka showed USD 5.8348 for 1–23 December, with all 23 days still estimated. See the [cost report, Cost Explorer check](08-cost-report.md#5-cost-explorer-check).

## Hardening roadmap

The 21 December security and cost review (D15-02) and recovery drills (D15-01) are complete. D8-02 remains open for PROD. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The results are in the [cost report, Security checks](08-cost-report.md#7-security-checks), [Reviewed risk list](08-cost-report.md#8-reviewed-risk-list) and [recovery report, Evidence and results](07-recovery.md#evidence-and-results).

| Item | Current state and source | Action | Requirement | Target |
| --- | --- | --- | --- | --- |
| Release approval | A polled main commit with exactly one `v1.0.<n>` tag promotes automatically after DEV passes in the weekday release window. The gates are standing approval. Build 70 released `v1.0.14` (`419c200`) manually with approval on 23 December after the window closed. Only the four manual modes prompt for the revision. See [Build, promote and observe](#build-promote-and-observe). | Check the release record against the tag and running digest. | PLT-MH4-04 | D17-01 on 24 December |
| CI access | The 21 December review found a 10-day-old CI key with no console login. It can run one document on one instance. | Deactivate the key after final release checks and remove it at teardown. | PLT-MH7-03 | 24 December and teardown |
| Remote deployment | The allowed SSM document runs arbitrary shell commands as root on the one node. CloudTrail records calls. `docs/adr/0002-jenkins-ci-user.md`, Consequences | Restrict the document to the deploy script and verify other commands are denied. | PLT-MH7-03 | After handover |
| DEV build access | Docker group membership gives Jenkins root-equivalent access on DEV. The 21 December review confirmed stage credential bindings. Job and trusted-branch permissions are unverified. `infra/vagrant/README.md`, Jenkins in DEV | Check who can change jobs and trusted branches. Record the result or the gap. | PLT-MH4-06 | Before the freeze |
| TLS trust | The 21 December review confirmed that the public certificate is self-signed. The PROD smoke probe skips verification. `deploy/kubernetes/scripts/prod-smoke.py:23` | Declare the gap at Checkpoint 4. Issue a trusted certificate and verify its chain and hostname. | PLT-MH7-05 | Checkpoint 4 for disclosure · After handover for remediation |
| Scheduled activity and export | The 21 December review found manual export with MFA. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The daily synthetic booking generator is not implemented. Private Volume grants were not rechecked. | Check source totals on manual runs. Recheck grants and record the missing generator. | FR-GEN-01, PLT-MH8-01 | Before the freeze |
| Secret rotation | On 21 December no parameter had changed since creation. Running pods retained current values. | Sync Secrets, restart affected workloads and verify readiness. | PLT-MH7-01 | Next rotation |
| Bootstrap dependencies | The host installs an unpinned AWS CLI snap. Rendered user data is near the EC2 size limit. `infra/terraform/prod/bootstrap/node.sh.tftpl:66`, `docs/04-technical-specification.md`, Deviations and known gaps | Pin a tested CLI revision. Check rendered size and compress user data before adding another unit. | PLT-MH2-03 | After handover |
| Cold boot | On 21 December HTTPS recovered after the reboot in about 89 s (upper bound). Data loss was 0. The tunnel reconnected and all 13 scrape targets returned. | Record booking-service restart counts. | NFR-AVL-03 | Next cold boot |
| Automatic certificate check | The 21 December reboot probe skipped certificate validation. The automatic check after boot is unverified. | Verify the public certificate automatically and retain the result. | NFR-AVL-03 | Next boot with a trusted certificate |
| Backup expiry | The 21 December review found no expiry rule on the backup bucket. See [Inventory reconciliation](08-cost-report.md#6-inventory-reconciliation). | Agree an expiry rule for old backup versions. | PLT-MH6-01 | After handover |
| Pipeline secret scan | The 21 December one-off scan found 0 secrets in the source and five released images. See [Secret handling and release checks](08-cost-report.md#73-secret-handling-and-release-checks). Jenkins has no secret scan step. | Repeat the scan for the final release. Add a pipeline step or declare the gap. | PLT-MH7-06 | Before the freeze |
| Image review | The gate rescans running image versions only on a subsequent build. `docs/adr/0004-images-and-scan.md`, Consequences | Schedule rescans of deployed digests and review new Critical or High findings. | PLT-MH4-03 | After handover |

## Scan triage

Trivy scans all five service images before publication. One unapproved Critical or High finding blocks the build. An exception must identify the finding, its exposure, owner, expiry, evidence and compensating control. Incomplete or expired approvals fail the gate. (`docs/adr/0004-images-and-scan.md`, Decision, `infra/vagrant/jenkins/scan.py:13`, `infra/vagrant/jenkins/scan.py:56`)

| Run | Findings | Outcome |
| --- | --- | --- |
| 8 December · DEV build 2 | 87 total · 33 web, 54 ticket worker | Package patches fixed the web findings. Switching the worker base from Debian to Alpine fixed the remaining 54. No exception was approved. (`docs/adr/0004-images-and-scan.md`, Evidence) |
| 14 December · gate demonstration | 33 web · 5 Critical, 28 High | Removing the web patches triggered the gate. The image never reached the DEV registry. (`docs/adr/0004-images-and-scan.md`, Evidence) |

The [exception table](../infra/vagrant/jenkins/triage.json) records three approved HIGH findings for the pinned Alloy v1.23.0 image across two CVEs. CVE-2026-150246 affects `login` and `passwd`. CVE-2026-97044 affects `golang.org/x/net`. All three exceptions are due on 31 January 2027. The Seatly owner must review and replace the image by then. Alloy runs as a non-root user with no added privileges, a read-only root filesystem, a memory limit and a liveness probe. The Alloy scan is separate from the five-image Jenkins gate. The scheduled exporter is outside that gate too.

Jenkins archives the table and `ci-results/trivy/*` with the build, including on gate failure. The release build also archives the promotion record and `deploy/kubernetes/overlays/prod/release/*`. Ticket #660611 holds the recorded triage table and logs. (`infra/vagrant/jenkins/triage.json:3-36`, `Jenkinsfile:53`, `Jenkinsfile:145`, `docs/adr/0004-images-and-scan.md`, Evidence)

## Application contracts

| Deployable | Owner and interface | Persistence and checks |
| --- | --- | --- |
| `seatly-web` | Vue 3/Vite client served by a non-root static web server. Browse events, reserve, checkout and retrieve tickets through the application ingress. | Stateless. Browser smoke test verifies a complete booking and ticket download. |
| `event-service` | Laravel/PHP. Own events, venues, seat inventory and time-limited holds. Accept hold, confirm and release requests from booking. | PostgreSQL `events_db`, event-only login. Transactional seat claim and uniqueness enforce one active claim per event/seat. Test concurrent claims and hold expiry. |
| `booking-service` | Laravel/PHP. Own reservations, checkout and the order lifecycle. Coordinate the event and mock payment APIs and publish confirmations. | PostgreSQL `bookings_db`, booking-only login. Store status and outbox event atomically. Retry outstanding confirmations and reconcile paid bookings after a timeout. These background loops run in a separate `booking-relay` Deployment from the same image (1 replica). <span class="cr">CR-22</span> Test duplicate checkout and service downtime. |
| `payment-service` | Node.js/Express. Accept one mock charge per booking/idempotency key and return the stored outcome on retry. | PostgreSQL `payments_db`, payment-only login. Test approval, decline and repeated requests. Store synthetic amounts in integer minor currency units. |
| `ticket-worker` | Python consumer. Read confirmed events, generate a stable ticket reference/QR and log confirmation. Serve private ticket lookups to booking. | Own Redis ticket keys with a worker ACL. Record the issued ticket before acknowledging the stream event. Reclaim abandoned messages. Test crash between write and acknowledgement and prove one ticket per booking. |

**Admin control center** <span class="cr">CR-25</span>. event-service and booking-service add `/api/admin/*` on the public port only, protected by a separate `ADMIN_API_TOKEN` (constant-time comparison; 401 when missing or wrong; 503 when unset, so the API fails closed). Admin responses mask customer email and never include secrets. The ingress routes `/api/admin/events` and `/api/admin/venues` to event-service and `/api/admin/bookings` to booking-service. `seatly-web` reads its environment badge from `/config.json`, written at container start from `SEATLY_ENVIRONMENT`, so one image serves DEV and PROD. In Kubernetes the admin token is a Secret sourced from SSM `/trainee-30248/seatly/prod/ADMIN_API_TOKEN`.

One PostgreSQL StatefulSet per environment hosts the three logical databases. Revoke default cross-database access and test each login against another database. One persistent Redis instance per environment supplies Streams and ticket records. Separate producer, worker and administrative ACLs by keys and commands. Use a 256 MB Redis `maxmemory` setting, an explicit no-eviction policy, disk persistence and a memory limit above the Redis dataset cap. Retain booking confirmations long enough to regenerate missing tickets after a restore.

After payment approval, retry the seat confirmation using the original hold. If it expired and cannot be confirmed, void the mock charge and record the outcome before releasing the reservation. A booking becomes `CONFIRMED` only after the seat and payment agree. A client retry reads the recorded outcome. The same booking ID links tests, logs, worker messages and the business report.

Every application deployable, including the web runtime and worker, exposes private `/health`, `/ready` and Prometheus `/metrics` on a management port (`8081`) that no ingress references, together with its `/internal/*` routes, <span class="cr">CR-22</span> and writes structured JSON logs to stdout. Liveness checks the process. Readiness checks ability to serve or consume, including local dependencies where required. Include environment, service, revision and correlation ID. Exclude tokens and customer details. Each service has unit and integration tests. The daily synthetic booking generator is not implemented. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. See [`data/generator/README.md`, Synthetic booking generator](../data/generator/README.md).

## Repository layout

| Path | Responsibility |
| --- | --- |
| `apps/seatly-web/` | Browser source, tests and production serving configuration. |
| `services/event-service/`, `services/booking-service/`, `services/payment-service/`, `services/ticket-worker/` | Owned API/worker code, schema changes where applicable, tests and each component's image definition. |
| `infra/vagrant/`, `infra/terraform/bootstrap/`, `infra/terraform/prod/` | Rebuild the DEV VM, establish the remote state bucket, provision PROD and schedules. |
| `deploy/kubernetes/base/`, `deploy/kubernetes/overlays/dev/`, `deploy/kubernetes/overlays/prod/` | Shared workload contracts and environment-specific settings. Keep real secret values out of all overlays. |
| `Jenkinsfile`, `ops/monitoring/`, `ops/recovery/` | Pipeline entry point, dashboards/alerts as code, backup and restore procedures. |
| `data/generator/`, `data/export/`, `data/databricks/` | Synthetic generator specification, booking export, reporting jobs, checks and dashboard. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. |
| `docs/` | The nine documents named by the Documentation Guideline (`01-brd.md` … `09-release-declaration.md`), decision records in `adr/`, diagrams as source and image in `diagrams/`, and the SRS in `srs/`. |

## Deployment, access and resource budget

![DEV deployment: Vagrant VM with K3s, Jenkins and monitoring on the workstation](diagrams/07_deployment_dev.svg)

![PROD deployment: one t3a.medium with K3s in seatly-prod](diagrams/14_deployment_prod.svg)

![AWS network: VPC 10.15.0.0/16, public subnet, security group rules and entry points](diagrams/08_aws_network.svg)

*DEV deployment, PROD deployment and AWS network. Sources: [`07_deployment_dev.mmd`](diagrams/07_deployment_dev.mmd), [`14_deployment_prod.mmd`](diagrams/14_deployment_prod.mmd), [`08_aws_network.mmd`](diagrams/08_aws_network.mmd).*

Rebuild the Ubuntu VM with Vagrant destroy/up and automated provisioning. Start DEV sizing at 4 vCPU and 8 GiB, then measure Jenkins and monitoring together on the available workstation. Use single-node K3s and isolated credentials in each environment. Disable the K3s service load balancer and expose the ingress listener directly on the host. Use private ClusterIP services for application backends, PostgreSQL and Redis.

Allow TCP 443 to the customer ingress from approved evaluator/client addresses. The public certificate is self-signed. The private CA and automatic certificate check after boot remain open. Use Session Manager for administration, SSM Run Command for Jenkins deployments and an SSM port-forward for operator API access and monitoring. Keep 22, 6443, 5432, 6379, Jenkins, Grafana and metrics closed at the public boundary. Use a namespace-scoped Kubernetes deploy identity, restrict node management separately, and re-establish tunnels by instance ID when the public IP changes. The reboot drill verified that HTTPS returned. The probe skipped certificate validation.

Set `ap-southeast-1` as the validated Terraform region variable. Use private, encrypted, versioned S3 state at `trainee-30248-seatly-s3-iac-state` with locking. Bootstrap the backend through a separate Terraform root and migrate its state securely. Provision each resource from code. Use one EC2, gp3 up to 30 GB total, an auto-assigned public address, and no EKS, RDS or other managed database, NAT gateway, Elastic IP or AWS load balancer.

Name resources `trainee-30248-seatly-<type>-<role>[-<nn>]`, lowercase, hyphenated, shorter than 63 characters. Examples include `trainee-30248-seatly-ec2-app-01`, `trainee-30248-seatly-ecr-booking-service` and `trainee-30248-seatly-s3-backup`. For log groups and SSM parameters use the guideline's path convention `/trainee-30248/seatly/...` and the conventional Name tag. Apply and verify all five tags at creation, including propagated resources such as the root volume.

| Tag | Value |
| --- | --- |
| Name | Full compliant resource name, specific to the resource |
| Owner | trainee-30248 |
| Project | seatly |
| Environment | prod |
| CostCenter | bjit-academy-ysd6-devops-cloud-final-project |

Tag every custom IAM role and attach `BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY`. Use MFA for the trainee identity. Separate node image-pull/logging, pipeline publishing/deployment, export, backup/restore and scheduling permissions. Store runtime secrets as SSM SecureStrings under the project path, inject them at runtime and restrict Kubernetes Secret access. Do not place secret values in Terraform state, Git, image layers, manifests, Jenkins output or evidence. Isolate host credential access from pods: pods hold no AWS credentials, and the host runs the backup timer. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. Its host runner assumes the export role. <span class="cr">CR-22</span> Test the AWS principal used by each job and its denied paths.

For the first pressure test, use bounded PHP process counts, one worker, one `booking-relay`, <span class="cr">CR-22</span> two small web replicas and two replicas for stateless APIs subject to measurement. Allocate resource requests/limits from measured usage. Reserve room for the OS, K3s, PostgreSQL, Redis overhead and one surge pod. Use readiness-gated rolling updates, zero unavailable and at most one extra replica for the service being rolled. Serialize deployments, backups and exports. Record RSS, available memory, CPU throttling, disk space and OOM/restart counts during a checkout and rollback. The CP3 release test requires headroom and continuous successful probes on the actual instance.

### PROD baseline as implemented (W2)

The W2 production baseline (D8-01 #660605, D8-02 #660606, D9-01 #660607) runs on `trainee-30248-seatly-ec2-app-01`. Terraform renders the node bootstrap from `infra/terraform/prod/bootstrap/node.sh.tftpl` into the launch template. The instance ignores later user-data changes, so a bootstrap change is rolled out with `terraform apply -replace=aws_instance.app`, which is only safe before PROD holds data or after a verified backup.

| Concern | Implementation |
| --- | --- |
| Cluster | K3s v1.37.3+k3s1, installed by a checksum-verified installer, with `--secrets-encryption`. The ECR credential provider pulls images with the node role. Traefik listens on host ports 80 and 443; the security group opens only 443 to approved addresses. |
| Secrets | `seatly-secrets-sync.service` reads eleven application SSM SecureStrings under `/trainee-30248/seatly/prod/` at boot and writes eight Kubernetes Secrets in `seatly-prod`. No secret value is in Git, the overlay, Terraform state or images (PLT-MH7-01). |
| Deploy identity | Namespace-scoped `seatly-deployer` ServiceAccount. Jenkins deploys through SSM Run Command: the node mints a one-hour token for that ServiceAccount, builds a local kubeconfig and runs the same apply script, so the token never leaves the node. The operator fallback still issues the token by hand and reaches the API through an SSM port-forward from local port 16443 to 6443. Port 6443 stays closed publicly. |
| Release | `prod-release.sh` (DEV VM) verifies the five DEV digests against the ECR promotion record and writes the `release/` component. `prod-deploy.sh` (operator) and `prod-deploy-ssm.sh` (Jenkins) share two scripts. `prod-gate.sh` checks the release files and confirmed revision. It requires a `v1.0.x` tag on the release commit for a deploy. `prod-apply.sh` checks deployer permissions, applies the overlay, waits for StatefulSets, Jobs and Deployments, and verifies the running pod digests (PLT-MH4-02, PLT-MH4-04). `SEATLY_DRY_RUN=1` runs the same preflight with server-side dry runs and changes no cluster object. `prod-smoke.py` checks that internal paths return 404 and completes a booking with idempotent checkout and ticket issue. |
| Data | PROD starts empty and the PROD seed Job creates the catalogue. No DEV data is copied (DR-DATA-05). |
| Backup | `seatly-backup.timer` runs `seatly-backup.service` on working days at 17:30 Asia/Dhaka, before the 18:00 stop. It takes `pg_dump` per database, a roles dump without password hashes, the Redis data files, a manifest and `SHA256SUMS`, verifies them, and uploads to `s3://trainee-30248-seatly-s3-backup/daily/<UTC timestamp>/` under the backup role. Two local copies are kept (PLT-MH6-01). |
| Power | `trainee-30248-seatly-lambda-power` stops the node at 18:00 and starts it at 09:00 Asia/Dhaka on working days, skipping listed holidays. |
| Pod credentials | Pods hold no AWS credentials. Only host services assume AWS roles (PLT-MH7-07). |

Each duty has its own role or user, all tagged and bound by `BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY` (PLT-MH7-03).

| Role | Used by | Allowed | Not allowed |
| --- | --- | --- | --- |
| `trainee-30248-seatly-role-node` | EC2 instance profile | Pull Seatly ECR images, read the PROD SSM path, write node logs, assume the backup role | Push images, write S3, read other SSM paths |
| `trainee-30248-seatly-role-pipeline` | Operator on the DEV VM, MFA | Push and describe Seatly ECR images | Run on the node, read SSM, touch S3 |
| `trainee-30248-seatly-user-ci` | Jenkins on the DEV VM, access key in the Jenkins credential `seatly-aws-ci` | Push and describe Seatly ECR images, send `AWS-RunShellScript` to the Seatly instance and read the result | Start sessions, read SSM parameters, touch S3, act on other instances or documents |
| `trainee-30248-seatly-role-backup` | `seatly-backup.service` on the node | `s3:PutObject` to `daily/*` in the backup bucket | Read, list or delete backups |
| `trainee-30248-seatly-role-export` | Manual export uses MFA. The `v1.0.12` host runner assumes the export role from the node. | Read and create new objects under `orders/`, read the Databricks token | Overwrite existing objects, read other parameters |
| `trainee-30248-seatly-role-power` | Power Lambda | Start and stop the Seatly instance, write its logs | Any other EC2 or IAM action |

#### Deviations and known gaps

- With `PROD_MODE=off`, a manual build ends after DEV. A polled build follows the automatic rule in [Build, promote and observe](#build-promote-and-observe). Only the four manual PROD modes prompt for a revision.
- Jenkins uses a long-lived CI key because the pipeline role requires MFA. The 21 December review found the key active. Deactivation is due after final release checks on 24 December and removal at teardown.
- `AWS-RunShellScript` runs as root on the node, so the CI key can run any command on the PROD node, not only the deploy. The namespace-scoped token limits the deploy script, not the key. Compensating controls: one instance and one document in the policy, CloudTrail records every SendCommand, and the key is never on a workstation.
- TLS uses the Traefik default self-signed certificate. The project-owned private CA (PLT-MH7-05) remains open after the 21 December review. `prod-smoke.py` skips certificate verification.
- The daily synthetic booking generator is not implemented. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The manual runner uses MFA. The 21 December review did not recheck private Volume grants. The backup bucket has no expiry rule.
- The 21 December review found 0 secrets in the source and five released images. The pipeline has no secret scan step (PLT-MH7-06).
- No SSM parameter had changed since creation at the 21 December review. Rotating a secret updates the Kubernetes Secret at the next boot but does not restart the pods that use it.
- The AWS CLI on the node comes from the snap store and is not version-pinned.
- The rendered user data is close to the 16 KB EC2 limit. Another embedded unit needs compressed user data.
- On 21 December the HTTPS entry recovered after a node reboot in about 89 s (upper bound). Confirmed records matched. The monitoring tunnel reconnected by itself and all 13 PROD scrape targets returned. The probe skipped certificate validation. The automatic certificate check after boot remains unverified. See [Recovery, Evidence and results](07-recovery.md#evidence-and-results).

#### Measured capacity (D9-01)

Values come from the PROD node on 10 Dec 2026 (release v1.0.0, revision 471933b), measured during a surge rollout of booking-service and a PostgreSQL pod restart. The PROD checkout smoke test (prod-smoke.py) passed at 08:48 UTC the same day; node memory was sampled during the surge rollout, not during that checkout.

| Measure | Value | Evidence |
| --- | --- | --- |
| Node memory used at peak / total | 1745 MiB / 3844 MiB (45%), 2098 MiB available | `free -m` every 5 s during the booking-service surge rollout at 08:56 UTC; idle 1710-1734 MiB, no swap |
| Sum of pod memory requests / limits | 1016Mi (26%) / 1930Mi (50%) | `kubectl describe node`, allocated resources |
| Used disk on the root volume | 4.8G of 29G used (17%) | `df -h /` |
| Surge replica scheduled with zero unavailable | Yes, `maxSurge: 1` and `maxUnavailable: 0` | `kubectl rollout status` reported success; a second booking-service rollout replaced the pod with 0 restarts (`kubectl get pods`) |
| Restart and OOM counts | 0 OOM kills; 1 booking-service restart at first boot, 0 since | `kubectl get pods`, `kubectl logs --previous`, kernel log |
| Booking still present after PostgreSQL pod restart | Yes, the existing booking stayed CONFIRMED with amount 2400 | `psql` query on bookings_db after `kubectl rollout restart statefulset/postgres` |

## Build, promote and observe

[Release flow · current Mermaid source](diagrams/09_cicd_pipeline.mmd) · [Earlier SVG](diagrams/09_cicd_pipeline.svg)

[Monitoring · current Mermaid source](diagrams/11_monitoring.mmd) · [Earlier SVG](diagrams/11_monitoring.svg)

Jenkins polls Git from DEV. Every merge runs the tests of all five applications. A service whose source folder did not change keeps its published image and digest; only a changed service is built again, as a minimal non-root linux/amd64 OCI image. A release build of the same commit reuses the images that commit already published. Trivy scans all five application images, also the reused ones. Fail on a Critical or High finding until it is fixed or an explicitly approved, time-limited exception identifies the owner, exposure and compensating control. Archive finding, package, fixed version, decision, owner, due date and evidence in the triage table. Never continue past a failed gate.

Preserve the OCI manifest in a private DEV registry. Deploy to DEV by digest and verify rollout, readiness and synthetic checkout. After these gates pass, a polled build checks the remote for a `v1.0.<n>` tag on the built commit. With no matching tag, the build ends at DEV. With multiple matching tags, the release decision fails.

On weekdays from 09:10 up to but excluding 14:30 Dhaka time, Jenkins promotes the tagged commit automatically. Passing the DEV gates is the client's standing approval. Jenkins copies each manifest and its layers to one ECR repository per service, verifies that the ECR digests equal the DEV digests, and writes them to the release files. If the tag arrived late or the build finished DEV outside the window, start a manual deploy in working hours with `PROD_RELEASE_TAG` set to the tag on the built commit. For manual `dry-run` and `deploy`, type the release revision within 30 minutes. For `rollback-dry-run` and `rollback`, type the saved previous revision within 30 minutes.

Jenkins applies the approved release over SSM Run Command with the namespace-scoped deploy account. Each release applies the whole PROD overlay and changes the revision label on the six application Deployments, so all application pods are replaced, but a service that did not change keeps its image digest. PostgreSQL and Redis do not get this label. The deploy compares the running image IDs with the release digests and runs a synthetic booking. A release that passes is saved on the node. If a later deploy fails, the node applies the saved release, runs the synthetic booking again, and the build stays failed. Failed releases proved automatic rollback on 17 December with v1.0.7 and on 18 December with v1.0.9 (#660613).

The Mermaid source shows the current release flow. Jenkins supports manual rollback and its dry run. The failed-release alert is still open. Use backward-compatible schema changes so the prior revision still serves. Archive continuous probe results through release and rollback.

Prometheus scrapes DEV and, through the private monitored tunnel, PROD. Label targets by service, environment and owner. Grafana shows HTTP success/latency, readiness, pod restarts, PostgreSQL/Redis health, worker backlog and ticket age. Define availability as successful one-minute synthetic browse probes divided by scheduled probes in the agreed window. On 17 and 18 December, all 1,628 collected probes succeeded between 09:10 and 17:55 Dhaka. Missing probes counted as failures. Availability was 77.52% across 2,100 scheduled probes. The 99.00% objective is not proven. See the [runbook, Service level](06-runbook.md#service-level). Alert on repeated probe failures and separately on collector/tunnel loss. Use an external CloudWatch system status-check recovery alarm with SNS for host failure, CPU monitoring and seven-day retention for the application log group. Since v1.0.14 Grafana Cloud also keeps a filtered copy for 14 days. Capture both firing and resolved events.

## Production images

Each deployable has one multi-stage `Dockerfile` in its own directory. The build stages install dependencies and compile assets; the runtime stage keeps only what the process needs. DEV and PROD run the same image by digest. Images are built for `linux/amd64` (NFR-PRT-02).

| Image | Build stages | Runtime base | Process | Ports |
| --- | --- | --- | --- | --- |
| `event-service` | PHP extensions → `composer install --no-dev`, cached routes and events | `php:8.3-fpm-alpine` with nginx and supervisord | supervisord runs php-fpm and nginx | `8080` public, `8081` management |
| `booking-service` | As event-service, plus `pcntl` for a clean relay stop | `php:8.3-fpm-alpine` with nginx and supervisord | API mode by default; relay mode uses `supervisord-relay.conf` | API `8080` and `8081`; relay `8081` only |
| `payment-service` | `npm ci --omit=dev` | `node:22-alpine` with npm, npx, corepack and yarn removed | `node` as PID 1 | `8081` only |
| `ticket-worker` | Runtime requirements into `/opt/venv` | `python:3.12-alpine` with pip removed | `python` as PID 1 | `8081` only |
| `seatly-web` | `npm ci` and `vite build` | `nginxinc/nginx-unprivileged:1.30-alpine`, sample pages removed | `nginx` as PID 1 | `8080` app, `8081` management |

Every image follows the same rules (NFR-SEC-02):

- Runs as UID and GID `10001`, never root.
- Works with a read-only root filesystem. Only `/tmp` is writable, as a memory-backed mount.
- Needs no Linux capabilities and no privilege escalation.
- Holds no secrets and no environment-specific values. Configuration comes from environment variables or mounted secrets at run time (FR-CMN-06). The web app writes its environment badge to `/tmp/seatly-config.json` at start-up (FR-WEB-09).
- Handles SIGTERM itself and stops cleanly.
- Does not run database migrations on start-up. Migrations are a separate release step: `php artisan migrate --force` (event-service, booking-service) and `node src/migrate.js` (payment-service).

`compose.prod.yaml` applies these settings locally (`read_only`, `tmpfs: /tmp`, `cap_drop: ALL`, `no-new-privileges`). On Kubernetes the same rules become the pod and container `securityContext`: `runAsNonRoot`, `runAsUser: 10001`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, with an `emptyDir` for `/tmp`. Jenkins runs Trivy on the five application images before promotion (NFR-SEC-03).

## Daily reporting and recovery

[Daily export · current Mermaid source](diagrams/10_data_pipeline.mmd) · [Earlier SVG](diagrams/10_data_pipeline.svg)

![Backup and recovery flow](diagrams/12_backup_recovery.svg)

1. During the working window, export changed bookings from a consistent snapshot using the `export_ro` identity, which can read bookings and write only its watermark table, <span class="cr">CR-22</span> and a durable watermark with a booking-ID tie-breaker. Capture the business date, source row count, amount sum, schema version and file checksum. Retain a committed upper bound and cover changes after it in the next extract.
2. Store the unchanged file under `trainee-30248-seatly-s3-data-raw/orders/date=YYYY-MM-DD/` with an immutable batch key. Reuse the same batch on retry. A dedicated exporter role can write its raw prefix and read `/trainee-30248/seatly/databricks-token` with only necessary decryption permissions. Keep a protected retry spool until the upload is verified. Use a separately authorized recovery identity to read historical raw files.
3. Push identical bytes to the trainee's private Unity Catalog Volume using the Databricks Files API, verify upload and run the date-parameterized downstream job. Advance the export watermark only after durable handoff, recording outstanding job status for retry. Bronze retains lineage. Silver types fields, drops or masks names, email and phone, and merges the latest version by business ID. Retain dated batch lineage to reconstruct earlier daily results.
4. Gate publication on **all five checks**. Verify a nonempty day or a recorded empty-day reason, unique business IDs, required ID/date/amount, sensible values including nonnegative amounts and valid statuses/dates, and counts and sums reconciled at the same grain against source controls. Define daily sales by confirmed booking and business date. Recompute affected dates when a booking changes. Publish Gold and refresh the dashboard only after checks pass.
5. Databricks emails the client on job or quality check failures. A missed extraction, failed upload or failure before job submission raises no such alert. Check the dated spool journal and job history. Preserve the previous approved report. On 21 December the failed-check test and both failure emails passed. The same-day rerun, backfill and same-workspace rebuild also passed (#660623). See the [runbook, Reporting re-run, backfill and rebuild](06-runbook.md#reporting-re-run-backfill-and-rebuild).
6. Define jobs, tables and reporting dashboard in a Databricks Asset Bundle, deploy by CLI, use a personal Free Edition account, one small warehouse and at most five simultaneous job tasks. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The host dispatcher submits the reporting job after committing the watermark. Runs for 9, 18 and 21 December are retained.

Back up the logical databases, role definitions and Redis recovery data to the private encrypted backup bucket at 17:30 Dhaka before the 18:00 stop. The service window runs until 17:55. Check for writes during backup before claiming a consistent cross-service restore point. Tickets missing after a restore are regenerated with `republish`. <span class="cr">CR-22</span> Record UTC time, booking IDs, counts, sums, replay boundary and checksums. Restore first into isolated databases, verify tickets/holds/payments agree, and record the newest recovered committed transaction. Measured loss is zero when all pre-failure confirmations match. If records are lost, measure back to the last verified durable confirmation and list any gaps. RTO runs from service loss until a successful end-to-end probe. The [three timed drills](07-recovery.md#evidence-and-results) passed on 21 December. On 22 December the full PROD rebuild took 24 min 46 s to a fresh ticket. Browse recovered in 14 min 0 s and RPO was 0 (#660626). Preserve off-node backups and state through the drill. Record full node outages separately from rolling release results.

Automate start/stop from outside the instance with holiday-aware EventBridge scheduling. Separate authority to start/stop the named node from deploy access. On boot verify K3s, storage mounts, credentials, workloads, tunnels and a synthetic booking without operator intervention. On the final day retain evidence outside AWS, remove project resources and verify billable inventory including snapshots, retained disks, bucket versions, images and logs.

## Tool choices

| Area | Choice | Alternatives | Why |
| --- | --- | --- | --- |
| Web UI | Vue 3 + Vite, served by `nginx-unprivileged` | React, Angular | Trainee fluency. Small static bundle with a tiny memory footprint. |
| Event and booking APIs | Laravel (PHP 8.3) | Symfony, Django | Migrations, validation and tests built in, so time goes to the platform. |
| Payment service | Node.js 22 / Express | Go, Spring Boot | Adds a second runtime language with a small footprint. |
| Ticket worker | Python 3.12 | PHP or Node worker | Third language. Mature Redis and QR libraries. Separates asynchronous work. |
| Relational store | PostgreSQL 16, one StatefulSet with three logical databases | MySQL, three instances, RDS | Strong transactions and partial unique indexes for seat claims. One instance fits 4 GiB. RDS is not allowed. |
| Stream and second store | Redis 7 Streams (`maxmemory 256mb`, noeviction, AOF) | RabbitMQ, Kafka | Consumer groups, acknowledgement and reclaim at far lower memory. Also stores tickets. |
| Kubernetes | K3s in DEV and PROD | kind, minikube, kubeadm, EKS | Single binary, low memory, survives reboot, identical in both environments. EKS is not allowed. |
| Infrastructure as code | Terraform with an S3 backend | CloudFormation, Pulumi | `default_tags` enforces the five tags. Readable plans for review. |
| DEV VM | Vagrant + VirtualBox | Multipass, WSL2 | `vagrant destroy && vagrant up` rebuilds DEV from code. |
| CI/CD | Jenkins inside DEV | GitHub Actions, GitLab CI | Private, no inbound exposure, DEV gates for tagged releases and credential store. |
| Image scan | Trivy | Grype, ECR basic scan | Free, fast, CI-friendly exit codes, OS and language packages. |
| Registry | DEV registry, then ECR | Docker Hub | ECR is allowed and private. Copying by manifest preserves the digest. |
| Monitoring | Prometheus, Grafana, Alertmanager, Blackbox, plus CloudWatch | CloudWatch only, Datadog | Free and Kubernetes-native, runs outside PROD. CloudWatch is an independent host-level signal. |
| Secrets | SSM Parameter Store SecureString | Secrets Manager, Vault | Mandated path convention, no extra server. |
| Data platform | Databricks Free Edition with Asset Bundles and the Files API | Spark on EC2, Athena | Required by the Data Engineering Guideline. Bundles make jobs reviewable code. |
| Ingress and TLS | Traefik (built into K3s) with its default self-signed certificate | nginx-ingress with Let's Encrypt | No extra memory. Paid domains are not allowed. |

The full comparison is in [SRS §10.2](srs/SRS.md#102-technology-choices-and-alternatives).

## Accepted decision records and validation

Decision records live in [`adr/`](adr/) as `NNNN-<decision>.md`, with problem, options, decision, why and consequences. [0001 — PHP service production image](adr/0001-php-service-image.md) is accepted.

| Record | Options and decision | Evidence required |
| --- | --- | --- |
| DR-1 · Kubernetes, accepted 21 December 2026 in [0007](adr/0007-kubernetes-distribution.md) | K3s on both nodes simplifies reboot and parity. Kind adds a container-host layer. | Rebuild time, idle and loaded memory, restart behavior. |
| DR-2 · Images and scan, recorded in [0004](adr/0004-images-and-scan.md) | Preserve immutable manifests by digest. Mutable tags alone cannot identify a tested build. | Failed gate, triage outcome and DEV/ECR/PROD identity trace. |
| DR-3 · Deployment access, recorded in [0003](adr/0003-production-access-model.md) | Use SSM tunnels and namespace-scoped deployment credentials. A public cluster endpoint increases exposure. | Role restrictions, failed out-of-scope action, release after node restart. |
| DR-4 · Monitoring, recorded in [0005](adr/0005-monitoring-placement.md) | Place Prometheus and Grafana on DEV. An in-PROD collector shares the failure of the only node. Since v1.0.13 a small PROD collector also sends metrics to Grafana Cloud, where a no-data alert reports node failure. Since v1.0.14 the collector also sends filtered application logs. | Both environments visible, lost-tunnel alarm and independent CloudWatch notification. Hosted alert and DEV powered off tests passed on 23 December. |
| DR-5 · Recovery, accepted 21 December 2026 in [0006](adr/0006-recovery-backups.md) | Choose logical PostgreSQL backups plus Redis recovery data and retained confirmation events. Volume snapshots alone do not prove restorability. | Verified isolated restore, latest recovered booking, measured RPO/RTO. |

**Design authorities.** Final Project Handbook (December 2026 update), §§3–6 · AWS Guideline · Data Engineering Guideline · Documentation Guideline, §1.
