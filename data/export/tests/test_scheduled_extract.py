import json
from contextlib import nullcontext
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest.mock import Mock
from uuid import UUID

import pytest

import scheduled_extract as scheduled
from batch import sha256


class Source:
    """Read-only snapshot with a committed lower bound and up to one booking."""

    def __init__(self, rows):
        self.rows = rows
        self.now = datetime.now(timezone.utc)
        self.lower = (self.now - timedelta(hours=1), UUID(int=1))
        self.upper = (self.now - timedelta(minutes=10), UUID(int=2))

    def transaction(self):
        return nullcontext()

    def execute(self, query, params=None):
        if query.startswith("SET TRANSACTION"):
            assert "READ ONLY" in query
        elif query.startswith("SELECT last_updated_at"):
            return Mock(fetchone=lambda: self.lower)
        else:
            assert "SELECT now() - make_interval" in query and params == (5,)
            return Mock(fetchone=lambda: (self.now - timedelta(minutes=5),))

    def cursor(self, **kwargs):
        return nullcontext(Cursor(self))


class Cursor:
    def __init__(self, source):
        self.source = source

    def execute(self, query, params):
        assert params == (self.source.now - timedelta(minutes=5), *self.source.lower)
        assert "ORDER BY updated_at, id" in query.as_string()

    def __iter__(self):
        timestamp, booking_id = self.source.upper
        if self.source.rows:
            yield {"updated_at": timestamp, "id": booking_id, "status": "FAILED"}


def test_extract_publishes_complete_batch_once(tmp_path, monkeypatch):
    source = Source(True)
    monkeypatch.setattr(scheduled, "connect", lambda: nullcontext(source))
    rename = Path.rename

    def publish(staging, destination):
        assert not destination.exists()
        assert not list(tmp_path.glob("????-??-??"))
        assert json.loads((staging / "journal.json").read_bytes()) == {"state": "extracted"}
        manifest_path, = staging.glob("*.manifest.json")
        manifest = json.loads(manifest_path.read_bytes())
        assert destination.name == manifest["business_date"]
        assert manifest["row_count"] == 1
        assert manifest["watermark_from"]["booking_id"] == str(source.lower[1])
        assert manifest["watermark_to"]["booking_id"] == str(source.upper[1])
        assert manifest["sha256"] == sha256((staging / f"{manifest['batch_id']}.csv").read_bytes())
        return rename(staging, destination)

    monkeypatch.setattr(Path, "rename", publish)
    assert scheduled.scheduled_extract(tmp_path, "a" * 40) == "extracted"
    monkeypatch.setattr(scheduled, "connect", lambda: pytest.fail("duplicate extract"))
    assert scheduled.scheduled_extract(tmp_path, "a" * 40) == "already_extracted"
    assert len(list(tmp_path.iterdir())) == 1


def test_empty(tmp_path, monkeypatch):
    monkeypatch.setattr(scheduled, "connect", lambda: nullcontext(Source(False)))
    assert scheduled.scheduled_extract(tmp_path, "a" * 40) == "empty"
    assert not list(tmp_path.iterdir())


def test_failed_extract_is_invisible(tmp_path, monkeypatch):
    monkeypatch.setattr(scheduled, "connect", nullcontext)

    def interrupted(conn, staging, source_commit, lag_minutes):
        (staging / "partial").write_bytes(b"incomplete")
        assert not list(tmp_path.glob("????-??-??"))
        raise OSError("interrupted")

    monkeypatch.setattr(scheduled, "export_batch", interrupted)
    with pytest.raises(OSError, match="interrupted"):
        scheduled.scheduled_extract(tmp_path, "a" * 40)
    assert not list(tmp_path.iterdir())


def test_previous_pending_day_defers_extract(tmp_path, monkeypatch):
    previous = tmp_path / "2000-01-01"
    previous.mkdir()
    scheduled.write_state(previous, "run_owed")
    monkeypatch.setattr(scheduled, "connect", lambda: pytest.fail("overlapping extract"))
    with pytest.raises(RuntimeError, match="Awaiting watermark"):
        scheduled.scheduled_extract(tmp_path, "a" * 40)
