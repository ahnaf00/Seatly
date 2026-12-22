"""Consume published date directories under the host spool lock."""
import os
import re
from pathlib import Path

import boto3
import requests

import upload
from batch import batch_names
from commit_watermark import commit_watermark
from dispatch import dispatch


def process_spool(spool, aws, config):
    workspace = upload.workspace_url(config["DATABRICKS_HOST"])
    parameter = config["TOKEN_PARAMETER"]

    def verify(manifest, directory):
        day, batch = batch_names(manifest)
        if day != directory.name:
            raise ValueError("Manifest date does not match directory")
        upload.verify_upload(directory / f"{batch}.manifest.json", manifest, aws, workspace,
                             config["VOLUME_ROOT"], config["RAW_BUCKET"], parameter)

    def start_run(manifest):
        day, batch = batch_names(manifest)
        with requests.Session() as session:
            upload.authorize_workspace(session, aws, parameter)
            response = session.post(
                workspace + "/api/2.1/jobs/run-now",
                json={"job_id": int(config["DATABRICKS_JOB_ID"]), "idempotency_token": batch,
                      "job_parameters": {"business_date": day, "batch_id": batch}},
                timeout=(10, 90), allow_redirects=False,
            )
            if response.status_code != 200 or not response.json().get("run_id"):
                raise RuntimeError("Run submission failed")

    for directory in sorted(spool.iterdir()):
        if re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", directory.name):
            if directory.is_symlink() or not directory.is_dir():
                raise ValueError("Invalid spool directory")
            dispatch(directory, verify, commit_watermark, start_run)


if __name__ == "__main__":
    process_spool(Path(os.environ["EXPORT_SPOOL_DIR"]), boto3.Session(), os.environ)
