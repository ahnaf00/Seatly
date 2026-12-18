# Databricks notebook source
import json

import reporting


if "dbutils" in globals():
    volume_root = dbutils.widgets.get("volume_root")
    business_date = dbutils.widgets.get("business_date")
    batch_id = dbutils.widgets.get("batch_id")
    job_run_id = dbutils.widgets.get("job_run_id")
    record = reporting.run_report(spark, volume_root, business_date, batch_id, job_run_id)
    dbutils.notebook.exit(json.dumps({
        "run_id": int(job_run_id),
        "result": {
            "status": record["status"],
            "business_date": record["business_date"],
            "batch_id": record["batch_id"],
            "publication": record["publication"],
            "published_totals": json.loads(record["published_totals"]),
        },
    }, sort_keys=True))
