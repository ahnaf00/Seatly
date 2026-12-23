# Seatly release declaration

**Version 0.9 (draft) · 23 December 2026** · Records the v1.0.13 release, the hosted alert and DEV powered off tests and the final tag move (#660630).

**Version 0.8 (draft) · 23 December 2026** · Records the v1.0.12 release, the final tag move and the running check after it (#660630).

**Version 0.7 (draft) · 22 December 2026** · Adds the v1.0.12 release entry for automatic export.

**Version 0.6 (draft) · 22 December 2026** · Records the final tag, the v1.0.11 release and the freeze digest check (#660630).

**Version 0.5 (draft) · 22 December 2026** · Corrects the deployment history, digest observation date and freeze references (#660630).

**Version 0.4 (draft) · 22 December 2026** · Records the measured v1.0.10 digests in PROD and DEV (#660629).

**Version 0.3 (draft) · 22 December 2026** · Records the full PROD rebuild result (#660626).

**Version 0.2 (draft) · 21 December 2026** · This draft records the live release rule, measured results, open issues and final freeze checks.

**Version 0.1 (draft) · 18 December 2026** · D16-02, Redmine #660629.

This declaration identifies the PROD release and brings together its service level, recovery results, cost and open issues.

The final freeze is Thursday 24 December at 17:00 Dhaka. The checklist below covers verification (#660630) and Redmine submission (D17-02).

## Release identity

PROD runs `v1.0.14` at `419c200`. Build 70 released it manually with owner approval on 23 December after the automatic window closed. Build 65 released `v1.0.13` at `5487adf` automatically on 23 December inside the release window. It added the `seatly-alloy` collector and left the five application images unchanged. Build 64 released `v1.0.12` at `90a7e84` automatically earlier on 23 December. Build 62 released `v1.0.11` at `10d0216` manually on 22 December after the automatic window closed. Build 60 released `v1.0.10` at `afbb103` automatically on 21 December. A commit on main with exactly one `v1.0.<n>` tag goes to PROD when it passes the DEV gates, Monday to Friday from 09:10 up to but excluding 14:30 Dhaka. See `docs/04-technical-specification.md`, “Build, promote and observe” (#660612).

The freeze tag `v1.0-final` starts no release because it does not match `v1.0.<n>`. If it points to a different commit from the one deployed to PROD, record both commits and attach a comparison showing no differences in `apps/`, `services/`, `data/`, `deploy/`, `infra/` and `ops/`. Alternatively, release the final commit first with a `v1.0.<n>` tag inside the release window.

| Field | Value | Where to read it |
| --- | --- | --- |
| Final tag | `v1.0-final` on `419c200`, the same commit as `v1.0.14` deployed to PROD (moved from `10d0216` to `90a7e84`, then to `5487adf` and finally to `419c200` on 23 December 2026) | Resolve `v1.0-final` and compare its commit with the commit behind the deployment tag in the successful Jenkins release record. |
| Git commit | `419c2008c387424815ddbd188cf462086e7681b0` | Full commit in the Jenkins release build description. Compare it with the commit referenced by the final tag. |
| Approval/ticket | Passing the DEV gates for the commit tagged `v1.0.<n>` is the client's standing approval (#660612). | Only manual runs (`dry-run`, `deploy`, `rollback-dry-run`, `rollback`) require the typed revision within 30 minutes. |
| PROD deploy time | v1.0.10 (build 60, afbb103) deployed on 21 December 2026. `seatly-prod-redeploy` redeployed the same release on 22 December 2026 after the node replacement. Build 62 released `v1.0.11` manually on 22 December 2026. PROD was confirmed at `10d0216` at 09:26:38 UTC (15:26 Dhaka) (#660630). Build 64 released `v1.0.12` (`90a7e84`) automatically on 23 December 2026 at 09:22 Dhaka. Both servers were confirmed at `90a7e84` at 03:48 UTC (09:48 Dhaka). Build 65 released `v1.0.13` (`5487adf`) automatically on 23 December 2026 at 05:21:37 UTC (11:21 Dhaka). Build 70 released `v1.0.14` (`419c200`) manually on 23 December 2026 at 10:08 UTC (16:08 Dhaka). | Build 60: `ci-results/prod/deploy-afbb103.txt`. Build 62: `ci-results/prod/deploy-10d0216.txt`. Running revision: `evidence/660630/660630-prod-check.txt`. Build 64: `ci-results/prod/deploy-90a7e84.txt`. Build 65: `ci-results/prod/deploy-5487adf.txt`. See `ci-results/prod/deploy-419c200.txt` for build 70. |

### v1.0.12 release (automatic export)

Build 64 released `v1.0.12` on Wed 23 Dec 2026 within the 09:10-14:30 Dhaka window. It includes Option 2 automatic export and the DEV deploy permission fix. On 22 Dec, the exporter image `opt2-a14379b0f821` (`sha256:aa72bc4eb1a261765c7f86787140cc586ced15e5d30ce8b78d83d4449e8de136`), host units and `prod-export` overlay were applied manually with owner approval, outside Jenkins. Jenkins releases only the five application images. See the [PROD result and schedule activation](option2-auto-export.md#prod-result-22-dec-2026).

| Field | Value |
| --- | --- |
| Deployment tag | `v1.0.12` |
| Merge commit | `90a7e84b4ec8fbad3d5204a1a2daf548fd64733c` |
| Jenkins build | 64 (SCM change). Standing approval applied. Jenkins promoted the release automatically after the DEV gates passed. |
| PROD deploy time | 03:22:41 UTC (09:22 Dhaka) on 23 December 2026. See `ci-results/prod/smoke-20261223T032241Z.log` and `ci-results/prod/deploy-90a7e84.txt`. |
| DEV and PROD digests | The five application digests were unchanged from `v1.0.11`. All five ECR digests matched DEV in the release record. See the table below. |
| Final tag | `v1.0-final` moves from `10d0216` to the `v1.0.12` commit after a successful release, so the final tag and PROD match. Its 22 December position is kept in this record. It moved to `90a7e84` on 23 December 2026 after the successful release. `v1.0-final` and `v1.0.12` both point to it on GitHub. |
| First automatic export run (Wed 23 Dec, 16:30/16:50 Dhaka) | Job `scheduled-export-29967030` completed 1/1 in 7s. 6 rows, 6 confirmed. `seatly-export.service` succeeded at 16:50:08 Dhaka (exit 0). Journal state `run_started`. `seatly_w1_smoke` succeeded in 59s. Databricks shows the API-submitted run as manual. |

Freeze demonstration agreement: To record at the final freeze. Identify the approved digest and the recorded change to show.

### v1.0.13 release (PROD monitoring in Grafana Cloud)

This release adds the `seatly-alloy` collector and leaves the five application images unchanged.

| Field | Value |
| --- | --- |
| Deployment tag | `v1.0.13` |
| Merge commit | `5487adf` (`--no-ff` merge of `371c640` on `main`, tag `v1.0.13`). |
| Jenkins build | 65 (SCM change). Standing approval applied. Jenkins promoted the release automatically after the DEV gates passed. A second SCM-polled build on the same commit also passed and applied the same manifests. |
| PROD deploy time | 05:21:37 UTC (11:21 Dhaka) on 23 December 2026. See `ci-results/prod/smoke-20261223T052137Z.log` and `ci-results/prod/deploy-5487adf.txt` in the Jenkins workspace. Synthetic booking `07fad6f2` passed. |
| Alloy image | `docker.io/grafana/alloy:v1.23.0@sha256:b209f37fad4426ba7ce4bc9911a5b4db3d369502543558845c7d3699fd48fb74` |
| Alloy rollout and pin check (`ci-results/prod/deploy-<revision>.txt` row for `seatly-alloy`) | Build 65 created `seatly-alloy` and reported `deployment "seatly-alloy" successfully rolled out`. `prod-apply.sh` checked that the running Alloy pod uses the pinned digest above; the deploy stops if it differs. |
| First data in Grafana Cloud | Data arrived after the 05:21 UTC rollout. Explore on the hosted data source showed `up{env="prod"}` with 13 series, all 1, `probe_success{job="blackbox-prod-internal"}` with 2 series at 1, 21 service and route series of `http_requests_total{env="prod"}` and 3 Traefik services. The cloud dashboard shows the PROD panels. |
| Hosted alert test (firing and resolved email) | Passed on 23 December 2026. `seatly-alloy` was scaled to 0 at 07:42:34 UTC. At about 07:51 UTC (13:51 Dhaka) three firing emails arrived: `SeatlyProdTelemetryDown` and `SeatlyUnavailable` for `events` and `home`. Alloy was scaled back to 1 and rolled out at 07:52:57 UTC. Three resolved emails arrived at about 07:56 UTC (13:56 Dhaka); `SeatlyProdTelemetryDown` resolved with all 11 targets back. |
| DEV powered off test | Passed on 23 December 2026. The DEV VM was halted at about 08:00 UTC (14:00 Dhaka); the DEV data source then failed as unreachable. The hosted data source kept `up{env="prod"}` at 13 series, all 1, with no gap after 08:00 UTC. The only gap, 07:47 to 07:54 UTC, came from the alert test. |
| Final tag | `v1.0-final` moved from `90a7e84` to `5487adf` on 23 December 2026 after the successful release. `main`, `v1.0.13` and `v1.0-final` all point to it on GitHub. |

### v1.0.14 release (PROD application logs in Grafana Cloud)

This release adds filtered PROD application logs to Grafana Cloud and leaves the five application images unchanged.

| Field | Value |
| --- | --- |
| Deployment tag | `v1.0.14` |
| Merge commit | `419c200` merged pull request #59 (`4bbfcc0`, “Send filtered PROD application logs to Grafana Cloud”). It also includes the cloud dashboard layout fix from pull request #58 (`bdd14e5`). |
| Jenkins build | 70 (SUCCESS). The manual build started with owner approval at about 16:00 Dhaka, outside the 09:10-14:30 automatic window. The settings in **Build with Parameters** were `PROD_MODE=deploy` and `PROD_RELEASE_TAG=v1.0.14`. The DEV gates passed. Jenkins reported “Booking journey passed. Verified five manifest digests across six running workloads.” |
| Node prerequisites | With owner approval, the Role and RoleBinding `seatly-alloy-logs` were applied by hand before release. They grant read-only access to `pods` and `pods/log` in `seatly-prod`. The three Loki keys were added to Secret `seatly-grafana-cloud`, bringing the total to six. |
| PROD deploy time | 10:08 UTC (16:08 Dhaka) on 23 December 2026. See `ci-results/prod/smoke-20261223T100802Z.log` and `ci-results/prod/deploy-419c200.txt` in the Jenkins workspace. The previous live revision was `5487adf`. Synthetic booking `1cf3e33c` passed. Jenkins saved `419c200` for automatic rollback. |
| Alloy rollout | Jenkins reported `configmap/seatly-alloy-config configured`, `deployment.apps/seatly-alloy configured` and `deployment "seatly-alloy" successfully rolled out`. The pinned Alloy image digest stayed the same. |
| Application digests | All five application digests were unchanged from `v1.0.13`. The release record reads “PROD release 419c200 written with five ECR digests matching DEV.” |
| First log delivery | Grafana Cloud rejected the first token with HTTP 401. `loki.write` logged `final error sending batch` and `loki_write_sent_entries_total` stayed at 0. Metrics were unaffected. The username, URL and token format were correct, but the token lacked write access to the logs. A new access policy token limited to `logs:write` for the stack replaced it in the Secret. An empty push returned 204. Logs arrived after Alloy restarted and read the updated Secret. |
| Log check | On 23 December, the check in Explore covered the last hour on the hosted logs data source. It showed 42 lines for `seatly-web`, 19 for `event-service`, 5 for `booking-service`, 2 for `ticket-worker` and 1 for `booking-relay`. On the node, all 355 `payment-service` lines in the last two hours were requests to `health`, `ready` or `metrics`. The filter drops these by design. These were also the most common routes for `event-service`, `booking-service` and `booking-relay`. Other routes such as `api/events` reached Grafana Cloud. Searches for email addresses and IPv4 addresses over the last hour returned no lines. |
| Cloud dashboard | The “PROD logs” row uses the new `PROD logs data source` variable for log volume, separate counts of warnings and errors (0 when there are none), and logs per service with a log level filter. The “PROD deployments” and “PROD at a glance” rows now follow the “PROD logs” row. The saved defaults are PROD metrics, DEV through the private data source connection and PROD logs. The DEV column was empty because the `pdc-agent` container stopped when the DEV VM restarted. The agent was started again with its Docker restart policy set to `unless-stopped` so it returns after a VM restart. A separate “Seatly uptime” dashboard (`ops/monitoring/cloud/seatly-uptime-cloud.json`) shows DEV and PROD status, availability while running, time running, an up/down timeline and a stop and start history, with scheduled stops marked STOPPED. |
| Final tag | `v1.0-final` moved from `5487adf` to `419c200` on 23 December 2026 after the successful release. `v1.0.14` and `v1.0-final` both point to it on GitHub. |

## Versions and digests in PROD

| Component | Image | Digest in PROD | Same digest in DEV |
| --- | --- | --- | --- |
| Web frontend | `seatly-web` | sha256:8d0af8e41f68b19f2159e10cb0e04debaeca3491a684b1a72348d866e12633b2 | Yes |
| Events | `event-service` | sha256:86912caf7ece2f8ea7b5cbc075e1bcbc18efcfa5208fd77cf51dcf397e424e23 | Yes |
| Bookings and booking relay | `booking-service` | sha256:ebc0a3c3fcc25d7581bb895312259e7267568fabf85b1c9090c62e9d8d18d6bb | Yes |
| Payments | `payment-service` | sha256:b04cfa1bb0edffda86fd8e637d564ad4cd96545095847660eabaff0b7fe6892e | Yes |
| Ticket worker | `ticket-worker` | sha256:54feb09bef4fef8411a06bfa3a417c3a617acbf59bf64bba4edf2f2090db6cb7 | Yes |
| PostgreSQL | `postgres` | sha256:63cf43b1a12b5b9d1f7a576f8f5852d7ce0792618661969135ac6c276237eec9 | Yes |
| Redis | `redis` | sha256:b9f6cf0cab55fdd102fd2182deeae150457943d33439d18c6e2fc5666d3228c1 | Yes |
| Web metrics exporter | `nginx-prometheus-exporter` | sha256:915e36a769486e8c6f8f75934473e1683407d565ca65498b834b91c3f6147c29 | Yes |
| PROD collector | grafana/alloy v1.23.0 | sha256:b209f37fad4426ba7ce4bc9911a5b4db3d369502543558845c7d3699fd48fb74 | Not used in DEV |

All eight digests were first measured for v1.0.10 (build 60). PostgreSQL, Redis and exporter digests were also recorded in PROD on 21 December 2026 before the node replacement (`evidence/660626/660626-prod-before-1.txt`, lines 28-31). On 22 December 2026, all eight matched in DEV at 09:01 UTC and in PROD at 09:09 UTC before the v1.0.11 release and 09:26 UTC after it. See `evidence/660630/660630-dev-check.txt` and `evidence/660630/660630-prod-check.txt`. v1.0.12 (build 64, 23 December 2026) kept the same five application digests, and the release record matched all five with DEV. v1.0.14 (build 70) kept the same five application digests, and its release record matched all five with DEV.

Use the release build’s archived `deploy/kubernetes/overlays/prod/release/kustomization.yaml` for the image pins. Check them against the running image IDs. The deploy report covers the application pods and the web exporter. Read the PostgreSQL and Redis image IDs from their running pods.

Compare the five built images with the archived DEV `deploy/kubernetes/overlays/dev/release/digest-record.json` and `ci-results/prod/promotion-*.json`. For the three third-party images, compare with the DEV release component and running containers. Enter the verified DEV digest beside its PROD counterpart.

## Service level

PROD runs 09:00–18:00 Dhaka on weekdays, except 16 and 25 December. Backup runs at 17:30 and PROD stops at 18:00.

| Measurement | Result |
| --- | --- |
| Probe window | 17–18 December, 09:10–17:55 Dhaka |
| Scheduled home and events probes | 2,100 |
| Collected and successful | 1,628 |
| Missing | 472, all counted as failures |
| Availability | **77.52%** (1,628 / 2,100). The **99.00% objective is not proven**. |

See `docs/06-runbook.md`, “Service level”, for the probe definition and `docs/08-cost-report.md`, “Monthly projection worksheet”, for the PROD schedule.

## Recovery

The full rebuild target is at most 60 minutes from service loss to a fresh booking with a ticket. The data loss target is at most 9 h, measured from the latest verified confirmation.

| Drill | Date | Recovery time | Data loss | Evidence |
| --- | --- | --- | --- | --- |
| Isolated restore of PROD backup | 21 December | 10 s for the isolated restore | Backup age 3 h 05 min. Latest confirmation 5 h 31 min old, within the 9 h target. | #660624. Backup finished at 05:53:06 UTC. All 6 checksums matched. Restored 21 confirmed bookings, 21 payments and 21 tickets. Confirmed total SGD 51600 minor units. Nine linked-record checks found 0 problems. |
| Pod kill | 21 December | About 6 s | 0 | #660625. No confirmed record missing, extra or changed. |
| Database restart | 21 December | About 13 s | 0 | #660625. No confirmed record missing, extra or changed. |
| Node reboot | 21 December | About 89 s (upper bound) | 0 | #660625. No confirmed record missing, extra or changed. The automatic certificate check after boot is unverified (NFR-AVL-03). |
| Full PROD rebuild | 22 December | 24 min 46 s to a fresh booking with a ticket (browse 14 min 0 s) | 0 | #660626. Within the 60-minute target. 25 confirmed bookings, payments and tickets matched before and after. PROD runs v1.0.10 on the new node. The DEV rehearsal on 21 December matched records after 55 s. |

See `ops/recovery/README.md`, “Result on 21 December 2026”, and `docs/07-recovery.md`, “Evidence and results” and “Rebuild evidence and results”.

## Cost

| Period | Billed or projected | Planned |
| --- | --- | --- |
| Engagement | USD 4.1333 billed for 1–21 December | USD 14.32 for the engagement |
| Standard month | USD 16.23 projected, including the USD 5.00 allowance | USD 19.00 |

The 21 December check includes partial billing for 20 December. Second Week 4 check: To record before the final freeze (#660628). See `docs/08-cost-report.md`, “Monthly projection worksheet” and “Cost Explorer check”.

## Known issues

- Availability was 77.52%. Missing probes count as failures. The 99.00% objective is not proven.
- The 2-second release probe reads the PROD address once at start. After a node replacement it must be restarted. Blackbox supplied the 22 December rebuild bounds (#660626).
- The public certificate is self-signed (PLT-MH7-05). The smoke probe skips trust verification. Automatic certificate verification after reboot remains unverified (NFR-AVL-03).
- The 21 December secret scan found 0 secrets in the source and five released images. The pipeline has no secret scan (PLT-MH7-06). Deployed digests are rescanned only on a later build.
- The private Volume grants were not rechecked. The backup bucket has no expiry rule.
- The daily export schedule was activated on PROD on 22 December and released in `v1.0.12`. The first automatic run on 23 December succeeded. Scheduled synthetic activity is also open. Report runs from 9, 18 and 21 December are retained. On 21 December the failed check triggered both emails. The same-day rerun, backfill and same-workspace rebuild passed (#660623).
- The CI access key is long-lived. Its allowed SSM document can run commands as root on the PROD node.
- Running pods keep their old credentials after rotation until restarted. The node CLI version is unpinned and bootstrap user data is close to the 16 KB limit.
- The internal probe checks PROD through the Traefik Service. It cannot verify public DNS or routing and never counts towards the official SLI. The outside probe stops while the DEV VM is off.
- Trivy 0.77.0 exited 1 on the pinned Alloy image with 3 HIGH and 0 CRITICAL. CVE-2026-150246 affects `login` and `passwd` (1:4.13+dfsg1-4ubuntu3.2, fixed in 1:4.13+dfsg1-4ubuntu3.4). CVE-2026-97044 affects `golang.org/x/net` (v0.63.0, fixed in 0.64.0). The exception in `infra/vagrant/jenkins/triage.json` (ADR 0004) is due 2027-01-31. The write token expires the same day. Jenkins scans only the five application images.
- The owner creates the Secret and read access by hand and must recreate them after a rebuild. Adding them to Terraform and the secrets sync is a follow-up after the freeze.
- The PROD monitoring overlay now includes `alloy-reader.yaml`. This adds about 0.3 KB after compression to the node user data that Terraform writes. Check the rendered size at the next reviewed Terraform plan.
- Alloy reads application logs from pods. CloudWatch remains the 7-day store of record. Grafana Cloud keeps a filtered copy for 14 days. The owner accepted this retention and the masking rules on 23 December 2026 (ADR 0005).
- Log masking can replace `::` with `[ip]` in messages such as `Foo::bar`. This is cosmetic and exposes no data.

See `docs/04-technical-specification.md`, “Deviations and known gaps” and “Hardening roadmap”, and `docs/08-cost-report.md`, “Security checks” and “Reviewed risk list”. For the reboot and report evidence, see `docs/07-recovery.md`, “Evidence and results”, and `docs/06-runbook.md`, “Reporting re-run, backfill and rebuild”.

## Handover pack

| Document | File or directory |
| --- | --- |
| 01 · Business requirements | [01-brd.md](01-brd.md) |
| 02 · Work breakdown structure | [02-wbs.md](02-wbs.md) |
| 03 · Project plan | [03-project-plan.md](03-project-plan.md) |
| 04 · Technical specification, architecture v2, hardening roadmap and scan triage | [04-technical-specification.md](04-technical-specification.md) |
| 05 · Decision records | [adr/](adr/) |
| 06 · Operations runbook | [06-runbook.md](06-runbook.md) |
| 07 · Recovery plan and test report | [07-recovery.md](07-recovery.md) |
| 08 · Cost report | [08-cost-report.md](08-cost-report.md) |
| 09 · Release declaration | [09-release-declaration.md](09-release-declaration.md) |

## Final freeze checklist (D17-01, #660630)

Use the checks for D17-01 and D17-02 in `docs/02-wbs.md`, “W4 · Checkpoint 4 and final freeze on Thursday 24 December, 17:00”. See Documentation Guideline, section 2, Where and how, `docs/03-project-plan.md`, “Delivery calendar” and “Dependencies and risks”, and Deliverables and Timeline, The final week.

| Check | How | Result |
| --- | --- | --- |
| Document names | Open each handover link above. Match documents 01–09 to the guideline names, including numbered decision records in `docs/adr/`. | To record at the final freeze |
| Versions and dates | Check the opening version and date line in each document and decision record. | To record at the final freeze |
| Diagrams | Pair each diagram source with its rendered image. Open both and check that they match. | To record at the final freeze |
| Evidence and placeholders | Review each “To record” entry. Fill every value due by the freeze from dated evidence. Record any failed or incomplete check as an issue. | To record at the final freeze |
| DEV and PROD revisions | Verify both environments. Record both running revisions and compare the documents with what runs. | Done 22 December: DEV and PROD at `10d0216`; rechecked 23 December after v1.0.12: DEV and PROD at `90a7e84` |
| Running digests | Match each running image ID to its release record and enter the DEV and PROD digests above. | Done 22 December: all eight match; rechecked 23 December after v1.0.12: all eight unchanged; rechecked 23 December after v1.0.13: build 65 matched the five application digests and the pinned Alloy digest. On 23 December, build 70 matched all five application digests with DEV and kept the same pinned Alloy digest |
| Final tag | Place `v1.0-final` on the verified commit. Record its commit, the PROD deployment tag, commit and deploy time. Apply the folder comparison under Release identity if the commits differ. | Done 22 December: `v1.0-final` and `v1.0.11` on `10d0216`, build 62; rechecked 23 December: `v1.0-final` and `v1.0.12` on `90a7e84`, build 64; rechecked 23 December: `v1.0-final` and `v1.0.13` on `5487adf`, build 65. After build 70 on 23 December, `v1.0-final` and `v1.0.14` both point to `419c200` |
| Checkpoint 4 evidence | Demonstrate must-haves 6–10. Link the restore, drills, report history, privacy checks, rerun and failure emails on the Redmine evidence page. | To record at the final freeze |
| Cost review | Record the second Week 4 cost check and its billing cutoff before submission. | To record at the final freeze |
| Freeze decision and demonstration | Record sign-off, the decision and remaining issues. Agree which frozen digest, recorded change and DEV gate results to show. | To record at the final freeze |
| CI access key | Deactivate the key after the final release check and verify its inactive status. | To record at the final freeze |
| Grafana Cloud write tokens | At handover, revoke the PROD metrics write token and the PROD logs write token (`logs:write` access policy). | To record at handover |
| Redmine submission | Link documents 01–09 on the evidence page. Submit the declaration and at most eight slides on Redmine before 17:00 Dhaka on 24 December. Check the links and submission time. | To record at the final freeze |
| No release or manual change after the freeze | Record the cutoff and last release. Check release history and the manual change log against the cutoff. The [Option 2 record](option2-auto-export.md) lists the 22 Dec manual changes. Show the frozen digest and recorded change at the presentation. | To record at the final freeze |
| Holiday shutdown | Verify shutdown before 25 December and record stop evidence on Redmine. | To record at the final freeze |

## Redmine slide outline

1. Checkout, recovery and daily sales must agree
2. DEV gates control which release reaches PROD
3. The daily sales report can be rebuilt from retained exports
4. Missing probes leave the 99.00% objective unproven
5. The isolated restore recovered 21 confirmed bookings in 10 seconds
6. Three drills and a full PROD rebuild lost no confirmed records
7. The standard month projects at USD 16.23 against USD 19.00 planned
8. The freeze will tie the handover to the verified PROD release

## Sign-off

| Field | Value |
| --- | --- |
| Prepared by | To record at the final freeze |
| Reviewed by | To record at the final freeze |
| Date | To record at the final freeze |
