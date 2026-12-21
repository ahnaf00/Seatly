# Databricks notebook source
import csv
import hashlib
import io
import json
import re
from datetime import date, datetime, timezone
from pathlib import Path
from uuid import UUID


def verify_batch(volume_root, business_date, batch_id):
    if not re.fullmatch(r"/Volumes/(?:[\w-]+/){3}orders", volume_root, flags=re.ASCII):
        raise ValueError("Use a private Unity Catalog Volume orders path")
    if date.fromisoformat(business_date).isoformat() != business_date or str(UUID(batch_id)) != batch_id:
        raise ValueError("Use a YYYY-MM-DD business date and canonical batch UUID")
    directory = Path(volume_root) / f"date={business_date}"
    manifest = json.loads((directory / f"{batch_id}.manifest.json").read_bytes())
    if (manifest["schema_version"], manifest["business_date"], manifest["batch_id"]) != (1, business_date, batch_id):
        raise ValueError("Manifest schema, date or batch ID does not match the requested batch")
    contents = (directory / f"{batch_id}.csv").read_bytes()
    digest = hashlib.sha256(contents).hexdigest()
    if digest != manifest["sha256"]:
        raise ValueError("CSV SHA-256 does not match the manifest")

    reader = csv.DictReader(io.StringIO(contents.decode("utf-8"), newline=""))
    if reader.fieldnames != manifest["columns"]:
        raise ValueError("CSV columns do not match the manifest")
    rows = confirmed = amount = 0
    for row in reader:
        rows += 1
        if row["status"] == "CONFIRMED":
            confirmed += 1
            amount += int(row["amount_minor"])
    expected = manifest["row_count"], manifest["confirmed_count"], manifest["confirmed_amount_minor"]
    if rows == 0 or (rows, confirmed, amount) != expected:
        raise ValueError(f"Control totals differ: actual {(rows, confirmed, amount)}, expected {expected}")
    return {
        "business_date": business_date, "batch_id": batch_id,
        "rows": rows, "confirmed_count": confirmed, "confirmed_amount_minor": amount,
        "sha256": digest, "status": "SUCCESS",
    }


if "dbutils" in globals():
    volume_root = dbutils.widgets.get("volume_root")
    business_date = dbutils.widgets.get("business_date")
    batch_id = dbutils.widgets.get("batch_id")
    started_at = datetime.now(timezone.utc)
    try:
        result = verify_batch(volume_root, business_date, batch_id)
    except Exception as exc:
        import reporting

        reporting.fail_run(spark, None, business_date, batch_id, dbutils.widgets.get("job_run_id"),
                           started_at, [], "verify_batch", exc)
    dbutils.notebook.exit(json.dumps({
        "run_id": int(dbutils.widgets.get("job_run_id")),
        "result": result,
    }))
