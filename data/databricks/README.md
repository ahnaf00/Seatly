# Databricks reporting

**Purpose:** Publish daily event sales after five data quality checks pass.

**Owns:** Bronze, Silver, and Gold tables, quality checks, and the sales dashboard.

**Talks to:** Reads uploaded batches from the Unity Catalog Volume and publishes to the AI/BI dashboard.

**Tech:** Databricks Free Edition, Asset Bundles, and Delta tables (CLI version TBD).

**Status:** Week 1 smoke path. Reporting tables and the dashboard follow in D13-01 and later tasks.

**Requirements:** PLT-MH8-04 through PLT-MH8-07.

Use a Databricks Free Edition workspace and the current Databricks CLI. In Catalog Explorer, create or select the private managed Volume `workspace.seatly.raw` and ensure the Files API token and the job's run identity have the required Volume permissions. The Files API creates the `orders/date=YYYY-MM-DD` directories. Create the Files API token by hand and store it in the [SSM SecureString](../../infra/terraform/prod/). For the CLI use a separate OAuth sign-in for the same workspace.

```powershell
$workspace = Read-Host 'Databricks workspace HTTPS origin'
databricks auth login $workspace --profile seatly-smoke
Push-Location data/databricks
databricks bundle validate --profile seatly-smoke
Pop-Location
```

The [Windows smoke runner](../export/#run-the-approved-cloud-smoke-test) deploys `seatly_w1_smoke` and supplies the Dhaka business date and batch UUID. One serverless notebook verifies the CSV hash, row count, confirmed count and confirmed amount against the manifest. To test its validation logic locally, run `python -m pytest -q data/databricks/tests` from the repository root.
