import csv
import json
import os
from datetime import datetime, timedelta, timezone
from uuid import UUID, uuid4

import psycopg
import pytest

from batch import JOB, connect, point_to_json, sha256, watermark
from commit_watermark import commit_watermark
from export import export_batch

COMMIT = "a" * 40
FIRST = UUID(int=1)
SECOND = UUID(int=2)
SECRET_COLUMNS = {"access_token_hash", "checkout_request_hash", "checkout_idempotency_key"}


@pytest.fixture
def source(monkeypatch):
    monkeypatch.setenv("EXPORT_DB_NAME", "bookings_test")
    host = os.environ.get("EXPORT_DB_HOST", "127.0.0.1")
    postgres = psycopg.connect(
        host=host, port=os.environ.get("EXPORT_DB_PORT", "5432"),
        dbname="bookings_test", user=os.environ.get("EXPORT_TEST_FIXTURE_USER", "bookings_app"),
        password=os.environ["EXPORT_TEST_FIXTURE_PASSWORD"],
        connect_timeout=5, autocommit=True,
    )
    ids = []
    try:
        if postgres.execute("SELECT EXISTS (SELECT FROM export_watermarks WHERE job = %s)", (JOB,)).fetchone()[0]:
            pytest.fail("The test database already contains an orders watermark. Use a clean bookings_test.")
        if postgres.execute("SELECT EXISTS (SELECT FROM bookings)").fetchone()[0]:
            pytest.fail("Use a clean bookings_test without booking rows.")

        def add(booking_id, timestamp, status="CONFIRMED", amount=2300):
            postgres.execute(
                """
                INSERT INTO bookings (
                    id, event_id, seat_id, hold_id, hold_expires_at, event_title, event_starts_at,
                    customer_name, customer_email, access_token_hash, checkout_request_hash,
                    checkout_idempotency_key, amount_minor, currency, status, updated_at
                ) VALUES (%s, 1, 1, %s, now(), 'Test, event', now(), 'Synthetic Booking',
                    'booking@example.invalid', %s, %s, %s, %s, 'SGD', %s, %s)
                """,
                (booking_id, uuid4(), "a" * 64, "b" * 64, str(booking_id), amount, status, timestamp),
            )
            ids.append(booking_id)

        def set_watermark(timestamp, booking_id):
            postgres.execute(
                "INSERT INTO export_watermarks VALUES (%s, %s, %s, now(), now(), now())",
                (JOB, timestamp, booking_id),
            )

        try:
            yield add, set_watermark
        finally:
            postgres.execute("DELETE FROM bookings WHERE id = ANY(%s)", (ids,))
            postgres.execute("DELETE FROM export_watermarks WHERE job = %s", (JOB,))
    finally:
        postgres.close()


def read_batch(path):
    manifest = json.loads(path.read_bytes())
    csv_path = path.with_name(f"{manifest['batch_id']}.csv")
    with csv_path.open(encoding="utf-8", newline="") as file:
        rows = list(csv.DictReader(file))
    return manifest, csv_path.read_bytes(), rows


def test_export_tie_break_lag_and_controls(source, tmp_path):
    add, set_watermark = source
    old = datetime.now(timezone.utc) - timedelta(minutes=15)
    add(FIRST, old)
    add(SECOND, old)
    rejected = uuid4()
    add(rejected, old + timedelta(seconds=1), "FAILED")
    add(uuid4(), datetime.now(timezone.utc) - timedelta(minutes=2))
    set_watermark(old, FIRST)

    with connect() as conn:
        manifest, content, rows = read_batch(export_batch(conn, tmp_path, COMMIT))
        assert watermark(conn) == (old, FIRST)

    assert [row["id"] for row in rows] == [str(SECOND), str(rejected)]
    assert not SECRET_COLUMNS.intersection(rows[0])
    assert manifest["columns"] == list(rows[0])
    assert manifest["sha256"] == sha256(content)
    assert manifest["row_count"] == len(rows) == 2
    assert manifest["confirmed_count"] == 1
    assert manifest["confirmed_amount_minor"] == 2300
    assert manifest["confirmed_amounts_by_currency"] == {"SGD": 2300}
    assert manifest["window_from"] == point_to_json((old, FIRST))
    assert manifest["window_to"] == point_to_json((old + timedelta(seconds=1), rejected))


def test_empty_batch_writes_nothing(source, tmp_path):
    with connect() as conn:
        assert export_batch(conn, tmp_path, COMMIT) is None
        assert watermark(conn) is None
    assert not list(tmp_path.iterdir())


def test_commit_is_explicit_idempotent_and_advances(source, tmp_path):
    add, _ = source
    old = datetime.now(timezone.utc) - timedelta(minutes=15)
    add(FIRST, old)
    with connect() as conn:
        first, _, _ = read_batch(export_batch(conn, tmp_path, COMMIT))
        assert watermark(conn) is None
    commit_watermark(first)
    commit_watermark(first)

    add(SECOND, old)
    with connect() as conn:
        second, _, _ = read_batch(export_batch(conn, tmp_path, COMMIT))
        assert watermark(conn) == (old, FIRST)
    commit_watermark(second)
    commit_watermark(first)
    with connect() as conn:
        assert watermark(conn) == (old, SECOND)


def test_overlapping_stale_batch_cannot_advance(source, tmp_path):
    add, _ = source
    old = datetime.now(timezone.utc) - timedelta(minutes=15)
    add(FIRST, old)
    with connect() as conn:
        first, _, _ = read_batch(export_batch(conn, tmp_path, COMMIT))
    add(SECOND, old)
    with connect() as conn:
        overlapping, _, _ = read_batch(export_batch(conn, tmp_path, COMMIT))
    commit_watermark(first)
    with pytest.raises(RuntimeError, match="stale watermark"):
        commit_watermark(overlapping)
    with connect() as conn:
        assert watermark(conn) == (old, FIRST)


def test_export_role_cannot_write_bookings_or_read_outbox(source):
    with connect() as conn:
        with pytest.raises(psycopg.errors.InsufficientPrivilege), conn.transaction():
            conn.execute("UPDATE bookings SET amount_minor = 0 WHERE false")
        with pytest.raises(psycopg.errors.InsufficientPrivilege), conn.transaction():
            conn.execute("SELECT id FROM outbox_events LIMIT 1")


@pytest.mark.parametrize("database", ["events_db", "payments_db", "postgres"])
def test_export_role_cannot_connect_to_other_database(source, monkeypatch, database):
    monkeypatch.setenv("EXPORT_DB_NAME", database)
    with pytest.raises(psycopg.OperationalError, match="permission denied for database"):
        connect()
