import argparse
import base64
import json
import logging
import re
from pathlib import Path
from urllib.parse import quote

import boto3
import requests
from botocore.exceptions import ClientError

from batch import batch_names, sha256
from commit_watermark import commit_watermark

REGION = "ap-southeast-1"
RAW_BUCKET = "trainee-30248-seatly-s3-data-raw"
EXPORT_ROLE = "trainee-30248-seatly-role-export"
TOKEN_PARAMETER = "/trainee-30248/seatly/databricks-token"
VOLUME_ROOT = "/Volumes/workspace/seatly/raw/orders"


def upload_s3(s3, key, content, content_type, bucket=RAW_BUCKET):
    digest = sha256(content)
    checksum = base64.b64encode(bytes.fromhex(digest)).decode("ascii")
    try:
        s3.put_object(
            Bucket=bucket, Key=key, Body=content, ContentType=content_type,
            ChecksumSHA256=checksum, IfNoneMatch="*",
        )
    except ClientError as error:
        if error.response["ResponseMetadata"]["HTTPStatusCode"] != 412:
            raise
    head = s3.head_object(Bucket=bucket, Key=key, ChecksumMode="ENABLED")
    if head.get("ChecksumSHA256") != checksum or head["ContentLength"] != len(content):
        raise RuntimeError(f"S3 checksum or length mismatch for {key}")
    version = head.get("VersionId")
    if not version or version == "null":
        raise RuntimeError(f"S3 bucket versioning is not active for {key}")
    return {"key": key, "version_id": version, "sha256": digest}


def workspace_url(host):
    if not re.fullmatch(r"https://[a-zA-Z0-9.-]+\.cloud\.databricks\.com/?", host):
        raise ValueError("Use the HTTPS Databricks workspace origin on cloud.databricks.com")
    return host.rstrip("/")


def check_volume_root(root):
    if not re.fullmatch(r"/Volumes/(?:[\w-]+/){3}orders", root, flags=re.ASCII):
        raise ValueError("Volume root must be /Volumes/<catalog>/<schema>/<volume>/orders")
    return root


def files_request(session, method, url, allow_exists=False, **kwargs):
    response = session.request(method, url, timeout=(10, 90), allow_redirects=False, **kwargs)
    if response.status_code in (200, 204):
        return response
    try:
        details = response.json()
        code = details.get("error_code", "")
        message = str(details.get("message", ""))
    except (ValueError, AttributeError):
        code, message = "", ""
    exists = code in ("ALREADY_EXISTS", "RESOURCE_ALREADY_EXISTS", "FILE_ALREADY_EXISTS")
    if allow_exists and (response.status_code == 409 or (response.status_code == 400 and exists)):
        return response
    token = session.headers["Authorization"].removeprefix("Bearer ")
    details = f"{code} {message}".strip().replace(token, "[redacted]")
    raise RuntimeError(f"Databricks Files API {method} returned HTTP {response.status_code}: {details}")


def upload_volume(session, workspace, path, content):
    url = workspace + "/api/2.0/fs/files" + quote(path, safe="/")
    files_request(
        session, "PUT", url, allow_exists=True, params={"overwrite": "false"},
        data=content, headers={"Content-Type": "application/octet-stream"},
    )
    downloaded = files_request(session, "GET", url).content
    digest = sha256(downloaded)
    if digest != sha256(content):
        raise RuntimeError(f"Databricks checksum mismatch for {path}")
    return {"path": path, "sha256": digest}


def batch_payloads(manifest_path, manifest):
    manifest_bytes = manifest_path.read_bytes()
    if json.loads(manifest_bytes) != manifest:
        raise ValueError("Manifest changed during dispatch")
    _, batch_id = batch_names(manifest)
    manifest_name = f"{batch_id}.manifest.json"
    if manifest_path.name != manifest_name:
        raise ValueError("Manifest filename must match the batch ID")
    csv_name = f"{batch_id}.csv"
    csv_bytes = manifest_path.with_name(csv_name).read_bytes()
    if sha256(csv_bytes) != manifest["sha256"]:
        raise ValueError("CSV checksum does not match its manifest")
    return (
        ("csv", csv_name, csv_bytes, "text/csv"),
        ("manifest", manifest_name, manifest_bytes, "application/json"),
    )


def verify_upload(manifest_path, manifest, aws, host, volume_root, bucket, token_parameter):
    workspace = workspace_url(host)
    check_volume_root(volume_root)
    day, _ = batch_names(manifest)
    payloads = batch_payloads(manifest_path, manifest)
    s3 = aws.client("s3")
    s3_results = {
        label: upload_s3(s3, f"orders/date={day}/{name}", content, content_type, bucket)
        for label, name, content, content_type in payloads
    }

    directory = f"{volume_root}/date={day}"
    with requests.Session() as session:
        authorize_workspace(session, aws, token_parameter)
        files_request(session, "PUT", workspace + "/api/2.0/fs/directories" + quote(directory, safe="/"))
        volume_results = {
            label: upload_volume(session, workspace, f"{directory}/{name}", content)
            for label, name, content, _ in payloads
        }
    return {"bucket": bucket, "s3": s3_results, "volume": volume_results}


def authorize_workspace(session, aws, parameter_name):
    parameter = aws.client("ssm").get_parameter(Name=parameter_name, WithDecryption=True)["Parameter"]
    if parameter["Type"] != "SecureString" or not parameter["Value"].strip():
        raise RuntimeError("Databricks token must be a nonempty SecureString")
    session.headers["Authorization"] = f"Bearer {parameter['Value']}"


def upload_batch(manifest_path, profile, host, volume_root):
    aws = boto3.Session(profile_name=profile, region_name=REGION)
    arn = aws.client("sts").get_caller_identity()["Arn"]
    if not re.fullmatch(rf"arn:aws:sts::[0-9]{{12}}:assumed-role/{EXPORT_ROLE}/[^/]+", arn):
        raise RuntimeError(f"AWS profile must assume {EXPORT_ROLE}")
    manifest = json.loads(manifest_path.read_bytes())
    result = verify_upload(manifest_path, manifest, aws, host, volume_root, RAW_BUCKET, TOKEN_PARAMETER)
    commit_watermark(manifest)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--aws-profile", required=True)
    parser.add_argument("--databricks-host", required=True)
    parser.add_argument("--volume-root", default=VOLUME_ROOT)
    args = parser.parse_args()
    logging.disable(logging.CRITICAL)
    result = upload_batch(args.manifest, args.aws_profile, args.databricks_host, args.volume_root)
    print(json.dumps(result))


if __name__ == "__main__":
    main()
