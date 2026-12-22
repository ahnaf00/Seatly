import base64
import json
from unittest.mock import Mock
from uuid import uuid4

import pytest
from botocore.exceptions import ClientError

import dispatch
import host_dispatch as host
from batch import sha256


class Remotes:
    def __init__(self):
        self.s3 = {}
        self.files = {}
        self.jobs = {}
        self.requests = []
        self.headers = {}
        self.failure = None

    def client(self, service):
        assert service in ("ssm", "s3")
        return self

    def get_parameter(self, Name, WithDecryption):
        assert Name == "parameter" and WithDecryption
        if self.failure == "ssm":
            raise RuntimeError("SSM unavailable")
        return {"Parameter": {"Type": "SecureString", "Value": "fixture"}}

    def put_object(self, Bucket, Key, Body, ContentType, ChecksumSHA256, IfNoneMatch):
        assert Bucket == "placeholder" and IfNoneMatch == "*"
        assert ChecksumSHA256 == base64.b64encode(bytes.fromhex(sha256(Body))).decode()
        self.requests.append(("s3", Key))
        if Key in self.s3:
            raise ClientError({"ResponseMetadata": {"HTTPStatusCode": 412}}, "PutObject")
        self.s3[Key] = {"ContentLength": len(Body), "ChecksumSHA256": ChecksumSHA256,
                        "VersionId": "fixture"}

    def head_object(self, Bucket, Key, ChecksumMode):
        assert ChecksumMode == "ENABLED" and Bucket == "placeholder"
        return {} if self.failure == "s3" else self.s3[Key]

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.headers.clear()

    def request(self, method, url, **kwargs):
        assert self.headers["Authorization"] == "Bearer fixture"
        if "/directories/" in url:
            assert method == "PUT"
            return Mock(status_code=204)
        if method == "PUT":
            assert kwargs["params"] == {"overwrite": "false"}
            self.requests.append(("files", url))
            if url in self.files:
                return Mock(status_code=409, json=lambda: {})
            self.files[url] = kwargs["data"]
            return Mock(status_code=204)
        assert method == "GET"
        return Mock(status_code=200, content=b"bad" if self.failure == "files" else self.files[url])

    def post(self, url, json, **kwargs):
        assert self.headers["Authorization"] == "Bearer fixture"
        assert url.endswith("/jobs/run-now") and not kwargs["allow_redirects"]
        self.requests.append(("run", json))
        self.jobs.setdefault(json["idempotency_token"], object())
        if self.failure == "run":
            raise TimeoutError("response lost")
        return Mock(status_code=200, json=lambda: {"run_id": 1})


@pytest.fixture
def spool(tmp_path, monkeypatch):
    day = "2000-01-01"
    directory = tmp_path / day
    directory.mkdir()
    (tmp_path / ".extract-pending").mkdir()
    batch = str(uuid4())
    content = b"fixture"
    manifest = {"business_date": day, "batch_id": batch, "sha256": sha256(content), "row_count": 1}
    (directory / f"{batch}.csv").write_bytes(content)
    (directory / f"{batch}.manifest.json").write_text(json.dumps(manifest))
    dispatch.write_state(directory, "extracted")
    remote = Remotes()
    config = dict(DATABRICKS_HOST="workspace", TOKEN_PARAMETER="parameter", RAW_BUCKET="placeholder",
                  VOLUME_ROOT="/Volumes/test/test/test/orders", DATABRICKS_JOB_ID="1")
    monkeypatch.setattr(host.upload, "workspace_url", lambda host: host)
    monkeypatch.setattr(host.requests, "Session", lambda: remote)
    commit = Mock()
    monkeypatch.setattr(host, "commit_watermark", commit)
    return directory, manifest, remote, commit, lambda: host.process_spool(tmp_path, remote, config)


def state(directory):
    return json.loads((directory / "journal.json").read_bytes())["state"]


def test_normal(spool):
    directory, manifest, remote, commit, process = spool
    process()
    process()
    assert state(directory) == "run_started"
    assert [kind for kind, _ in remote.requests] == ["s3", "s3", "files", "files", "run"]
    batch = manifest["batch_id"]
    for index in (0, 2):
        assert remote.requests[index][1].endswith(f"/{batch}.csv")
        assert remote.requests[index + 1][1].endswith(f"/{batch}.manifest.json")
    assert remote.requests[-1][1] == {
        "job_id": 1, "idempotency_token": batch,
        "job_parameters": {"business_date": manifest["business_date"], "batch_id": batch},
    }
    commit.assert_called_once_with(manifest)


def test_empty(spool):
    directory, manifest, remote, commit, process = spool
    manifest["row_count"] = 0
    next(directory.glob("*.manifest.json")).write_text(json.dumps(manifest))
    process()
    assert state(directory) == "empty"
    assert not remote.requests
    commit.assert_not_called()


@pytest.mark.parametrize("failure", ["s3", "ssm", "files"])
def test_upload_failure(spool, failure):
    directory, manifest, remote, commit, process = spool
    remote.failure = failure
    with pytest.raises(RuntimeError):
        process()
    assert state(directory) == "extracted"
    commit.assert_not_called()
    assert not remote.jobs
    remote.failure = None
    process()
    commit.assert_called_once_with(manifest)


@pytest.mark.parametrize("transition", ["uploaded_verified", "run_owed", "watermark_committed", "run_started"])
def test_resume_after_transition(spool, monkeypatch, transition):
    directory, manifest, remote, commit, process = spool
    write = dispatch.write_state

    def interrupt(directory, next_state):
        write(directory, next_state)
        if next_state == transition:
            raise InterruptedError

    with monkeypatch.context() as patch:
        patch.setattr(dispatch, "write_state", interrupt)
        with pytest.raises(InterruptedError):
            process()
    assert state(directory) == transition
    process()
    commit.assert_called_once_with(manifest)
    assert len(remote.requests) == 5 and len(remote.jobs) == 1
    assert state(directory) == "run_started"


def test_retry_run_without_upload_or_commit(spool):
    directory, manifest, remote, commit, process = spool
    remote.failure = "run"
    with pytest.raises(TimeoutError):
        process()
    assert state(directory) == "watermark_committed"
    remote.failure = None
    process()
    commit.assert_called_once_with(manifest)
    assert [kind for kind, _ in remote.requests] == ["s3", "s3", "files", "files", "run", "run"]
    assert remote.requests[-2] == remote.requests[-1]
    assert len(remote.jobs) == 1 and state(directory) == "run_started"
