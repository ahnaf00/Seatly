# Seatly recovery plan and test report

**Version 0.2 · 21 December 2026** · v0.2 records the results of the three drills (#660625).

**Version 0.1 · 18 December 2026** · v0.1 adds the drill sheet for D15-01 (#660625).

**Purpose:** Measure how long PROD takes to recover from each incident and which confirmed bookings survive it.

## Scope

On Monday 21 December, one day early, the PROD owner ran the three drills on the single K3s node, one at a time. Finish the evidence and restore normal service before starting the next drill. Full node replacement and restore belong to #660626. That procedure and its results will be added by Wednesday 23 December.

**Requirements:** PLT-MH6-03 requires timings and RTO/RPO for each incident. PLT-MH6-04 requires a procedure for each failure class. The [SRS](srs/SRS.md) sets the recovery criteria. The [technical specification](04-technical-specification.md) defines the recovery evidence.

## Timing and probes

1. Run the observer on the DEV VM (192.168.56.10), outside PROD. Keep the workstation and DEV VM awake. Confirm the monitoring tunnel is running and its PROD address mapping is current. The browse probes use the public HTTPS entry. The tunnel carries cluster monitoring.
2. On DEV, choose a fresh output path for each incident. Set `drill` to `pod`, `db` or `node`. Start the probe in its own terminal and keep it running through recovery.

   ```sh
   bash /seatly/ops/monitoring/release-probe.sh prod "/tmp/660625-$drill.csv" 2
   ```

3. Check the CSV for a complete healthy pair before starting. The script checks home (`/`) then events (`/api/events`). It follows redirects and allows 10 s per request. A successful request has curl exit 0, a final HTTP 2xx and result `ok`. Any other outcome is `fail`. A transport error has code `000`. The script uses the default 2 s sleep **after both requests**. Each row records completion time to the second in UTC.
4. Record **failure start** on the owner’s clock immediately before issuing the incident command. Use `date -u +%Y-%m-%dT%H:%M:%S.%6NZ`. Check that the DEV, PROD and database clocks agree before the drill. Keep the UTC timestamp including fractions as the booking cutoff. For the operator’s timeline also show Dhaka time (UTC + 6 hours).
5. **Detection** is the first `fail` row at or after failure start. Record the target and UTC time. **First healthy probe** is the completion time of the events row in the first complete post-failure pair with both rows `ok` after the observed interruption. Exclude requests already in flight at injection (use the CSV duration). If probes stay green, record “no failed probe observed” and use the first complete healthy pair after injection. Note when the affected component becomes Ready separately. A short outage can fall between samples.
6. **RTO** is first healthy probe time minus failure start. Report the observed interval and the precision of the evidence. **Probe gap** means the observer missed samples. Mark `GAP` with the affected entry, the surrounding UTC timestamps and the reason. Check request durations and the sleep before calling a delay a gap. A recorded timeout is a failed sample. Recovery could have occurred anywhere between the last failed observation and the first healthy pair. Use the actual bounding timestamps, including across gaps. If either bound is missing, report the available bound and mark the measurement incomplete.
7. Stop the probe with Ctrl+C after the component checks, healthy pair and SQL capture, or at handover if the drill is stopped. Save the CSV and its sibling `-summary.txt`. The separate [SLI report](../ops/monitoring/sli-report.sh) reads one-minute Blackbox samples from Prometheus. After the window it prints to stdout or also saves to the supplied report path. Follow the [runbook](06-runbook.md) for collection gaps.

## Last durable booking

Use psql on `bookings_db`. In the authorised PROD shell, open the session with the namespace helper defined below:

```sh
k exec -it postgres-0 -c postgres -- sh -c 'exec psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d bookings_db'
```

A committed row in `bookings` with status `CONFIRMED` is durable. The [backup query](../ops/recovery/backup.sh) uses the same status, amount and latest-booking order. A payment approval alone does not establish booking confirmation.

Arrange a quiet booking interval with the owner. Confirm one synthetic or real booking immediately before each drill. Let in-flight checkouts finish and keep new confirmations paused from the baseline capture through injection. If that interval cannot be accounted for, defer the drill. This makes the pre-drill list the complete set confirmed before failure start.

Run the block before injection with the psql variable `cutoff` set by `\set cutoff infinity`. After recovery, set it with `\set cutoff '<failure start UTC>'` using the recorded timestamp and repeat the entire block. Save both outputs outside PROD. The read-only snapshot keeps the list, totals and latest row consistent.

```sql
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL TIME ZONE 'UTC';

SELECT id, confirmed_at, currency, amount_minor
FROM bookings
WHERE status = 'CONFIRMED' AND confirmed_at < :'cutoff'::timestamptz
ORDER BY id;

SELECT currency, count(*) AS confirmed_count, sum(amount_minor) AS confirmed_amount_minor
FROM bookings
WHERE status = 'CONFIRMED' AND confirmed_at < :'cutoff'::timestamptz
GROUP BY currency ORDER BY currency;

SELECT id, confirmed_at
FROM bookings
WHERE status = 'CONFIRMED' AND confirmed_at < :'cutoff'::timestamptz
ORDER BY confirmed_at DESC NULLS LAST, id DESC LIMIT 1;

COMMIT;
```

Compare the sorted rows, confirmed counts and minor-unit sums per currency. Record both latest IDs and confirmation times. List missing, extra or changed IDs even if totals match. Investigate any mismatch. Exclude later bookings from both sides.

**RPO** is zero when every pre-failure confirmation is verified intact after recovery. For loss, measure back from failure start to the last durable pre-failure booking verified in the recovered records. Record that ID and time alongside the original latest booking. If older rows are missing, list the holes as well. If no booking survives or the baseline is incomplete, report the loss or available bound and mark RPO unverified.

## Drill conditions and criteria

Apply these checks before **each** incident. Run inside PROD alert hours, 09:10–17:55 Dhaka (03:10–11:55 UTC). Agree a stop time within that window with the owner. Verify the DEV observer, a healthy baseline, the fresh confirmed booking and its SQL capture. Confirm no release, backup or export is in progress. Keep the verified off-node backup available. Use the PROD node’s authorised Session Manager shell for host commands. In that shell define `k() { sudo k3s kubectl -n seatly-prod "$@"; }`. Check `k get nodes` shows one Ready node and `k get pods` shows the expected workloads ready.

| Incident | Pass condition in addition to the shared checks |
| --- | --- |
| Pod kill | The controller replaces the selected event-service pod automatically. The replacement is Ready and both browse entries are healthy. |
| Database restart | PostgreSQL returns automatically on its existing storage. The pod is Ready, the bookings query succeeds and both entries are healthy. |
| Node reboot | The same node, K3s, storage, workloads and monitoring tunnel recover automatically. Verify the entry and automatic certificate check after boot (NFR-AVL-03). Both entries are healthy. |

For a pass, verify the pre-failure records match and record both measures. NFR-REL-03 sets RPO ≤ 1 scheduled working day. Record a mismatch as a data-integrity failure even when the measured interval meets that target. NFR-REL-04 requires automatic recovery for each drill. There is no numeric RTO target for these three incidents. The proposed 60-minute RTO in NFR-REL-02 applies to full rebuild plus restore.

Stop at the agreed stop time or earlier if service needs intervention. Record failure if recovery needs manual repair, records differ, or a target is missed. Mark the result incomplete if evidence cannot establish recovery or data loss. Keep probing during diagnosis while the observer is available. Record any later manual action and recovery time separately.

## Pod kill

1. Complete the shared checks. In the PROD shell run `k get deployment event-service` and `k get pods -l app.kubernetes.io/name=event-service`. Select one Ready pod from that deployment and record its name and UID.
2. Record failure start. Run `k delete pod <selected-pod-name> --wait=false` once. Watch `k get pods -l app.kubernetes.io/name=event-service -w`. Record the replacement’s UID and Ready time.
3. Finish when the replacement is Ready, both probes are healthy and the SQL comparison is saved. If the replacement stays Pending or unready at the stop time, capture its events with `k describe pod <replacement-pod-name>` for the owner to diagnose scheduling or readiness. Hold the next drill.
4. Save the probe excerpt from baseline through recovery, summary, before/after SQL output and a redacted pod readiness screenshot as the pod evidence below.

## Database restart

1. Complete the shared checks. Run `k get statefulset postgres`, `k get pod postgres-0 -o wide` and `k get pvc`. Record the pod UID and bound claim name. Keep the claim in place.
2. Record failure start. Run `k rollout restart statefulset/postgres` once. Watch `k get pod postgres-0 -w`. Record when the new pod with the same name is Ready. Verify its UID changed and the same claim remains Bound.
3. Finish when both probes are healthy and the recovered database returns the comparison queries. If the pod or database fails to recover by the stop time, hand pod events and claim status to the database owner. Preserve the volume and the off-node backup for diagnosis.
4. Save the probe excerpt, summary, before/after SQL output and a redacted PostgreSQL readiness and claim screenshot as the database evidence below.

## Node reboot

1. Complete the shared checks. Record the node UID with `k get nodes -o custom-columns=UID:.metadata.uid` and boot ID with `cat /proc/sys/kernel/random/boot_id`. Keep the DEV observer open through loss of the PROD shell.
2. Record failure start outside the closing session. Issue `sudo systemctl reboot` once in the PROD shell. Watch the browse probes on DEV and the tunnel reconnect. When Session Manager returns, reconnect for observation and define `k` again.
3. Check the same node UID, a changed boot ID, `k get nodes`, `k get pods` and `k get pvc`. Verify the PROD scrape targets returned and the SQL comparison completes. Record the first healthy pair from the continuous log. Check the automatic entry and certificate verification evidence separately. The release probe skips certificate validation. If that boot check is still unavailable, record the NFR-AVL-03 gap and mark that criterion unverified.
4. Finish after these checks. If the node stays offline, the tunnel needs repair or a workload stays unready at the stop time, hand the timeline and instance status checks to the PROD owner. Use the runbook’s monitoring-loss procedure for observer or tunnel faults. Preserve the single node for diagnosis.
5. Save the probe excerpt, summary, before/after SQL output and a redacted node readiness and monitoring screenshot as the node evidence below.

## Evidence and results

Attach one set per drill to #660625. Use the prefixes `660625-pod`, `660625-db` and `660625-node`. For each prefix save `.csv`, `-summary.txt`, `-excerpt.csv`, `-timeline.txt`, `-before.txt`, `-after.txt` and `-ready.png`. Include the action timestamp, component Ready time, probe bounds, clock zones and any manual intervention in the ticket timeline. Crop screenshots to the relevant status and time.

| Incident | Date | Failure start (UTC) | Detection time (UTC) | First healthy probe (UTC) | Last booking before failure | Last recovered booking | Record comparison | RTO | RPO | Probe gaps | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Pod kill | 21 Dec 2026 | 06:01:42.293786 | 06:01:42.95 to 06:01:44.16 | 06:01:47.95 to 06:01:49.16 | `55faa41e-8233-46df-be1e-92cc3e812e6a` at 05:58:54.62374Z | `55faa41e-8233-46df-be1e-92cc3e812e6a` at 05:58:54.62374Z | 22 rows and SGD 54000 minor units before and after. 0 missing, 0 extra, 0 changed. | About 6 s (5.7 to 6.9 s) | 0 s | GAP before home at 05:59:32 to 05:59:42, 06:00:11 to 06:00:27 and 06:03:05 to 06:03:14. All were outside the interruption. | Pass |
| Database restart | 21 Dec 2026 | 06:06:48.340744 | 06:06:58.83 to 06:07:00.13 | 06:07:00.83 to 06:07:02.13 | `2c74743f-dea5-4232-a494-a7fb417623be` at 06:06:18.787183Z | `2c74743f-dea5-4232-a494-a7fb417623be` at 06:06:18.787183Z | 23 rows and SGD 56400 minor units before and after. 0 missing, 0 extra, 0 changed. | About 13 s (12.5 to 13.8 s) | 0 s | None. The 10 s step was the events timeout. | Pass |
| Node reboot | 21 Dec 2026 | 06:10:25.078727 | 06:10:25.83 to 06:10:27.13 | 06:11:53.84 to 06:11:55.14 | `c677897c-fcfa-4c39-b165-6c37bb783bfa` at 06:09:55.010233Z | `c677897c-fcfa-4c39-b165-6c37bb783bfa` at 06:09:55.010233Z | 24 rows and SGD 58800 minor units before and after. 0 missing, 0 extra, 0 changed. | About 89 s (88.8 to 90.1 s) | 0 s | GAP before the healthy pair from 06:11:33 to 06:11:51. Other gaps were 06:09:58 to 06:10:12, 06:13:50 to 06:14:07, 06:15:42 to 06:15:57 and four more from 06:16:02 to 06:17:07. | Recovery passed. NFR-AVL-03 certificate check unverified |

- Probe gaps use DEV time. Detection and first healthy times use PROD UTC. The attached `660625-clock-offset.txt` gives the offset for each window (about +3 s). Whole-second probe timestamps add 0 to 1 s of uncertainty.
- The replacement event pod became Ready at 06:01:47Z, seen at 06:01:48.018112Z (5.7 s after failure start). PostgreSQL became Ready at 06:06:51Z, seen at 06:06:51.836271Z (3.5 s).
- Database RTO includes the 10 s events timeout. The database was Ready before the observer could complete a healthy pair.
- The last node failure puts recovery above 70.8 s. Recovery occurred in the gap before the healthy pair. The observed 88.8 to 90.1 s is an upper bound.
- The monitoring tunnel also dropped briefly between the pod and database drills. All 13 targets were back by 06:04:40 on DEV, before the database drill.
- After the reboot, the owner saw the monitoring tunnel reconnect by itself. All 13 PROD scrape targets were back by 06:12:50 on DEV. PROD alerts reached pending only. None fired in Prometheus.
- The HTTPS entry recovered. The probe skips certificate validation and PROD uses a self-signed certificate. The NFR-AVL-03 automatic certificate check remains unverified.
