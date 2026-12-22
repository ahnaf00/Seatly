import hashlib
import json
import runpy
import sys
from datetime import timezone
from pathlib import Path
from unittest.mock import Mock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import reporting
import smoke

DAY = "2026-12-06"
BATCH = "00000000-0000-0000-0000-000000000001"
VOLUME = "/Volumes/workspace/seatly/raw/orders"


@pytest.fixture
def files(tmp_path, monkeypatch):
    monkeypatch.setattr(smoke, "Path", lambda _: tmp_path)
    batch_path = tmp_path / f"date={DAY}"
    batch_path.mkdir()
    content = b"status,amount_minor\r\nCONFIRMED,2300\r\nFAILED,1000\r\n"
    csv_path = batch_path / f"{BATCH}.csv"
    csv_path.write_bytes(content)
    manifest = {
        "schema_version": 1, "business_date": DAY, "batch_id": BATCH,
        "columns": ["status", "amount_minor"], "sha256": hashlib.sha256(content).hexdigest(),
        "row_count": 2, "confirmed_count": 1, "confirmed_amount_minor": 2300,
    }
    manifest_path = batch_path / f"{BATCH}.manifest.json"
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    return manifest, manifest_path, csv_path


def test_smoke_verifies_contents(files):
    manifest, _, _ = files
    assert smoke.verify_batch(VOLUME, DAY, BATCH) == {
        "business_date": DAY, "batch_id": BATCH, "rows": 2,
        "confirmed_count": 1, "confirmed_amount_minor": 2300,
        "sha256": manifest["sha256"], "status": "SUCCESS",
    }


@pytest.mark.parametrize("field", ["row_count", "confirmed_amount_minor"])
def test_smoke_rejects_incorrect_controls(files, field):
    manifest, manifest_path, _ = files
    manifest[field] += 1
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(ValueError, match="Control totals differ"):
        smoke.verify_batch(VOLUME, DAY, BATCH)


def test_smoke_rejects_modified_csv(files):
    _, _, csv_path = files
    csv_path.write_bytes(b"status,amount_minor\r\nCONFIRMED,100\r\n")
    with pytest.raises(ValueError, match="SHA-256"):
        smoke.verify_batch(VOLUME, DAY, BATCH)


@pytest.mark.parametrize("history_error", [None, OSError("History unavailable")])
def test_smoke_notebook_failure_line(monkeypatch, history_error):
    dbutils = Mock()
    dbutils.widgets.get.side_effect = {
        "volume_root": VOLUME, "business_date": DAY, "batch_id": BATCH, "job_run_id": "42",
    }.__getitem__
    write_history = Mock(side_effect=history_error)
    monkeypatch.setattr(reporting, "write_report_run", write_history)
    error = OSError("Manifest read failed\nTry again")
    monkeypatch.setattr(Path, "read_bytes", Mock(side_effect=error))
    with pytest.raises(RuntimeError) as raised:
        runpy.run_path(smoke.__file__, init_globals={"dbutils": dbutils, "spark": None})
    assert str(raised.value) == f"day={DAY} step=verify_batch reason=Manifest read failed Try again"
    assert raised.value.__cause__ is (history_error or error)
    write_history.assert_called_once()
    record = write_history.call_args.args[1]
    assert (record["business_date"], record["batch_id"], record["run_id"]) == (DAY, BATCH, "42")
    assert (record["status"], record["failed_step"], record["publication"]) == ("FAILED", "verify_batch", "skipped")
    assert record["reason"] == "Manifest read failed Try again" and json.loads(record["checks"]) == []
    assert record["started_at"].tzinfo is timezone.utc and record["started_at"] <= record["finished_at"]
    dbutils.notebook.exit.assert_not_called()
