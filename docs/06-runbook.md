# Seatly operations runbook

**Version 0.1 · 17 December 2026** · v0.1 adds the service-level section (#660617). Start, stop, deploy, roll back and rebuild, the action for each alert and re-running the data job are added by Checkpoint 4 (Thursday 24 December).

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
