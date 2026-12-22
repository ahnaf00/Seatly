# Option 2 daily booking export

Released `v1.0-final` / `v1.0.11` uses manual export. The local `feature/option2-auto-export` branch provides code to send eligible weekday booking changes to reporting before shutdown. It is unreleased and unapplied to AWS. No PROD build or test has taken place. A DEV deployment and end-to-end run are unconfirmed.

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
3. Apply the prepared DEV overlay. With an eligible synthetic booking older than five minutes, create a one-off Job from `cronjob/scheduled-export` in `seatly-dev`. Check for a dated journal at `extracted` and an unchanged watermark.
4. With approved DEV destinations and credentials, run the host runner as the spool owner with `ASSUME_ROLE_ARN` explicitly empty. Check both remote checksums, the committed upper watermark, `run_started` and one successful reporting run for the batch. Invoke the runner again and check that no second run appears.

## Future release

Owner steps apply only to an approved revision after Thu 24 Dec 2026 at 17:00 Dhaka. The normal PROD overlay excludes the optional export resources.

1. Add the private export password, preserve existing secret values and versions, then review and apply the scoped infrastructure plan. Stop for unrelated changes or node replacement.
2. Build and publish the approved Linux amd64 exporter. Pin its verified digest and full source revision in a private copy of the optional PROD overlay. Render it and confirm the CronJob is suspended.
3. Update and run secrets sync on the existing node. Check the Secret, database grants and connectivity from both host and pod. Install the host units and dependencies, fill the private configuration and prepare the spool. Apply the prepared optional overlay with the host timer disabled.
4. Test a one-off extraction and service dispatch with an approved eligible booking. Verify both copies, the watermark and the successful reporting run. Then unsuspend the CronJob and enable the timer. Check both next fire times. See the [full owner procedure](../infra/terraform/prod/README.md#option-2-branch-only-not-applied).

## Rollback and limits

Suspend the CronJob and disable the timer with `sudo bash ops/node/install-export.sh disable`. Let active work finish. Preserve the spool, journal and watermark and reconcile any owed run before resuming manual export. The owner procedure lists the optional resources to retire and the order for restoring secrets sync.

The generator has no schedule. A PROD day with no eligible changes since the watermark produces no batch files and triggers no new reporting run for that window. A batch awaiting watermark commit blocks later extracts. The spool is node-local. Preserve pending batches before replacing the node. The host timer does not catch up a missed fire while the node was off.
