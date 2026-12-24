# Seatly operations runbook

**Version 0.7 · 24 December 2026** · Adds the hosted alert procedure, collector access checks and the freeze cut-off (#660631).

**Version 0.6 · 22 December 2026** · Clarifies the presentation date for startup and cleanup (#660630).

**Version 0.5 · 22 December 2026** · Recorded the full PROD rebuild result (#660629).

**Version 0.4 · 21 December 2026** · Added start, stop, release, rollback and rebuild procedures, alert actions and demonstration checklists (#660629).

**Version 0.3 · 21 December 2026** · Added the same-workspace reporting rebuild and both failure emails (#660623).

**Purpose:** Let an operator who has never seen Seatly run it, measure it and recover it.

## At a glance

| Environment | What runs there | How to reach it | Normal hours (Dhaka) |
| --- | --- | --- | --- |
| DEV | K3s application, registry, Jenkins and monitoring on one VirtualBox VM | From Windows, browse `http://localhost:8180` (check `vagrant port`). On the host-only network, use `http://192.168.56.10:8081` for Jenkins, port 9090 for Prometheus and port 3000 for Grafana. | On demand. Keep DEV awake throughout PROD monitoring. |
| PROD | Application, PostgreSQL and Redis on one EC2 K3s node | From an approved workstation, browse `https://<node>/` at the current PROD address. Use Session Manager for a node shell. | Monday to Friday, 09:00–18:00, except 16 and 25 December. Backup at 17:30. |
| Reporting | Daily sales job, private Volume and Silver and Gold tables | In the reporting workspace, open Jobs → `seatly_w1_smoke`. | Per export batch. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. See the [weekday schedule and retry steps](option2-auto-export.md) and the [release record](09-release-declaration.md#v1012-release-automatic-export). |

## Start and stop DEV

1. **Start before monitoring or releasing.** Quit Docker Desktop. From the repository root in Windows PowerShell run:

   ```powershell
   cd infra/vagrant
   vagrant up --provider=virtualbox
   vagrant port
   kubectl --kubeconfig .kube/seatly-dev.yaml get nodes
   ```

2. Wait for `Ready`. Open the mapped HTTP port and Prometheus. Monitoring containers restart with the guest. If setup failed, check free RAM and disk against `infra/vagrant/README.md`, “Start DEV”. Run `vagrant provision` from the same directory and repeat the checks.
3. **Stop after collection ends.** Wait for active Jenkins builds to finish. Stop the tunnel with Ctrl+C. From `infra/vagrant`, run `vagrant halt`. Then run `vagrant status` and check that it shows `poweroff`. If monitoring ended during the service window, record the gap under “Record an instrumentation incident”.

Sources: `infra/vagrant/README.md`, “Start DEV” and “Jenkins in DEV”, and `ops/monitoring/README.md`, “Where it runs”.

## Start and stop PROD

1. **Normal service.** Let the weekday scheduler start the node at 09:00 and stop it at 18:00. It skips the start on 16 and 25 December and still requests the evening stop. Check the 17:30 backup completed and any export finished before shutdown. For a missed start, check the holiday list and power log before intervening.
2. **Manual transition.** Use an agreed window. For a stop, drain traffic and check the backup and export first. In PowerShell at the repository root, use the initialized PROD checkout. Substitute the deployed power function name. Choose one assignment in that shell: `$action = 'start'` for startup or `$action = 'stop'` for shutdown. Then run the block once:

   ```powershell
   $env:AWS_PROFILE = Read-Host 'Assigned MFA provisioning profile'
   $env:AWS_REGION = 'ap-southeast-1'
   $instance = terraform -chdir=infra/terraform/prod output -raw instance_id
   $functionName = '<power-function>'
   $testDir = 'infra/terraform/prod/.terraform'
   @{ action = $action } | ConvertTo-Json -Compress | Set-Content -Encoding ascii "$testDir/event.json"
   $meta = aws lambda invoke --function-name $functionName --payload "fileb://$testDir/event.json" --output json "$testDir/result.json" | ConvertFrom-Json
   if ($LASTEXITCODE -ne 0) { throw "Invocation failed for $action." }
   Get-Content "$testDir/result.json"
   if ($meta.FunctionError) { throw "Lambda returned a function error for $action." }
   ```

3. **Check a start.** Expect `pending` or `running`. A holiday returns `skipped-holiday`. On a service day run `aws ec2 wait instance-status-ok --instance-ids $instance`, then `aws ssm start-session --target $instance`. In that shell run `sudo k3s kubectl get nodes`. Require one Ready node and check both browse probes after opening the tunnel.
4. **Check a stop.** Expect `stopping` or `stopped`. Run `aws ec2 wait instance-stopped --instance-ids $instance`. If either transition fails, run `aws logs tail <power-log-group> --since 1h --format short` with the private log group name. Check the action, result and EC2 state before retrying. Escalate a failed waiter or a missed backup.

Sources: `infra/terraform/prod/schedule.tf`, `holidays` and `aws_cloudwatch_event_rule.power`, and `infra/terraform/prod/README.md`, “Verify stop, start and CloudWatch logs” and “Verify the disk, interface and node”.

## Start and check the monitoring tunnel

1. Keep DEV and the workstation awake for the service day. With PROD running and your AWS session active, run `bash ops/monitoring/prod-tunnel.sh` from the repository root in Git Bash. Leave the terminal open. The script refreshes the browse address and reconnects after a drop.
2. In Prometheus, open **Targets**. Check that `prod-kubernetes` and `prod-traefik` are up. Query `probe_success` and check that both PROD entries return 1. A green browse probe alone cannot verify the tunnel.
3. If targets stay down, check the power state and AWS session, then restart the tunnel. After node replacement, refresh the scrape token and CA as described in `ops/monitoring/README.md`, “PROD access”. Run `vagrant provision` in `infra/vagrant` and check Targets again.

## PROD collector (Grafana Cloud)

1. **Set up on the node.** Before release or after a rebuild, check the ServiceAccount, three metrics bindings and separate log Role and RoleBinding against `ops/monitoring/kubernetes/overlays/prod/alloy-reader.yaml`. The PROD monitoring overlay includes them. Reconcile missing or changed objects by applying the reviewed manifest.

   Check for Secret `seatly-grafana-cloud` in `seatly-prod`. Create it if missing. Enter `GRAFANA_CLOUD_REMOTE_WRITE_URL`, `GRAFANA_CLOUD_USERNAME` and `GRAFANA_CLOUD_WRITE_TOKEN` at hidden prompts and pass the values to kubectl through standard input. Keep the token out of the command line, shell history and chat. Terraform and the secrets sync do not restore this Secret. Without it the Alloy pod cannot start and the release fails while waiting for rollout.

   Add `GRAFANA_CLOUD_LOKI_URL`, `GRAFANA_CLOUD_LOKI_USERNAME` and `GRAFANA_CLOUD_LOKI_WRITE_TOKEN` to the same Secret before release. Use the complete push endpoint. Enter the values at hidden prompts and pass them to kubectl through standard input. Keep the metrics keys. Alloy cannot start without all six keys.

   Create the Loki token from an access policy with only the `logs:write` scope for the stack used by Seatly. Without that scope, Alloy logs `final error sending batch` with status 401 and `loki_write_sent_entries_total` stays at 0. After changing any key, run `sudo k3s kubectl -n seatly-prod rollout restart deploy/seatly-alloy` because Alloy reads the Secret only at startup.

2. **Check after release.** Run `sudo k3s kubectl -n seatly-prod get deployment seatly-alloy`. Expect `1/1` ready. In Grafana Cloud Explore, `up{env="prod"}` returns the `prod-kubernetes` and `prod-traefik` targets. `probe_success{job="blackbox-prod-internal"}` returns two series.

   Use an approved booking journey to produce non-health traffic. Select Loki in Explore. Check `{env="prod"}` for each of the six services that emitted eligible JSON in the selected window. Health, readiness and metrics requests are filtered out. Check that no line contains an email address, IP address or token.

3. **Stop without a release.** Run these commands on the node.

   ```sh
   sudo k3s kubectl -n seatly-prod scale deployment/seatly-alloy --replicas=0
   sudo k3s kubectl -n seatly-prod get deployment seatly-alloy
   ```

   The next release restores one replica. An older rollback slot without Alloy leaves it running. Scale it to zero if needed.

4. **On 24 December 2026**, revoke both PROD write tokens (metrics and logs) in Grafana Cloud. Verify both revocations in the access policies and check that fresh PROD samples and logs stop. Use local Grafana, the monitoring tunnel and Alertmanager for live checks. Keep the Alloy scan review separate. Its exceptions are due on 31 January 2027.

**DEV data source.** The private data source connection (PDC) has its own credential. On a fresh VM, provision the agent from the stack's PDC setup with that credential kept private. Check the connection status and query DEV Prometheus through the hosted data source. If the DEV column is empty and you see `socks connect` errors, check `pdc-agent` with `sudo docker ps -a` in the DEV VM. If it stopped, run `sudo docker start pdc-agent` and check that its restart policy is `unless-stopped`.

## Deploy a release

1. **Automatic release (#660612).** Put exactly one matching `v1.0.<n>` tag on the main merge commit. Use the next free number. For a local merge, push both refs with `git push --atomic origin main <tag>`. A tag push alone starts no build. Follow the `seatly-dev` build with `PROD_MODE=off`. Tests, Trivy, DEV rollout, synthetic checkout and digest checks must pass. Passing the DEV gates is the client's standing approval. The decision runs Monday to Friday from 09:10 up to but excluding 14:30 Dhaka. No matching tag ends at DEV. Multiple matches fail the decision.
2. **Manual release.** For a late tag or missed window, open **seatly-dev → Build with Parameters** in working hours. Select `PROD_MODE=dry-run` to rehearse, or `deploy` to release. Set `PROD_RELEASE_TAG` to the numeric release tag on the build commit (optional for dry-run). Check the release record and type its revision within 30 minutes. A dry run copies real images, checks the overlay on PROD and makes one booking on the live release.
3. **Verify.** Jenkins checks the copied digests and runs `bash deploy/kubernetes/scripts/prod-deploy-ssm.sh`. For a deploy, open the build's `ci-results/prod/deploy-<revision>.txt`. Match the running image IDs across six application Deployments to the five promoted digests. Require Ready workloads and a successful booking. For the approved manual release on 23 December see [build 70](09-release-declaration.md#v1014-release-prod-application-logs-in-grafana-cloud).
4. **On failure.** Open the first failed stage. Correct a failed gate or tag mismatch before another build. For an apply or smoke failure, check rollback below before any retry. The planned freeze is Thursday 24 December at 17:00 Dhaka. The final tag `v1.0-final` does not match the numeric rule and starts no release.

Sources: `deploy/kubernetes/overlays/prod/README.md`, “Automatic release after DEV” and “Manual Jenkins fallback”, `Jenkinsfile`, “PROD release decision” through “PROD deploy over SSM”, and `docs/04-technical-specification.md`, “Build, promote and observe”.

## Roll back a release

1. **Failed deploy.** Let the node reapply its saved last good release and repeat the smoke booking. The build stays failed even when service returns. Check the SSM result for the restored revision, compare running digests and confirm home and events are healthy. Keep the failed build and probe output.
2. **Fault found after a successful release.** In **seatly-dev → Build with Parameters**, select `PROD_MODE=rollback-dry-run` and leave `PROD_RELEASE_TAG` empty. Within 30 minutes type the previous revision saved on the node. Match it to the prior successful release record. This checks the saved overlay and makes a booking on the live release.
3. When the rehearsal passes, repeat with `PROD_MODE=rollback`, the tag empty and the same typed revision. Jenkins runs `bash deploy/kubernetes/scripts/prod-deploy-ssm.sh` in rollback mode. Require the previous tag and revision in the result, matching runtime digests, a passing booking and healthy probes.
4. If there is no saved release, the revision differs or the fallback fails, stop release attempts. Preserve `ci-results/prod/` and escalate with the serving revision and probe results. If the node is lost, use “Backup, restore and node rebuild”.

Sources: `Jenkinsfile`, “PROD rollback preflight” through “PROD manual rollback over SSM”, and `deploy/kubernetes/scripts/prod-deploy-ssm.sh`, manual and automatic rollback results.

## Backup, restore and node rebuild

1. **Backup.** Before a manual stop or node replacement, stop new writes and let payments and ticket work finish. On PROD run `sudo systemctl start seatly-backup.service` for a fresh set. For a manual or scheduled backup, run `sudo journalctl -u seatly-backup.service -n 20 --no-pager`. Require the completion message for seven files uploaded and the final `SHA256SUMS` in the dated set. An incomplete set cannot be used. Keep the last verified set, resolve the upload error and repeat with writes quiet.
2. **Restore.** On an isolated host, prepare a private restore root and reader as in [ops/recovery/README.md, “Isolated restore”](../ops/recovery/README.md#isolated-restore). From the repository root run:

   ```sh
   bash ops/recovery/restore.sh --s3 '<backup-prefix>' --target drill-download --target-isolated --verify-only
   bash ops/recovery/restore.sh --local "$SEATLY_RESTORE_ROOT/drill-download/set" --target drill-load --target-isolated
   ```

   Proceed to the load only if all six checksums pass. Require manifest totals, latest confirmation and all nine link checks to agree. Keep the failed target and original set if they differ. Retry under fresh target names.
3. **Replace a lost node.** Follow [docs/07-recovery.md, “Single-node replacement”](07-recovery.md#single-node-replacement). For a planned replacement, obtain approval, verify the backup and save the release files and baseline off-node first. Use the documented one-node replacement and follow-up plan. Run `seatly-prod-redeploy` with the saved tag and source build. Restore with writers paused. Compare records, restore traffic only after a fresh booking has a ticket, and verify the tunnel. On a mismatch, keep writes paused and follow “Stop and fallback”.

| Recovery evidence on 21 December | Result |
| --- | --- |
| Isolated restore (#660624) | PROD backup finished 05:53:06 UTC. All 6 checksums matched. The restore took 10 s. It recovered 21 confirmed bookings, 21 payments and 21 tickets for SGD 51600 minor units. All 9 linked-record checks found 0 problems. Backup age was 3 h 05 min and the latest confirmation was 5 h 31 min old against the 9 h target. |
| Failure drills (#660625) | Pod kill about 6 s, database restart about 13 s, node reboot about 89 s (upper bound). Data loss was 0 in each drill. No confirmed record was missing, extra or changed. The automatic certificate check after boot (NFR-AVL-03) is unverified. |
| Full rebuild (#660626) | DEV records matched after 55 s. A new booking had a ticket after 85 s. The one-off redeploy job passed its dry run against PROD. On 22 December the full PROD rebuild passed: a fresh booking had its ticket after 24 min 46 s, browse recovered after 14 min 0 s and data loss was 0. |

Sources: `ops/recovery/README.md`, “Daily backup” and “Result on 21 December 2026”, and `docs/07-recovery.md`, “Evidence and results” and “Rebuild evidence and results”.

## Secret rotation

1. Rotate the Jenkins CI key every 90 days. Create a second key in IAM and update the Jenkins username/password credential `seatly-aws-ci`. Enter both parts directly in Jenkins.
2. Run the manual release `dry-run` above. Check promotion, SSM and the live smoke booking. On success deactivate and delete the old key. Deactivate the active key when no release is planned.
3. If verification fails, keep the old key available and correct the Jenkins credential before retrying. For a suspected exposure, deactivate the affected key and escalate immediately. Its SSM access runs as root.
4. For PROD application secret rotation, update the private inputs and increment `secrets_version`. Terraform writes 12 SecureStrings (11 application values and one Databricks token). Review the plan before apply. Follow “Verify the state and exporter” for the write-only state check. The node syncs only the 11 application values at boot. The host exporter reads the token separately. Coordinate the consumer restart and check readiness and checkout. Stop if the check fails.

Sources: `docs/adr/0002-jenkins-ci-user.md`, “Consequences”, `infra/terraform/prod/README.md`, “Jenkins CI user (#660605)” and “Inputs and review”, and `docs/04-technical-specification.md`, “Deviations and known gaps”.

## Service level

**Requirements:** NFR-AVL-01, PLT-MH5-05, NFR-OBS-02 and AS-08.

### Definition

| Item | Value |
| --- | --- |
| SLI | Successful one-minute Blackbox browse probes ÷ scheduled probes in the service window |
| Entries | Home (`/`) and events (`/api/events`), probed separately |
| Probes | Prometheus job `blackbox-prod` for PROD and `blackbox-dev` for DEV, every 60 s, from the DEV VM |
| Service window | Monday to Friday, 09:10–17:55 Asia/Dhaka (03:10–11:55 UTC), not on 16 or 25 December |
| Scheduled probes | 525 per entry per service day, 1050 per environment per service day |
| SLO | 99 % of scheduled probes successful over the reporting period (NFR-AVL-01, AS-04) |
| Missing samples | Counted as failures, unless each gap is recorded as an instrumentation incident (AS-08) |

The window is the same as the PROD alert hours (`prod-working-hours` and `prod-holidays` in `ops/monitoring/alertmanager/alertmanager.yml`). PROD runs Monday to Friday from 09:00 to 18:00 Asia/Dhaka (`infra/terraform/prod/schedule.tf`), so the window starts 10 minutes after the start and ends 5 minutes before the stop. The SRS proposed Sunday to Thursday, 09:00–18:00 (AS-04). The PROD schedule and the alert hours use Monday to Friday, so the SLI follows them.

The PROD probes go to the public HTTPS entry point. They do not use the monitoring tunnel, so a lost tunnel does not lower the SLI. They stop when the DEV VM stops.

### Measure it

`ops/monitoring/sli-report.sh` reads the probe results from Prometheus on the DEV VM. Prometheus keeps 15 days of data, so run the report within 15 days. Run it only after the last day's window has closed (17:55 Asia/Dhaka). Run it from `infra/vagrant` on the workstation:

```
vagrant ssh -c "bash /seatly/ops/monitoring/sli-report.sh prod 2026-12-17"
vagrant ssh -c "bash /seatly/ops/monitoring/sli-report.sh prod 2026-12-17..2026-12-18 /seatly/report.txt"
```

- The first argument is `prod` or `dev`. The second is one day or a range `FIRST..LAST` of at most 15 days.
- Weekends, 16 December and 25 December are listed as not service days and are not counted.
- The optional third argument saves a copy of the report. The script never overwrites an existing file.
- `PROMETHEUS_URL` changes the Prometheus address (default `http://127.0.0.1:9090`).

The report shows:

- the period, the window and the SLO.
- for each day and entry: scheduled, collected, missing, successful and failed probes.
- the numerator (successful probes), the denominator (scheduled probes) and the missing samples.
- the SLI with missing samples counted as failures, and the SLI with gaps treated as incidents, each marked `met` or `missed`.
- each gap in collection, the failed probes and the alerts that fired in the window.

To check a day by hand, get the window close of that day as a Unix time in the VM, for example `date -u -d '2026-12-17 11:55' +%s` (1797508500). Then run these in Prometheus (`http://192.168.56.10:9090`):

```
count_over_time(probe_success{job="blackbox-prod"}[525m] @ 1797508500)
sum_over_time(probe_success{job="blackbox-prod"}[525m] @ 1797508500)
```

The first gives the collected probes and the second the successful probes for each entry. They must match the report.

### Record an instrumentation incident

Record one when the report lists a gap, or when the DEV VM, the workstation or its approved public IP was not available during the window (AS-08). Do not edit or delete Prometheus data.

1. Note the date, the start and end times (Asia/Dhaka), the entries affected and the missing probes from the report.
2. Write the cause and what was done.
3. Add it as a note on the Redmine ticket for that day, with the report attached.
4. In the SLI result, state which figure is claimed. Use "gaps as incidents" only if every listed gap is recorded. Otherwise use "missing counted as failures".

### Monitoring loss

| Loss | What happens | What to do |
| --- | --- | --- |
| Tunnel (`prod-tunnel.sh` closed or broken) | After 3 minutes `SeatlyProdTunnelDown` fires and is emailed during the PROD alert hours. It holds back the single PROD `SeatlyTargetDown` and `SeatlyUnavailable` alerts. PROD Kubernetes metrics stop. Blackbox probes continue. | Check the tunnel window in Git Bash. Restart it with `bash ops/monitoring/prod-tunnel.sh`. If it is running, check that the PROD node is up and that the scrape token was copied again after a rebuild. The resolved email confirms recovery. |
| Collector (DEV VM or a monitoring container down) | No probes, no scrapes and no Alertmanager email. Only the CloudWatch alarms still send email. | Start the VM with `vagrant up` in `infra/vagrant`. The containers restart by themselves. Record the gap as an instrumentation incident. |
| Grafana Cloud collector (seatly-alloy stopped, Secret missing or token expired) | No PROD data reaches Grafana Cloud; after 3 minutes SeatlyProdTelemetryDown fires there. The DEV stack, tunnel and outside probe are not affected. | Follow `SeatlyProdTelemetryDown` below. After the planned cut-off use the local monitoring path. |

To test the tunnel alert (NFR-OBS-02), during the PROD alert hours: close `prod-tunnel.sh` with Ctrl+C and note the time. Wait for the `SeatlyProdTunnelDown` firing email. Start the tunnel again and note the time. Wait for the resolved email. Check in Prometheus that `blackbox-prod` probes continued during the test.

### Alert hours

- PROD alerts are emailed Monday to Friday, 09:10–17:55 Asia/Dhaka, and never on 16 or 25 December.
- DEV alerts are never muted.
- The CloudWatch alarms on the PROD instance (CPU utilisation, CPU surplus credits and system status) email at any time, independently of the DEV VM.

### Evidence

The SLI reports and the live tunnel-loss test are on Redmine #660617. The alert tests are on #660616.

On 17–18 December, 09:10–17:55 Dhaka, all 1,628 collected PROD probes succeeded. With missing probes counted as failures, availability was 1,628 of 2,100 scheduled probes, or **77.52%**. The 99.00% objective is not proven.

## Action for each alert

Use the environment, service and instance labels from the alert. Run PromQL in DEV Prometheus unless the rule is hosted. For host commands use the affected guest, or Session Manager for PROD. For the EC2 waiter, set `$instance` as in “Start and stop PROD”.

| Alert | What it means | First check | Fix | Escalate when |
| --- | --- | --- | --- | --- |
| SeatlyUnavailable | Home or events failed for 3 min. | Run `probe_success == 0` in Prometheus. Open the failed entry. | Restore the affected ingress or workload. For a bad release follow rollback. Check both entries. | The entry stays down or checkout fails. |
| SeatlyTargetDown | One scrape target has been down for 3 min. | Run `up{job!~"blackbox-.*"} == 0`. Read the error in Targets. | Restore the named exporter or repair scrape access. For all PROD targets down, check the tunnel first. | The target stays down after access and workload health are restored. |
| SeatlyProdTelemetryDown (hosted) | No healthy PROD scrape targets for 3 min. Check the external probes separately for service failure. | Check node health, Alloy readiness (1/1), outbound HTTPS, the metrics write scope and remote write errors in Alloy logs. | Before the cut-off, correct the connection or credentials and restart Alloy after a credential change. In hosted Explore confirm all expected `prod-kubernetes` and `prod-traefik` targets are up and check for the resolved email. | Escalate persistent loss or a missing resolution to the engineering lead. After planned revocation use local monitoring. |
| SeatlyProdTunnelDown | No PROD scrape target answers for 3 min. | Run PromQL `up{env="prod", job=~"prod-kubernetes\|prod-traefik"}`. Check for all zeros or no series. | Follow “Start and check the monitoring tunnel”. Allow 2 min for the alert to clear after recovery. | The node is healthy but targets stay down after reconnect and credential checks. |
| SeatlyPodCrashLoop | CrashLoopBackOff in the last 5 min or more than 3 restarts in 15 min. | Run `max_over_time(kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"}[5m])` in Prometheus. Check the named pod's restarts and previous container log. | Correct the startup error or roll back the release that introduced it. | Restarts continue or the service has no Ready pod. |
| SeatlyHighMemory (node-memory) | Node memory available below 10% for 5 min. | Run `free -m` on the node. Check available memory and recent load. | Pause optional load and check that available memory recovers. | Pressure persists or workloads lose readiness. |
| SeatlyHighMemory (oomkilled) | A container was killed for exceeding available memory in the last 15 min. | Run `kube_pod_container_status_last_terminated_reason{reason="OOMKilled"}` in Prometheus. Match the container and termination time. | Reduce its load. Roll back a release that raised usage. Check readiness before resuming. | Kills recur or a data service cannot recover. |
| CloudWatch CPU high (`cpu_high`) | Average CPU at least 80% for two 5 min periods. | Run `uptime` on PROD. Compare load with the CPUUtilization graph and active jobs. | Pause optional traffic or jobs. Watch CPU and browse probes. | CPU stays high after load falls or probes fail. |
| CloudWatch surplus credits (`cpu_credits`) | EC2 charged surplus CPU credits in a 5 min period. | Run `uptime` on PROD. Check CPUSurplusCreditsCharged and the power log for excess run time. | End optional load. Restore the scheduled stop after backup. | New charges continue or projected spend exceeds plan. |
| CloudWatch system status (`status_recover`) | AWS system status failed for 2 min. | Run `aws ec2 wait instance-status-ok --instance-ids $instance`. Check EC2 recovery history. | Let EC2 recover the node. Then check Ready, stores, tunnel and both browse entries. **Never force this alarm. Its recover action restarts the node.** | The waiter fails, health stays down or records differ. |
| Seatly daily report failed | The job notice and SQL email identify a failed report run. | Run the Gold `SELECT` in “Reporting re-run, backfill and rebuild”, step 5. Compare to the last good result. Match the email day, step and reason to the run history. | Correct the input or failed check. Replay the accepted batch and compare totals. | Gold changed on failure, totals still differ or either email is missing. |

Sources: `ops/monitoring/prometheus/rules/seatly.yml`, group `seatly`, `infra/terraform/prod/alerts.tf`, metric alarms `cpu_high`, `cpu_credits` and `status_recover`, and `data/databricks/databricks.yml`, alert `seatly_report_failure`. Node checks come from `infra/vagrant/scripts/measure-dr1.sh`.

## Reporting re-run, backfill and rebuild

**Requirements:** PLT-MH8-05, PLT-MH8-07 and PLT-MH8-08.

1. **Re-run one date.** Save the current Gold result from step 5. In Jobs, open `seatly_w1_smoke` and choose **Run now with different parameters**. Use the original `business_date` (YYYY-MM-DD) and `batch_id` from the successful `workspace.seatly.report_runs` row. Together they select the retained CSV and manifest under `volume_root/date=YYYY-MM-DD/`. Let the job supply a new run ID. Repeat with the same inputs after the first run succeeds. Each replay replaces the affected sales dates. The new run changes `run_id` and `published_at`. Compare `event_title` and the columns in step 5 with the baseline. All six business columns and the totals must match.
2. **Backfill a past date.** Select the past export's business date and batch UUID and run the same job. If the day has several batches, run each accepted batch in its original export order. Check the affected Dhaka sales dates and confirm unrelated dates still match the baseline. The export folder uses the business date. Gold groups bookings by the Dhaka date of confirmation, which can differ.
3. **Rebuild Silver and Gold.** For a clean rebuild use an isolated reporting workspace with empty or absent `workspace.seatly.silver_bookings` and `workspace.seatly.gold_daily_event_sales`. Make the retained CSV/manifest pairs available at the private Volume path there. For the same-workspace rebuild used in the drill, first rename the Silver and Gold tables with a date suffix. Never drop them. Use the original successful run history to list each distinct accepted batch needed for the comparison range, including earlier bookings and later updates affecting those dates. Run each pair as in step 1 in original export order, waiting for success between batches. The job creates the tables and rebuilds them from those files. In the same workspace, compare both rebuilt tables with their renamed originals. Keep the originals until the comparison passes, or restore them if it fails.
4. **Check a failure and recover.** Supply the deployment recipient through `BUNDLE_VAR_failure_recipient`. For the fault drill use a separate test batch for a day with a good report. Keep the CSV and its hash intact and change a per-currency amount in the test manifest's `confirmed_amounts_by_currency`. Keep `confirmed_amount_minor` unchanged so the Week 1 batch verification passes and the reporting check fails. Check that the job fails and two emails arrive. The job sends a short failure notice. The SQL alert email, **Seatly daily report failed**, contains `day=YYYY-MM-DD step=check:totals_match reason=...` with the differing totals. For a `verify_batch` failure the line has `step=verify_batch`. Match it to `business_date`, `failed_step` and `reason` in the failed run's history row. Compare Gold with the saved good result. Correct the test input and re-run the accepted batch for that day.
5. **Compare totals and link evidence.** Run the query below before the drill and after each run. Save the ordered rows for the same sales dates each time. Each date, event and currency must have one row. Compare both count and amount for every key, including missing or extra keys. Link the baseline, failed run, received email, replay runs, backfill and clean rebuild comparisons on #660623.

   ```sql
   SELECT sales_date, event_id, event_title, currency, confirmed_count, amount_minor
   FROM workspace.seatly.gold_daily_event_sales
   ORDER BY sales_date, event_id, currency
   ```

Runs for 9, 18 and 21 December are retained. On 21 December the failed check and both emails, same-day rerun, backfill and same-workspace rebuild all passed (#660623).

## Before the final demonstration

Presentation day (28 or 29 December, as assigned after Checkpoint 4) · #660632. Use the declaration from the Thursday 24 December, 17:00 Dhaka freeze. Frozen revision and digests: To record at the freeze.

- [ ] Start DEV first. Check the node, Jenkins and monitoring. Confirm the scheduled PROD start, or use the manual start procedure. Wait for EC2 status checks and K3s Ready, then start the monitoring tunnel.
- [ ] Open **Seatly service health** in local Grafana. Check PROD targets, Ready workloads and healthy home and events probes. Review active alerts before proceeding.
- [ ] In the authorised PROD shell define the namespace helper from [docs/07-recovery.md, “Drill conditions and criteria”](07-recovery.md#drill-conditions-and-criteria). Run `k get pods -o json`. Compare each running container's `imageID` digest with its frozen entry in [docs/09-release-declaration.md, “Versions and digests in PROD”](09-release-declaration.md#versions-and-digests-in-prod). Include the booking relay, which uses the booking image, and Alloy. Check the scheduled export image in the CronJob separately. Stop on a missing entry or mismatch.
- [ ] Make one synthetic booking in PROD. Select an event, hold a seat, pay and confirm. Open the issued ticket and match it to the booking. Record the result on #660632. If checkout fails, save the failing step and resolve it before the demonstration.

## Clean-up after the demonstration

Presentation day (28 or 29 December, as assigned after Checkpoint 4) · #660634. **Teardown requires the owner's explicit approval at that time.** Stop before removing anything if approval or retention scope is unclear.

- [ ] Record approval and scope on #660634. End bookings and drain writes. Finish the export and backup. Verify the last set and preserve required data, release records and demonstration evidence outside the resources being removed.
- [ ] End release and reporting activity. Disable power schedules through the reviewed configuration. Close the tunnel and stop DEV after evidence collection. Verify that the Jenkins release access key remains `Inactive` after the 24 December cut-off. Deactivate the alert publisher key when its duties end.
- [ ] Review removal of bucket deletion protection. Empty approved application image stores and all approved raw and backup object versions and delete markers. Destroy the PROD Terraform root first. Keep the remote state backend until the PROD operation finishes.
- [ ] Migrate the bootstrap state to protected local storage and verify it. Only then empty state bucket versions and delete markers. Destroy the bootstrap root last.
- [ ] Check for leftover compute, volumes, snapshots, bucket versions and delete markers, images, logs, alarms, schedules and parameters. Attach the dated inventory to #660634. Record each retained item and its reason. Investigate unexpected leftovers before closure.

Sources: `infra/terraform/prod/README.md`, “Handover clean-up”, and `docs/08-cost-report.md`, “Resource inventory” and “Inventory reconciliation”.

| Handover check | Position on 21 December (#660628) |
| --- | --- |
| Cost | USD 4.1333 billed for 1–21 December against USD 14.32 planned for the engagement. Standard month USD 16.23 with the USD 5.00 allowance against USD 19.00 planned. Second Week 4 check: To record before the freeze. |
| Security | The source and five images had 0 secret scan findings. The public certificate is self-signed (PLT-MH7-05). The pipeline has no secret scan (PLT-MH7-06). Private Volume grants were not rechecked. The backup bucket has no expiry rule. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. |

Source: `docs/08-cost-report.md`, “Monthly projection worksheet”, “Cost Explorer check” and “Security checks”.
