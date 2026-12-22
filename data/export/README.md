# Booking export

**Purpose:** Deliver the same incremental booking batch to raw S3 storage and a private Unity Catalog Volume.

**Owns:** Export watermark, batch manifest, and raw booking files.

**Talks to:** Reads the booking database and sends the batch to S3 and the private Volume through the Files API.

**Tech:** Python 3.12, PostgreSQL 16, Amazon S3 and the Databricks Files API.

**Status:** Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. See the [release record](../../docs/09-release-declaration.md#v1012-release-automatic-export).

**Requirements:** DR-DATA-01, PLT-MH8-01 through PLT-MH8-03, PLT-MH7-07.

## Local database setup

Set `EXPORT_DB_PASSWORD` in the ignored root `.env` to a securely generated, unquoted 64-character hex value. Start the local stack and migrate the booking database. PostgreSQL initialization creates the role on a fresh volume. On both fresh and existing volumes, run the initializer after booking migrations so it can apply grants to the new tables. The initializer uses `psql` inside the PostgreSQL container.

```powershell
docker compose up -d --build --wait
docker compose exec -T booking-service php artisan migrate --force
docker compose exec -T postgres sh /docker-entrypoint-initdb.d/04-export-ro.sh
```

Use the usual booking journey with a synthetic customer, then wait at least five minutes after its last update. To extract locally from the repository root without Python on Windows, set the Git revision and make the mounted spool directory writable by the booking-export image's UID 10001.

```powershell
$env:SOURCE_GIT_COMMIT = git rev-parse HEAD
New-Item -ItemType Directory -Path data/out -Force | Out-Null
docker compose --profile data run --build --rm booking-export
```

The extractor reads one repeatable-read snapshot and leaves the watermark unchanged. An empty window produces no files. The manifest is written last and identifies the upper `(updated_at, id)` pair, the Dhaka date, and count and amount controls. Raw CSVs can contain synthetic names and emails. Keep `data/out/` private and use synthetic booking details. Both remote copies and their manifest are checksum-verified before a compare-and-set advances the watermark. If an overlapping batch conflicts, extract from the new committed position.

## Test the exporter

Use a clean `bookings_test` database. If the application test suite rebuilds its schema, run the grants step again. Enter the booking app's existing test database password when prompted for the fixture. The fixture uses that identity to seed and remove its own test rows.

```powershell
docker compose exec -T -e DB_DATABASE=bookings_test booking-service php artisan migrate --force
docker compose exec -T postgres sh /docker-entrypoint-initdb.d/04-export-ro.sh
$env:EXPORT_TEST_FIXTURE_PASSWORD = [Net.NetworkCredential]::new('', (Read-Host 'Booking test fixture DB password' -AsSecureString)).Password
try {
    docker compose --profile data run --build --rm -T -e EXPORT_TEST_FIXTURE_PASSWORD booking-export python -m pytest -q
} finally {
    Remove-Item Env:EXPORT_TEST_FIXTURE_PASSWORD -ErrorAction SilentlyContinue
}
```

Set and forward `EXPORT_TEST_FIXTURE_USER` if the fixture owner is different from `bookings_app`.

## Run the approved cloud smoke test

Finish the [AWS data prerequisites and denied-action test](../../infra/terraform/prod/) and [Databricks workspace setup](../databricks/) first. Use the same workspace origin and Databricks CLI profile for every step.

```powershell
python -m venv data/export/.venv
$python = (Resolve-Path data/export/.venv/Scripts/python.exe).Path
& $python -m pip install -r data/export/requirements.txt
$workspace = Read-Host 'Databricks workspace HTTPS origin'
# After approval for upload, deployment and job execution
.\data\export\run-w1-smoke.ps1 -AwsProfile seatly-export -DatabricksProfile seatly-smoke -DatabricksHost $workspace -Python $python
```

The host script writes `data/out/evidence/<business-date>-<batch-id>.md` on success. If a run stops after export, rerun with `-Manifest data/out/<batch-id>.manifest.json` once the reported blocker is cleared. It verifies the same immutable keys again. The `*.pending-job.json` file records the verified handoff while the job is outstanding. Provide `-VolumeRoot` to use a different configured catalog, schema or volume. Provide `EXPORT_DB_NAME` and `EXPORT_DB_PORT` in the host environment if the database differs from `bookings_db` on port 5432.

## Option 2 automatic export

The DEV overlay defines `scheduled-export` with a weekday schedule of 16:30 Asia/Dhaka. The DEV CronJob stays suspended. For a nonempty extract, the Job publishes one directory per Dhaka business date under `EXPORT_SPOOL_DIR` (default `/var/lib/seatly-export/spool`). Consumers open only `YYYY-MM-DD/` directories. Each contains `<batch_id>.csv`, `<batch_id>.manifest.json` and `journal.json`. Hidden staging directories are private and safe to ignore after a crash. An empty extract publishes nothing. An earlier batch awaiting a watermark commit blocks a new extract to avoid overlapping windows.

At 16:50 Asia/Dhaka the weekday host timer verifies both remote copies and their manifests, records `uploaded_verified` and `run_owed`, then commits the watermark. From `watermark_committed` it submits run-now to the deployed `seatly_w1_smoke` job with `business_date` and `batch_id`. The batch ID is also the idempotency token. If the reply is lost, the run remains owed at this checkpoint and a retry only resubmits run-now. Acknowledgement records `run_started`. Empty batches never submit a job.

Before DEV use, provision the `export_ro` login and grants, the `seatly-export` Secret key `EXPORT_DB_PASSWORD`, and the `seatly-export` ConfigMap key `SOURCE_GIT_COMMIT` with the full exporter source revision. Make the image referenced by the CronJob available on the DEV node. Pre-create the shared host spool with mode 0700 and owner 10001:10001 for both extraction and dispatch. For owner installation on an existing node and DEV operation with an explicitly empty `ASSUME_ROLE_ARN` and current credentials, follow the [host export instructions](../../ops/node/README.md#option-2-host-export-owner-install).

With the exporter requirements installed, run the offline tests from `data/export` using `python -m pytest tests/test_scheduled_extract.py tests/test_dispatch.py tests/test_host_dispatch.py -q`. The existing PostgreSQL integration tests also need the dedicated test fixture described above.
