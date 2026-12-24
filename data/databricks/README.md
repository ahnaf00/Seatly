# Databricks reporting

**Purpose:** Publish daily event sales after five data quality checks pass.

**Owns:** Bronze, Silver, and Gold tables, quality checks, and the sales dashboard.

**Talks to:** Reads uploaded batches from the Unity Catalog Volume and publishes to the sales dashboard.

**Tech:** Databricks Free Edition, Asset Bundles, the Databricks CLI and Delta tables.

**Status:** The host submits the reporting job through the API after upload. Five checks gate publication to Gold and the dashboard.

**Requirements:** PLT-MH8-04 through PLT-MH8-07.

Use a Databricks Free Edition workspace and the current Databricks CLI. In Catalog Explorer, create or select the private managed Volume `workspace.seatly.raw` and ensure the Files API token and the job's run identity have the required Volume permissions. The Files API creates the `orders/date=YYYY-MM-DD` directories. Create the Files API token by hand and store it in the [SSM SecureString](../../infra/terraform/prod/). For the CLI use a separate OAuth sign-in for the same workspace.

```powershell
$workspace = Read-Host 'Databricks workspace HTTPS origin'
$env:BUNDLE_VAR_failure_recipient = Read-Host 'Reporting failure email recipient'
databricks auth login $workspace --profile seatly-smoke
Push-Location data/databricks
databricks bundle validate --profile seatly-smoke
Pop-Location
```

The [Windows smoke runner](../export/#run-the-approved-cloud-smoke-test) deploys `seatly_w1_smoke` and supplies the Dhaka business date and batch UUID. Set `BUNDLE_VAR_failure_recipient` to the email of a workspace user in that shell before validation, deployment or a bundle run. One serverless notebook verifies the CSV hash, row count, confirmed count and confirmed amount against the manifest. To test its validation logic locally, run `python -m pytest -q data/databricks/tests` from the repository root.

## Staged reporting (#660620)

The `build_report` task runs after `verify_batch` succeeds in the same job.

- `workspace.seatly.bronze_bookings` holds raw booking rows with their source file, batch and run details.
- `workspace.seatly.silver_bookings` holds the latest typed record for each booking.
- `workspace.seatly.gold_daily_event_sales` holds confirmed booking counts and sales amounts by date, event and currency.
- `workspace.seatly.report_runs` holds each report run's status, check results, failure details and publication totals.

Silver and Gold hold no customer name, email or phone.

Before publication, `not_empty` checks for booking rows, `no_duplicates` checks booking uniqueness,
`required_fields` validates required fields and `values_make_sense` checks booking values.
`totals_match` compares Bronze and Silver with the manifest's `row_count`, `confirmed_count`
and `confirmed_amount_minor`, and verifies the two confirmed totals against the proposed Gold rows.
A failed check leaves Gold unchanged. A failure in either `verify_batch` or `build_report` writes a `FAILED` row to `report_runs`.
`send_failure_details` emails the day, step and reason through the SQL alert, and `report_published` keeps the run Failed.

Gold uses the Dhaka (UTC+6) date of `confirmed_at`. Publication replaces all affected dates in one step.

From the repository root, run `python -m pytest data/databricks/tests`.

The bundle defines **Seatly daily sales** in `daily-sales.lvdash.json`. Its business date filter
selects the Dhaka sales date, and its only data source is `workspace.seatly.gold_daily_event_sales`.
The dashboard runs on one 2X-Small serverless SQL warehouse. The `warehouse_id` variable looks up
`Serverless Starter Warehouse` by name. If the warehouse has another name, use `--var warehouse_id=<id>`.
The bundle sets `embed_credentials: false`. Only the deploying owner has access unless sharing is granted by hand.
