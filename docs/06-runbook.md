# Seatly operations runbook

**Version 0.3 · 21 December 2026** · v0.3 documents the same-workspace rebuild and both failure emails. v0.2 added reporting re-run, backfill and rebuild (#660623). Checkpoint 4 (Thursday 24 December) adds procedures to start, stop, deploy, roll back and rebuild the services, plus the action for each alert.

**Purpose:** Let an operator who has never seen Seatly run it, measure it and recover it.

For the Checkpoint 4 recovery drills and their results, see the [Recovery Plan and Test Report](07-recovery.md).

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

- the period, the window and the SLO;
- for each day and entry: scheduled, collected, missing, successful and failed probes;
- the numerator (successful probes), the denominator (scheduled probes) and the missing samples;
- the SLI with missing samples counted as failures, and the SLI with gaps treated as incidents, each marked `met` or `missed`;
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

To test the tunnel alert (NFR-OBS-02), during the PROD alert hours: close `prod-tunnel.sh` with Ctrl+C and note the time. Wait for the `SeatlyProdTunnelDown` firing email. Start the tunnel again and note the time. Wait for the resolved email. Check in Prometheus that `blackbox-prod` probes continued during the test.

### Alert hours

- PROD alerts are emailed Monday to Friday, 09:10–17:55 Asia/Dhaka, and never on 16 or 25 December.
- DEV alerts are never muted.
- The CloudWatch alarms on the PROD instance (CPU utilisation, CPU surplus credits and system status) email at any time, independently of the DEV VM.

### Evidence

The SLI reports and the live tunnel-loss test are on Redmine #660617. The alert tests are on #660616.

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
