# Seatly recovery plan and test report

**Version 0.5 · 22 December 2026** · Records rebuild completion in the procedure, shortens booking identifiers and clarifies the restore prompt (#660630).

**Version 0.4 · 22 December 2026** · v0.4 records the PROD node replacement, restore and fresh booking results and the corrective actions (#660626), and names the DEV rehearsal script.

**Version 0.3 · 21 December 2026** · v0.3 merges the drill results (#660625) with the single-node replacement procedure (#660626). It also records the DEV rehearsal and the PROD redeploy dry run.

**Version 0.2 · 21 December 2026** · v0.2 records the results of the three drills (#660625).

**Version 0.2 · 18 December 2026** · v0.2 adds the single-node replacement procedure for D16-01 (#660626).

**Version 0.1 · 18 December 2026** · v0.1 adds the drill sheet for D15-01 (#660625).

**Purpose:** Measure how long PROD takes to recover from each incident and which confirmed bookings survive it.

## Scope

On Monday 21 December, one day early, the PROD owner ran the three drills on the single K3s node, one at a time. Finish the evidence and restore normal service before starting the next drill. The [single-node replacement](#single-node-replacement) and restore passed on 22 December (#660626).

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
| Pod kill | 21 Dec 2026 | 06:01:42.293786 | 06:01:42.95 to 06:01:44.16 | 06:01:47.95 to 06:01:49.16 | `55faa41e` at 05:58:54.62374Z | `55faa41e` at 05:58:54.62374Z | 22 rows and SGD 54000 minor units before and after. 0 missing, 0 extra, 0 changed. | About 6 s (5.7 to 6.9 s) | 0 s | GAP before home at 05:59:32 to 05:59:42, 06:00:11 to 06:00:27 and 06:03:05 to 06:03:14. All were outside the interruption. | Pass |
| Database restart | 21 Dec 2026 | 06:06:48.340744 | 06:06:58.83 to 06:07:00.13 | 06:07:00.83 to 06:07:02.13 | `2c74743f` at 06:06:18.787183Z | `2c74743f` at 06:06:18.787183Z | 23 rows and SGD 56400 minor units before and after. 0 missing, 0 extra, 0 changed. | About 13 s (12.5 to 13.8 s) | 0 s | None. The 10 s step was the events timeout. | Pass |
| Node reboot | 21 Dec 2026 | 06:10:25.078727 | 06:10:25.83 to 06:10:27.13 | 06:11:53.84 to 06:11:55.14 | `c677897c` at 06:09:55.010233Z | `c677897c` at 06:09:55.010233Z | 24 rows and SGD 58800 minor units before and after. 0 missing, 0 extra, 0 changed. | About 89 s (88.8 to 90.1 s) | 0 s | GAP before the healthy pair from 06:11:33 to 06:11:51. Other gaps were 06:09:58 to 06:10:12, 06:13:50 to 06:14:07, 06:15:42 to 06:15:57 and four more from 06:16:02 to 06:17:07. | Recovery passed. NFR-AVL-03 certificate check unverified |

- Probe gaps use DEV time. Detection and first healthy times use PROD UTC. The attached `660625-clock-offset.txt` gives the offset for each window (about +3 s). Whole-second probe timestamps add 0 to 1 s of uncertainty.
- The replacement event pod became Ready at 06:01:47Z, seen at 06:01:48.018112Z (5.7 s after failure start). PostgreSQL became Ready at 06:06:51Z, seen at 06:06:51.836271Z (3.5 s).
- Database RTO includes the 10 s events timeout. The database was Ready before the observer could complete a healthy pair.
- The last node failure puts recovery above 70.8 s. Recovery occurred in the gap before the healthy pair. The observed 88.8 to 90.1 s is an upper bound.
- The monitoring tunnel also dropped briefly between the pod and database drills. All 13 targets were back by 06:04:40 on DEV, before the database drill.
- After the reboot, the owner saw the monitoring tunnel reconnect by itself. All 13 PROD scrape targets were back by 06:12:50 on DEV. PROD alerts reached pending only. None fired in Prometheus.
- The HTTPS entry recovered. The probe skips certificate validation and PROD uses a self-signed certificate. The NFR-AVL-03 automatic certificate check remains unverified.

## Single-node replacement

The PROD owner tested complete node loss within the one-instance limit on 22 December. Recover the last verified business records and issue a ticket for a fresh booking.

| SRS requirement | Recovery criterion |
| --- | --- |
| PLT-MH6-02 | “Restore shall be proven into isolated DBs and verified: booking IDs, counts, sums, ticket↔payment agreement.” |
| PLT-MH6-03 | “Each is timed and its RTO/RPO recorded in the Recovery Test Report.” This includes “full rebuild + restore”. |
| PLT-MH6-04 | “A Recovery Plan shall document the step-by-step procedure for each failure class.” |
| NFR-REL-02 | “Full PROD rebuild plus restore, **RTO ≤ 60 min** *(proposal)*, measured from loss to a successful end-to-end probe.” |
| NFR-REL-03 | “**RPO ≤ 1 scheduled working day** (daily backup before stop). Measured as the newest verified recovered transaction.” |

### Before replacement

1. Obtain the PROD owner’s approval. The isolated restore with the PROD backup passed on 21 December (#660624). Confirm the tooling is merged before replacement. Reserve the five-hour ticket window inside the [drill alert hours](#drill-conditions-and-criteria). Agree a stop time clear of the export, backup and power schedules. Allow 60 minutes from replacement apply through verified service recovery. Confirm no release is in progress.
2. Before the replacement, run `run-rehearsal.ps1` from the project evidence folder `evidence/660626/` outside the repository. It runs `rehearse-in-vm.sh` in the DEV VM to rehearse the serving-store procedure in steps 2 through 9 of [Deploy, restore and book](#deploy-restore-and-book) on DEV with a DEV backup. Use `SEATLY_BACKUP_NAMESPACE=seatly-dev SEATLY_BACKUP_UPLOAD=0` as in the #660624 README. Use the DEV namespace in `k` throughout. Rehearse from writer suspension through comparison and resumption. Record the checksums, comparison and return to service on #660626. Defer PROD replacement if the rehearsal fails. Monday’s isolated restore on #660624 supplies the PLT-MH6-02 proof. The [DEV rehearsal](#rebuild-evidence-and-results) passed on 21 December.
3. Create the one-off Jenkins pipeline job `seatly-prod-redeploy` from `ops/recovery/prod-redeploy.Jenkinsfile`. No existing stage runs the SSM deploy alone. Record `RELEASE_TAG` and `SOURCE_BUILD`, the number of the `seatly-dev` build that released that tag. Run the job against the live node with those values and `MODE=dry-run` (the default). The dry run needs a running release. It makes one synthetic booking and changes no cluster object. The dry run passed on 21 December. Defer the replacement if the dry run fails. The `seatly-dev` job keeps its last 20 builds. Keep a private copy of the archived release files before replacement for step 1 of [Deploy, restore and book](#deploy-restore-and-book).
4. Start the DEV observer as in [Timing and probes](#timing-and-probes), using `/tmp/660626-rebuild.csv`. Check the clocks, tunnel and healthy baseline. Record just the five service names and running image digests. Match them to the archived promotion record of the released build, release component, tag and revision. Confirm those images are retained in ECR.
5. Confirm a booking, drain checkouts and pause new confirmations as in [Last durable booking](#last-durable-booking). Also stop the generator and let payments, ticket work and other writes finish before taking the backup. Save the baseline SQL output off-node, including the original latest ID, `confirmed_at`, sorted rows, counts and sums by currency. Keep customer writes paused through restore verification.
6. Start `seatly-backup.service` on the host. It runs `ops/recovery/backup.sh`. Wait for upload of the three database archives, roles, Redis data, manifest and final `SHA256SUMS`. On the isolated restore host, set `SEATLY_RESTORE_ROOT` to a short, canonical directory owned by the unprivileged operator with mode 0700. Use a separate reader for the dated `<backup-prefix>`. Run `ops/recovery/restore.sh` with `--s3 '<backup-prefix>' --target drill-rebuild-check --target-isolated --verify-only`. Use a fresh target under the private restore root. Require all six checksums and the manifest checks to pass. Match the manifest’s latest booking and totals to the baseline. Keep the checked download for the restore.
7. Confirm the remote Terraform state is available and protected. Confirm the dated raw export and its manifest are retained in private S3 and the Databricks Volume with matching checksums. Preserve both copies, the backup, ECR images and SSM Parameter Store values including the ticket signing key. Compare node identities privately before and after replacement. In evidence use only `<old-node>` and `<new-node>` and record whether the identity changed.

### Replace and bootstrap

1. On the day, use the assigned provisioning session from the repository root with the existing PROD backend and inputs. The launch template defines one encrypted 30 GiB gp3 root volume, deleted on termination. There is no separate data volume. The instance ignores launch-template and user-data drift. Confirm the approved template version already contains the required bootstrap and monitoring overlay. Leave bucket protections in place.
2. Plan the explicit replacement of `aws_instance.app` and review the saved plan privately. Stop on any command error. Require one instance destroyed **before** one is created (`-/+`), with no other resource changes. A targeted plan can include dependencies. Reject any other action or order.

   ```powershell
   terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-target=aws_instance.app' '-replace=aws_instance.app' '-out=terraform.tfstate.rebuild-plan'
   if ($LASTEXITCODE -ne 0) { throw 'Replacement plan failed.' }
   terraform -chdir=infra/terraform/prod show terraform.tfstate.rebuild-plan
   ```

3. After approval, record **failure start** in UTC immediately before applying this saved plan. The old node and its local data are gone before the new node comes up.

   ```powershell
   terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.rebuild-plan
   ```

4. Wait for cloud-init from `bootstrap/node.sh.tftpl`. It verifies the installer, enables pinned K3s, creates the PROD namespace and deployer permissions, syncs secrets from Parameter Store and installs the backup timer and PROD monitoring overlay. Reconnect through Session Manager. Record the single new node’s Ready time. Verify bootstrap completed and the required units are active.
5. Review a full follow-up plan with the owner. The targeted apply omits dependants. The CI user’s SSM policy still allows commands only on the old node. The power function, its policy and the instance alarm dimensions also refer to the old node. Stop on unrelated drift. Apply the reviewed follow-up plan before the Jenkins deploy or SSM will deny the command. Apply it before relying on alarms or scheduled shutdown. The deploy script finds the running node by its Name tag and refuses multiple running nodes. It uses the credential value only if lookup fails. Refresh the DEV tunnel and public probe address mappings privately. Renew the scrape access per the [runbook](06-runbook.md) and confirm monitoring targets as workloads return.

### Deploy, restore and book

1. **Deploy approved digests.** Run `seatly-prod-redeploy` with `MODE=deploy`. Set `RELEASE_TAG` and `SOURCE_BUILD` from the pre-failure record. The job checks out the tag, copies the release files archived by that build and checks all five image digests. Match all five to the pre-failure record. Type the recorded revision when prompted. The job runs `prod-deploy-ssm.sh` and builds nothing.

   The deploy smoke makes a synthetic booking on the fresh, initially empty stores after migrations and seeding. Step 4 discards that booking. The ticket requires a fresh checkout after restore in step 10. Require a successful deploy, Ready workloads and the recorded running digests. Keep customer traffic paused.

2. **Stop writers.** In a Bash session on the replacement node, define the namespace helper again. Stop on any error. Save the live replica counts in a private file before scaling anything.

   ```sh
   set -euo pipefail
   umask 077
   k() { sudo k3s kubectl -n seatly-prod "$@"; }
   work=$(mktemp -d)
   writers=(booking-service payment-service event-service booking-relay ticket-worker)
   k get deployment "${writers[@]}" -o custom-columns=NAME:.metadata.name,COUNT:.spec.replicas --no-headers > "$work/replicas"
   k patch cronjob expire-holds --type=merge -p '{"spec":{"suspend":true}}'
   ```

   Let any active expire-holds Job finish. Confirm no migration or seed Job is running. Run `k scale deployment "${writers[@]}" --replicas=0`. Check `k get pods` until all five Deployments’ pods have terminated. Keep the CronJob suspended through step 8.

3. **Transfer the verified set.** Copy the contents of `$SEATLY_RESTORE_ROOT/drill-rebuild-check/set` from the verification host over the approved private channel into a new `$work/set` directory on the replacement node. When the transfer prompts for the seven links, press Enter after the seventh pasted link. Restrict the directory to the owner. Compare the copied `SHA256SUMS` with the one retained on the verification host. Run `cd "$work/set"` and `sha256sum --check SHA256SUMS`. Wait for verification of all six checksum entries before restoring.

4. **Restore PostgreSQL.** Replay the password-free roles file as the init administrator. Capture diagnostics privately. Review every error before proceeding. Accept only duplicate-role errors for roles already created at initialization. The existing logins retain their init passwords.

   ```sh
   k exec -i postgres-0 -c postgres -- sh -c 'exec psql -X -U "$POSTGRES_USER" -d postgres' \
     < roles.sql > "$work/roles.log" 2>&1
   ```

   After review, restore each custom archive into its init-created database. Keep the archived ownership and grants. Each restore replaces the dumped objects in one transaction, including the tables containing the deploy-smoke rows.

   ```sh
   for db in events_db bookings_db payments_db; do
     k exec -i postgres-0 -c postgres -- sh -c \
       'exec pg_restore -U "$POSTGRES_USER" -d "$1" --clean --if-exists --single-transaction' \
       sh "$db" < "$db.dump"
   done
   ```

5. **Restore Redis.** Confirm `redis-0` mounts the Bound claim `data-redis-0` at `/data`. Create a one-off helper Pod using the Redis image from the StatefulSet. The helper inherits its security context and mounts only the existing data claim. It starts a shell utility instead of the serving process.

   ```sh
   k get statefulset redis -o json | python3 -c '
   import json, sys
   spec = json.load(sys.stdin)["spec"]["template"]["spec"]
   container = next(c for c in spec["containers"] if c["name"] == "redis")
   helper = {"name": "redis", "image": container["image"], "command": ["sleep", "7200"],
             "securityContext": container["securityContext"], "volumeMounts": [{"name": "data", "mountPath": "/data"}]}
   print(json.dumps({"apiVersion": "v1", "kind": "Pod", "metadata": {"generateName": "redis-restore-"},
       "spec": {"restartPolicy": "Never", "automountServiceAccountToken": False,
                "securityContext": spec["securityContext"], "containers": [helper],
                "volumes": [{"name": "data", "persistentVolumeClaim": {"claimName": "data-redis-0"}}]}}))
   ' > "$work/helper.json"
   k scale statefulset redis --replicas=0
   k wait --for=delete pod/redis-0 --timeout=180s
   helper=$(k create -f "$work/helper.json" -o name)
   k wait --for=condition=Ready "$helper" --timeout=180s
   k exec "$helper" -c redis -- find /data -mindepth 1 -depth -delete
   k exec -i "$helper" -c redis -- sh -ec '
     stage=$(mktemp -d /data/.restore.XXXXXX)
     tar -C "$stage" -xf -
     for entry in "$stage"/* "$stage"/.[!.]* "$stage"/..?*; do
       [ -e "$entry" ] || continue
       mv "$entry" /data/
     done
     rmdir "$stage"
   ' < redis-data.tar
   ```

6. **Check the AOF or convert the RDB.** The serving config sets `appendonly yes`. For a multipart AOF, require a nonempty `/data/appendonlydir/appendonly.aof.manifest` and run `k exec "$helper" -c redis -- redis-check-aof /data/appendonlydir/appendonly.aof.manifest`. Stop on an incomplete or invalid AOF. For a `dump.rdb`-only backup, first convert the restored snapshot inside the helper. Run the following against its private socket:

   ```sh
   k exec "$helper" -c redis -- sh -ec '
     cd /data
     test ! -e appendonlydir && test -s dump.rdb || exit 1
     sock=/data/restore.sock
     redis-server --dir /data --port 0 --unixsocket "$sock" --appendonly no --save "" --daemonize yes --pidfile /data/restore.pid
     test "$(redis-cli -s "$sock" CONFIG SET appendonly yes)" = OK
     redis-cli -s "$sock" INFO persistence
   '
   ```

   Poll `k exec "$helper" -c redis -- redis-cli -s /data/restore.sock INFO persistence`. Require `aof_enabled:1`, no rewrite scheduled or in progress and `aof_last_bgrewrite_status:ok`. Run `k exec "$helper" -c redis -- redis-cli -s /data/restore.sock SHUTDOWN NOSAVE`. Check the generated manifest with `k exec "$helper" -c redis -- redis-check-aof /data/appendonlydir/appendonly.aof.manifest`.
7. **Delete the helper and start Redis.** After the AOF check passes, run `k delete "$helper" --wait=true` for the helper created in step 5. Run `k scale statefulset redis --replicas=1` and `k rollout status statefulset/redis`. Confirm `redis-0` is Ready on the same claim. Check its startup log for a successful AOF load. Stop on truncation or load errors.
8. **Compare and record the watermark and RPO.** On the serving `bookings_db`, repeat [Last durable booking](#last-durable-booking) with failure start as the cutoff. Compare the sorted rows, confirmed counts and minor-unit sums per currency with the saved baseline. Run the booking summary SELECT from `ops/recovery/backup.sh` on the same database. Match all five fields to `manifest.txt`: `bookings_total`, `bookings_confirmed`, `confirmed_amount_minor`, `latest_confirmed_booking_id` and `latest_confirmed_at`. The #660624 `verify-restore.sql` uses session-local tables prepared by the isolated restore script. Record the recovered latest ID and confirmation UTC as the **recovered watermark**. List any differences and calculate RPO. Keep writers stopped on a mismatch. Record restore finished UTC when the comparison passes. Record the first healthy browse pair and any probe gap by the shared timing rules.

9. **Resume writers after step 8 passes.** Restore the saved counts and wait for readiness. Then unsuspend the CronJob. Keep customer traffic paused for the controlled checkout.

   ```sh
   while read -r name count; do
     k scale "deployment/$name" --replicas="$count"
   done < "$work/replicas"
   for name in "${writers[@]}"; do k rollout status "deployment/$name"; done
   k patch cronjob expire-holds --type=merge -p '{"spec":{"suspend":false}}'
   ```

10. **Run a fresh checkout and record RTO.** Allow one synthetic checkout on the restored service. Hold a seat, pay, confirm the booking and verify its issued ticket. Record completion UTC and the new booking ID beside the original latest ID. In Elapsed RTO, label both intervals from failure start. Record the browse RTO at the first healthy pair as defined above. Record the full rebuild RTO at the first successful post-restore checkout through ticket. Evaluate the proposed 60-minute target against the latter. The owner resumes normal traffic after the comparison, ticket and monitoring checks pass.

### Stop and fallback

Defer before apply if any preservation, deployment or restore precondition fails. After apply, stop at the agreed stop time or on failed bootstrap, deploy, restore, record comparison or checkout. Keep customer writes paused. Record the failed step, times, probe bounds and last known good data. Hand the single replacement node, backup and diagnostic evidence to the PROD owner. Preserve the checked set, serving-store diagnostics and both raw copies for an authorised retry. Mark a missed target or data mismatch as failed and missing evidence as incomplete. Record subsequent recovery separately.

### Rebuild evidence and results

The PROD rebuild set on #660626 uses prefix `660626-rebuild`: `-result.txt` (timeline, results and deviations), `-2.csv` and `-2-summary.txt` (release probe across the failure), `-3.csv` and `-3-summary.txt` (release probe after restart on the new node), `-excerpt.csv` (failure start and first rows after restart), `-blackbox.txt` (recovery bounds), `-deploy-console.txt` (Jenkins deploy with matching digests) and `-monitoring.txt` (pods, monitoring refresh and scrape targets). `660626-backup-source-20261222T033113Z.txt` holds the redacted checksum check and `660626-plan-check.txt` the read-only plan check. Keep plans, connection details and backup contents off the ticket.

**DEV rehearsal (#660626).** The serving-store restore passed on the second run on 21 December 2026. Both runs used DEV with a DEV backup. All times are UTC.

| Check | Result |
| --- | --- |
| Backup | The backup ran from 09:53:00 to 09:53:06 (6 seconds). All checksums in the copied set passed. |
| Restore | The extra booking made after backup was gone after restore, as expected. Role replay reported only “already exists” for 5 roles. |
| Records | Before and after restore, all counts matched at 44 confirmed bookings, 46 payments and 44 tickets. The confirmed total also matched. |
| Timing | Writers stopped at 09:53:30. Records matched by 09:54:25 (55 seconds). A fresh booking with its ticket passed by 09:54:55 (85 seconds). |
| First run | The restore and record comparison passed in 49 seconds. The new booking was confirmed with a ticket. The final check failed because the script overwrote its baseline count. The script was corrected before the second run. |
| PROD redeploy dry run | `seatly-prod-redeploy` passed at 10:20:31 UTC. The archived revision from build 60 matched `v1.0.10` at `afbb103`. All five digests matched. |
| Scope | The DEV rehearsal covered steps 2 to 9 only. The PROD job passed its dry run. The real PROD deploy from the job, the node rebuild and the 60-minute target were proven on 22 December 2026 (see the results below). |

**PROD rebuild (#660626).** Run on 22 December 2026. All times are UTC.

| Date | Failure start (UTC) | Node ready (UTC) | Service healthy (UTC) | Restore finished (UTC) | First fresh booking (UTC) | Elapsed RTO | Original latest booking ID | Recovered watermark | New booking ID | RPO | Record comparison | Result |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 22 Dec 2026 | 03:40:11 | 03:41:46 | 03:54:11 (first healthy browse pair) | 04:03:41 | 04:04:57 | Browse 14 min 0 s; full rebuild 24 min 46 s | `0d2abf45` (21 Dec 10:20:32) | `0d2abf45` (21 Dec 10:20:32) | `7cb29186` with ticket | 0 | Matched: 25 confirmed bookings, 25 payments, 25 tickets, SGD 612.00 confirmed; records hash matched | Passed (60-minute target met) |

### Corrective actions

| Finding | Action | Owner | Status |
| --- | --- | --- | --- |
| The release probe reads the PROD address once at start, so after the node replacement it kept probing the old address from 03:40:19. | Restart the probe after `prod-tunnel.sh` updates the address. Recovery bounds were taken from Blackbox for this run. | PROD owner | Worked around on 22 Dec 2026; probe restarted at 04:28:02 with 0 failures |
| The restore stopped at the link prompt after the seventh link until Enter was pressed. | Press Enter after the last link; the restore was re-run at 04:01:51 and passed. Add the prompt to the restore checklist. | PROD owner | Worked around on 22 Dec 2026 |
| The new node issued a new scrape token, so DEV Prometheus could not scrape PROD until it was refreshed. | Copy the new token and cluster CA to DEV and re-run the monitoring provision step. All PROD targets were up afterwards. | PROD owner | Done on 22 Dec 2026 |
