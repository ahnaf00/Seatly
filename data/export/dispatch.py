"""Durable batch journal for a single host dispatcher."""

import json
import os
from pathlib import Path
from tempfile import NamedTemporaryFile


def sync_directory(path):
    # The node-local spool is on Linux. Windows does not support directory fsync.
    if os.name == "posix":
        fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)


def write_state(directory, state):
    stream = NamedTemporaryFile(mode="w", dir=directory, prefix=".journal-", delete=False,
                                encoding="utf-8")
    temporary = Path(stream.name)
    try:
        with stream:
            json.dump({"state": state}, stream)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, directory / "journal.json")
        sync_directory(directory)
    finally:
        temporary.unlink(missing_ok=True)


def dispatch(directory, upload_verified, commit_watermark, start_run):
    """Callbacks return only on success and must tolerate replay by batch_id."""
    state = json.loads((directory / "journal.json").read_bytes())["state"]
    if state in ("empty", "run_started"):
        return state
    manifest_path, = directory.glob("*.manifest.json")
    manifest = json.loads(manifest_path.read_bytes())
    if manifest["row_count"] == 0:
        write_state(directory, "empty")
        return "empty"
    if state == "extracted":
        upload_verified(manifest, directory)
        write_state(directory, "uploaded_verified")
        state = "uploaded_verified"
    if state == "uploaded_verified":
        write_state(directory, "run_owed")
        state = "run_owed"
    if state == "run_owed":
        commit_watermark(manifest)
        write_state(directory, "watermark_committed")
        state = "watermark_committed"
    if state == "watermark_committed":
        start_run(manifest)
        write_state(directory, "run_started")
        return "run_started"
    raise ValueError(f"Unknown batch state: {state}")
