# Option 2 daily booking export

Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. The [first automatic run](#prod-automatic-run-23-dec-2026) succeeded. See the [release record](09-release-declaration.md#v1012-release-automatic-export).

## Schedule and handoff

All times are Monday to Friday in Asia/Dhaka.

| Time | Component | Action |
| --- | --- | --- |
| 16:30 | `scheduled-export` CronJob | Read a consistent snapshot as `export_ro` from the committed `(updated_at, id)` watermark up to the five-minute cutoff. Publish the CSV, manifest and `extracted` journal together under `/var/lib/seatly-export/spool/YYYY-MM-DD/`. The pod needs no AWS credentials. |
| 16:50 | `seatly-export.timer` | Start `seatly-export.service`. The host locks the spool, assumes the export role in PROD and reads the workspace token from SSM. It verifies the same CSV and manifest in raw S3 and the private Volume via the Files API. |
| 17:30 | Backup | The existing host backup is due. |
| 18:00 | Power schedule | The node is due to stop. Check that export and backup have finished. |

After verification the host records `uploaded_verified`, then `run_owed`. It commits the watermark before recording `watermark_committed` and submitting run-now with the business date and batch ID. A retry uses the same batch ID as the idempotency token. The final state `run_started` means the job acknowledged submission. Check job history for completion.

This split implements the export part of PLT-MH7-07 (cloud credentials on the host), PLT-MH8-01 (incremental extract and verified watermark), PLT-MH8-03 (identical Files API copy) and the post-upload run in PLT-MH8-06. See the [CronJob](../deploy/kubernetes/components/scheduled-export/scheduled-export.yaml), [journal transitions](../data/export/dispatch.py) and [host dispatcher](../data/export/host_dispatch.py).

## DEV test

1. From `data/export` with its requirements installed, run `python -m pytest tests/test_scheduled_extract.py tests/test_dispatch.py tests/test_host_dispatch.py -q` for offline extraction, retry and dispatch tests. For the database tests, prepare the dedicated fixture in the [export README](../data/export/README.md#test-the-exporter).
2. Build the exporter from `data/export` for the DEV overlay's image reference. After booking migrations grant the restricted `export_ro` login access. Provide the `seatly-export` Secret key `EXPORT_DB_PASSWORD` and ConfigMap key `SOURCE_GIT_COMMIT` (full image source revision). Create the spool as 10001:10001, mode 0700. Prepare the host runner and its private settings per the [node instructions](../ops/node/README.md#option-2-host-export-owner-install). Keep the timer disabled.
   Set the host's `EXPORT_DB_HOST` to the `postgres` Service address. If the DEV volume predates the init script, create `export_ro` manually with the grants in [04-export-ro.sh](../deploy/kubernetes/base/config/postgres-init/04-export-ro.sh).
3. Apply the prepared DEV overlay. With an eligible synthetic booking older than five minutes, create a one-off Job from `cronjob/scheduled-export` in `seatly-dev`. Check for a dated journal at `extracted` and an unchanged watermark.
4. With approved DEV destinations and credentials, run the host runner as the spool owner with `ASSUME_ROLE_ARN` explicitly empty. Check both remote checksums, the committed upper watermark, `run_started` and one successful reporting run for the batch. Invoke the runner again and check that no second run appears.

## DEV result (22 Dec 2026)

- The DEV volume predated the init script and had no `export_ro` login. The owner created it with a private password and granted `CONNECT` on `bookings_db`, `USAGE` on schema `public`, `SELECT` on `bookings` and `SELECT/INSERT/UPDATE` on `export_watermarks`. The owner skipped `REVOKE TEMPORARY` in DEV.
- In `seatly-dev`, the `seatly-export` Secret held `EXPORT_DB_PASSWORD`. The `seatly-export` ConfigMap set `SOURCE_GIT_COMMIT` to `62ff35b2d9f5672484ee698265f4a441163f2301`. The owner created `/var/lib/seatly-export/spool` as 10001:10001, mode 0700.
- The owner built the exporter from `data/export` and pushed tag `option2-step1` to the DEV registry. The image digest was `sha256:201ab06c8ab28cecae2dd833158d1a863023f8889fa437544114309be365fc25`.
- The server dry run listed only the `scheduled-export` CronJob and the `exporter-egress` and `exporter-to-postgres` NetworkPolicies. The owner applied those three resources from the rendered DEV overlay, then suspended the CronJob.
- A one-off Job from `cronjob/scheduled-export` completed and logged `extracted`. The spool held `<batch>.csv`, `<batch>.manifest.json` and `journal.json` under `2026-12-22/`. The journal contained `{"state": "extracted"}`. Directories had mode 0700 and owner 10001. Extraction does not commit the watermark. `export_watermarks` had no row after the Job.
- The VM host reached PostgreSQL on TCP 5432 through both the pod IP and the `postgres` Service ClusterIP. All six Deployments stayed Running with no new restarts.
- The owner skipped the host runner and its 16:50 timer because DEV data would enter the dashboard's raw bucket and reporting tables before the freeze. The DEV test covered extraction only.
- DEV retained the suspended CronJob, both NetworkPolicies, the Secret, the ConfigMap, the `export_ro` login and one test batch in the spool.
- `00bca3d` set `suspend: true` in the export component and added `scheduled-export`, `exporter-egress` and `exporter-to-postgres` to the Jenkins DEV Role get/patch lists. The Role was applied in DEV. A server dry run of the DEV deploy as Jenkins passed. The live DEV CronJob stays suspended.

## PROD result (22 Dec 2026)

- PROD EC2 was started manually after 18:00 Dhaka. The Option 2 Terraform apply added 3 resources and changed 3. PROD now expects 12 SecureStrings.
- The exporter image was built and pushed with tag `opt2-a14379b0f821` and digest `sha256:aa72bc4eb1a261765c7f86787140cc586ced15e5d30ce8b78d83d4449e8de136`.
- 17 branch files were staged on the node. The previous secrets sync script was backed up. The updated script synced 8 Secrets, including `seatly-export`. The new PostgreSQL login `export_ro` could read all 27 bookings. The watermark table was empty.
- `ops/node/install-export.sh` installed the host service for `seatly-export` (UID 10001). The Python venv used pinned packages installed with pip from PyPI in place of the wheelhouse. The service user owned `/var/lib/seatly-export/spool`, mode 0700. The timer stayed disabled during the test.
- `/etc/seatly/export.env` was owned by `root:root`, mode 0600, with all 12 keys filled. Database login and export role assumption passed. The Databricks job `seatly_w1_smoke` and the raw Volume path both returned HTTP 200. No settings values were printed.
- The optional overlay applied the ConfigMap, the suspended `scheduled-export` CronJob (`30 16 * * 1-5`, `Asia/Dhaka`) and the `exporter-egress` and `exporter-to-postgres` NetworkPolicies.
- A one-off Job from the CronJob logged `extracted`. Its pod completed with 0 restarts. The 2026-12-22 batch contained 27 rows, matching the confirmed count of 27.
- A manual start of `seatly-export.service` returned `Result=success` and exit status 0. The journal reached `run_started` and the watermark table held 1 row. The Databricks run for 2026-12-22 was RUNNING at 13:31:55 UTC and reached TERMINATED SUCCESS at 13:32:26 UTC (19:32 Dhaka).

## PROD schedule activation

- On 22 Dec evening, with owner approval, the CronJob was patched to `suspend=false` and `seatly-export.timer` was enabled and started.
- The staged manifest still sets `suspend: true`. Re-applying it suspends extraction. Restore the active schedule with `kubectl -n seatly-prod patch cronjob scheduled-export --type=merge -p '{"spec":{"suspend":false}}'`.
- The 900-second starting deadline had expired for the missed 16:30 extraction. Enabling the timer did not trigger dispatch because `Persistent=false`. The first automatic run is due Wed 23 Dec 2026 at 16:30 Dhaka, with host dispatch at 16:50. A same-day extraction retry reports `already_extracted`.

## PROD automatic run (23 Dec 2026)

- At 16:30 Dhaka (10:30 UTC), the `scheduled-export` CronJob created Job `scheduled-export-29967030`. It completed 1/1 in 7s. The batch for business date `2026-12-23` had 6 rows, all 6 confirmed.
- At 16:50 Dhaka, `seatly-export.timer` started `seatly-export.service`. It finished at 16:50:08 Dhaka (10:50:08 UTC) with `Result=success` and exit status 0. The journal at `/var/lib/seatly-export/spool/2026-12-23/journal.json` shows `run_started`.
- `seatly_w1_smoke` started at 16:50 Dhaka and succeeded in 59s. Databricks shows the trigger as manual because the node submitted the run through the API. Nobody pressed **Run now**.
- No manual action was taken. The export needs no `v1.0.13` fix in the Thu 24 Dec fallback window.

## Release

Before the planned merge, `main` and `origin/main` were at `ec96463` (docs only). Until the next PROD release, the application stays at `v1.0.11` (`10d0216`). The AWS apply, image push, host install, optional overlay and one-off test passed on 22 Dec. The standard PROD overlay still excludes the export resources. See the [PROD procedure](../infra/terraform/prod/README.md#option-2-on-prod).

1. On Tue 22 Dec, commit the docs, merge Option 2 into `main` with an explicit merge commit, tag it `v1.0.12` and stop PROD. At 09:10 Dhaka on Wed 23 Dec, with PROD and DEV up, push `main` and `v1.0.12` atomically. Jenkins polls `main` and runs DEV. The PROD decision must follow a DEV pass before 14:30 Dhaka. A normal deploy keeps the live export objects. `prod-apply.sh` deletes only the four named migration and seed Jobs. After a successful release, move and push `v1.0-final` to the `v1.0.12` commit. Record the build, commit, deploy time and digests in a docs-only update to the [release declaration](09-release-declaration.md#v1012-release-automatic-export).
2. After 16:55 Dhaka on Wed 23 Dec, check the dated journal and watermark. For `run_started`, confirm the reporting run succeeded. If no bookings were eligible, record an empty day. Record the outcome in the release declaration.
3. If the release or automatic run fails, use Thu 24 Dec from 09:10 up to but excluding 14:30 Dhaka for a `v1.0.13` fix. If a fix cannot be released in that window, follow [Rollback and limits](#rollback-and-limits) before the 17:00 Dhaka freeze.

## Rollback and limits

Suspend extraction with `kubectl -n seatly-prod patch cronjob scheduled-export --type=merge -p '{"spec":{"suspend":true}}'` and disable the host timer with `sudo bash ops/node/install-export.sh disable`. The released `v1.0.11` manual export remains available. Let active work finish. Preserve the spool, journal and watermark and reconcile any owed run before resuming manual export. The owner procedure lists the optional resources to retire and the order for restoring secrets sync.

The generator has no schedule. A PROD day with no eligible changes since the watermark produces no batch files and triggers no new reporting run for that window. A batch awaiting watermark commit blocks later extracts. The spool is node-local. Preserve pending batches before replacing the node. The host timer does not catch up a missed fire while the node was off.
