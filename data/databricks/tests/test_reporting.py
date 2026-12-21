import csv
import hashlib
import json
import runpy
import sys
from datetime import date, datetime, timezone
from pathlib import Path
from unittest.mock import Mock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import reporting

DAY = "2026-12-18"
BATCH = "00000000-0000-0000-0000-000000000001"
OTHER_BATCH = "00000000-0000-0000-0000-000000000002"
VOLUME = "/Volumes/workspace/seatly/raw/orders"
ROW = {
    "id": "0001", "event_id": "02", "seat_id": "3", "hold_id": "",
    "hold_expires_at": "", "event_title": " Test, event ", "event_starts_at": "",
    "customer_name": "Test Customer", "customer_email": "a@example.invalid",
    "amount_minor": "002300", "currency": "BDT", "status": "CONFIRMED",
    "payment_id": "04", "payment_status": "PAID", "confirmed_at": "2026-12-18T10:00:00+06:00",
    "created_at": "2026-12-18T09:59:00+06:00", "updated_at": "2026-12-18T04:00:00Z",
}


@pytest.fixture
def files(tmp_path, monkeypatch):
    monkeypatch.setattr(reporting, "Path", lambda _: tmp_path)
    directory = tmp_path / f"date={DAY}"
    directory.mkdir()
    csv_path = directory / f"{BATCH}.csv"
    with csv_path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, ROW)
        writer.writeheader()
        writer.writerow(ROW)
    manifest = {
        "schema_version": 1, "business_date": DAY, "batch_id": BATCH,
        "columns": list(ROW), "sha256": hashlib.sha256(csv_path.read_bytes()).hexdigest(),
        "row_count": 1, "confirmed_count": 1, "confirmed_amount_minor": 2300,
    }
    manifest_path = directory / f"{BATCH}.manifest.json"
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    return manifest, manifest_path, csv_path


def test_read_batch_returns_manifest_and_string_rows(files):
    manifest, _, _ = files
    assert reporting.read_batch(VOLUME, DAY, BATCH) == (manifest, [ROW])


def test_read_batch_only_reads_named_files(files, monkeypatch):
    manifest, manifest_path, csv_path = files
    csv_path.with_name(f"{OTHER_BATCH}.csv").write_bytes(b"id\r\nother\r\n")
    manifest_path.with_name(f"{OTHER_BATCH}.manifest.json").write_text("{}", encoding="utf-8")
    read_bytes = Path.read_bytes
    paths = []

    def track_read(path):
        paths.append(path)
        return read_bytes(path)

    monkeypatch.setattr(Path, "read_bytes", track_read)
    assert reporting.read_batch(VOLUME, DAY, BATCH) == (manifest, [ROW])
    assert set(paths) == {manifest_path, csv_path}


def test_read_batch_rejects_modified_csv(files):
    _, _, csv_path = files
    csv_path.write_bytes(csv_path.read_bytes().replace(b"002300", b"002301"))
    with pytest.raises(ValueError, match="SHA-256"):
        reporting.read_batch(VOLUME, DAY, BATCH)


@pytest.mark.parametrize(("field", "value", "reason"), [
    ("columns", list(reversed(ROW)), "header"),
    ("business_date", "2026-12-17", "date"),
    ("batch_id", OTHER_BATCH, "batch ID"),
    ("schema_version", 2, "schema_version"),
])
def test_read_batch_rejects_manifest_mismatch(files, field, value, reason):
    manifest, manifest_path, _ = files
    manifest[field] = value
    manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(ValueError, match=reason):
        reporting.read_batch(VOLUME, DAY, BATCH)


@pytest.mark.parametrize(("root", "day", "batch"), [
    ("/tmp/orders", DAY, BATCH),
    (VOLUME, "20261218", BATCH),
    (VOLUME, DAY, BATCH.replace("-", "")),
])
def test_read_batch_rejects_invalid_path_parameters(root, day, batch):
    with pytest.raises(ValueError):
        reporting.read_batch(root, day, batch)


def test_bronze_records_preserves_raw_fields_and_adds_lineage(files):
    manifest, rows = reporting.read_batch(VOLUME, DAY, BATCH)
    source_file = f"{VOLUME}/date={DAY}/{BATCH}.csv"
    ingested_at = datetime(2026, 12, 18, 5, tzinfo=timezone.utc)
    records = reporting.bronze_records(manifest, rows, source_file, 7, ingested_at)
    assert rows == [ROW]
    assert records == [{
        **ROW, "business_date": DAY, "batch_id": BATCH, "source_file": source_file,
        "source_sha256": manifest["sha256"], "run_id": "7", "ingested_at": ingested_at,
    }]


def test_bronze_ddl_matches_export_and_lineage_columns():
    assert tuple(reporting.EXPORT_COLUMNS) == tuple(ROW)
    columns = [*ROW, "business_date", "batch_id", "source_file", "source_sha256", "run_id"]
    definitions = [f"{name} STRING" for name in columns] + ["ingested_at TIMESTAMP"]
    create_table, body = reporting.BRONZE_DDL.split("(")
    fields, storage = body.split(")")
    assert create_table.strip() == "CREATE TABLE IF NOT EXISTS workspace.seatly.bronze_bookings"
    assert [field.strip() for field in fields.split(",")] == definitions
    assert storage.strip() == "USING DELTA"


@pytest.fixture
def silver_row():
    return {
        **ROW, "hold_id": "05", "hold_expires_at": "2026-12-18 04:15:00.123456+00:00",
        "event_starts_at": "2026-12-19 10:00:00+06:00", "payment_status": "APPROVED",
        "business_date": DAY, "batch_id": BATCH, "source_sha256": "a" * 64, "run_id": "7",
        "source_file": "test.csv", "ingested_at": datetime(2026, 12, 18, 5, tzinfo=timezone.utc),
        "phone": "0000", "access_token_hash": "synthetic", "extra_column": "extra",
    }


def test_silver_ddl_matches_allowlist():
    definitions = (
        "booking_id STRING", "event_id BIGINT", "seat_id BIGINT", "hold_id STRING",
        "hold_expires_at TIMESTAMP", "event_title STRING", "event_starts_at TIMESTAMP",
        "amount_minor BIGINT", "currency STRING", "status STRING", "payment_id STRING",
        "payment_status STRING", "confirmed_at TIMESTAMP", "created_at TIMESTAMP",
        "updated_at TIMESTAMP", "business_date STRING", "batch_id STRING",
        "source_sha256 STRING", "run_id STRING",
    )
    assert tuple(f"{name} {kind}" for name, kind in reporting.SILVER_COLUMNS) == definitions
    create_table, body = reporting.SILVER_DDL.split("(")
    fields, storage = body.split(")")
    assert reporting.SILVER_TABLE == "workspace.seatly.silver_bookings"
    assert create_table.strip() == f"CREATE TABLE IF NOT EXISTS {reporting.SILVER_TABLE}"
    assert tuple(field.strip() for field in fields.split(",")) == definitions
    assert storage.strip() == "USING DELTA"


def test_silver_records_projects_and_types_fields(silver_row):
    record, = reporting.silver_records([silver_row])
    assert tuple(record) == tuple(name for name, _ in reporting.SILVER_COLUMNS)
    assert record["booking_id"] == silver_row["id"]
    assert record["event_title"] == silver_row["event_title"]
    for field, expected in (("event_id", 2), ("seat_id", 3), ("amount_minor", 2300)):
        assert type(record[field]) is int
        assert record[field] == expected
    for field, expected in (
        ("hold_expires_at", datetime(2026, 12, 18, 4, 15, 0, 123456, tzinfo=timezone.utc)),
        ("event_starts_at", datetime(2026, 12, 19, 4, tzinfo=timezone.utc)),
        ("confirmed_at", datetime(2026, 12, 18, 4, tzinfo=timezone.utc)),
        ("created_at", datetime(2026, 12, 18, 3, 59, tzinfo=timezone.utc)),
        ("updated_at", datetime(2026, 12, 18, 4, tzinfo=timezone.utc)),
    ):
        assert record[field] == expected
        assert record[field].tzinfo is timezone.utc


def test_silver_records_maps_nullable_empty_strings_to_none(silver_row):
    fields = ("payment_id", "payment_status", "confirmed_at")
    record, = reporting.silver_records([{**silver_row, **dict.fromkeys(fields, "")}])
    assert all(record[field] is None for field in fields)


@pytest.mark.parametrize(("field", "value"), [
    ("hold_expires_at", "2026-12-18 04:15:00"),
    ("confirmed_at", "bad timestamp"),
    ("amount_minor", "-23"),
    ("amount_minor", "2_300"),
    ("event_id", "+2"),
    ("seat_id", " 3"),
    ("status", "PAID"),
    ("payment_status", "PAID"),
    ("currency", "Bdt"),
    ("currency", "BDTT"),
    ("event_title", ""),
])
def test_silver_records_rejects_invalid_field(silver_row, field, value):
    with pytest.raises(ValueError, match=field):
        reporting.silver_records([{**silver_row, field: value}])


@pytest.mark.parametrize("field", ["id", "payment_status", "source_sha256"])
def test_silver_records_requires_allowlisted_source_fields(silver_row, field):
    del silver_row[field]
    with pytest.raises(ValueError, match=field):
        reporting.silver_records([silver_row])


@pytest.mark.parametrize("newest_first", [False, True])
def test_silver_records_keeps_latest_and_sorts_bookings(silver_row, newest_first):
    newer = {**silver_row, "updated_at": "2026-12-18 04:00:00.000001+00:00", "batch_id": OTHER_BATCH}
    versions = [newer, silver_row] if newest_first else [silver_row, newer]
    records = reporting.silver_records([{**silver_row, "id": "0002"}, *versions])
    assert [record["booking_id"] for record in records] == ["0001", "0002"]
    assert records[0]["batch_id"] == OTHER_BATCH
    assert records[0]["updated_at"] == datetime(2026, 12, 18, 4, 0, 0, 1, tzinfo=timezone.utc)


def test_silver_records_collapses_equal_versions_and_ignores_lineage(silver_row):
    replay = {
        **silver_row, "updated_at": "2026-12-18 10:00:00+06:00", "batch_id": OTHER_BATCH,
        "business_date": "2026-12-19", "source_sha256": "b" * 64, "run_id": "8",
    }
    expected = reporting.silver_records([silver_row])
    assert reporting.silver_records([silver_row, silver_row, replay]) == expected


def test_silver_records_rejects_conflicting_versions_even_if_superseded(silver_row):
    newer = {**silver_row, "updated_at": "2026-12-18 04:01:00+00:00"}
    conflicting = {**silver_row, "payment_status": ""}
    with pytest.raises(ValueError, match="Conflicting"):
        reporting.silver_records([silver_row, newer, conflicting])


CHECKS = ("not_empty", "no_duplicates", "required_fields", "values_make_sense", "totals_match")
START = datetime(2026, 12, 18, 5, tzinfo=timezone.utc)
SALES_DATE = date(2026, 12, 18)
PRIOR_DATE = date(2026, 12, 17)


def test_gold_rows_groups_confirmed_bookings_by_dhaka_day_event_and_currency(silver_row):
    before = "2026-12-18T17:59:59Z"
    midnight = "2026-12-18T18:00:00Z"
    rows = [
        {**silver_row, "id": "a", "confirmed_at": before, "updated_at": midnight, "event_title": "Latest"},
        {**silver_row, "id": "b", "confirmed_at": before, "updated_at": before, "event_title": "Older"},
        {**silver_row, "id": "c", "confirmed_at": before, "currency": "USD"},
        {**silver_row, "id": "d", "confirmed_at": midnight},
        {**silver_row, "id": "e", "confirmed_at": "", "status": "PENDING"},
        {**silver_row, "id": "f", "confirmed_at": before, "event_id": "3"},
    ]
    base = {"sales_date": SALES_DATE, "event_id": 2, "currency": "BDT",
            "event_title": silver_row["event_title"], "confirmed_count": 1, "amount_minor": 2300}
    assert reporting.gold_rows(reporting.silver_records(rows)) == [
        {**base, "event_title": "Latest", "confirmed_count": 2, "amount_minor": 4600},
        {**base, "currency": "USD"},
        {**base, "event_id": 3},
        {**base, "sales_date": date(2026, 12, 19)},
    ]


@pytest.fixture
def batch(silver_row):
    rows = [silver_row, {**silver_row, "id": "0002", "currency": "USD", "amount_minor": "700"},
            {**silver_row, "id": "0003", "status": "PENDING", "confirmed_at": "", "payment_status": ""}]
    manifest = {
        "business_date": DAY, "batch_id": BATCH, "sha256": "a" * 64,
        "eligible_through": START.isoformat(), "window_to": {"id": "0003", "updated_at": START.isoformat()},
        "row_count": 3, "confirmed_count": 2, "confirmed_amount_minor": 3000,
        "confirmed_amounts_by_currency": {"BDT": 2300, "USD": 700},
    }
    return manifest, rows


def checked(manifest, rows):
    results, silver, gold = reporting.check_batch(manifest, rows, START)
    assert tuple(result["check"] for result in results) == reporting.CHECK_NAMES == CHECKS
    for result in results:
        assert set(result) == {"check", "passed", "detail"}
        assert type(result["passed"]) is bool
        assert isinstance(result["detail"], str) and result["detail"]
    return {result["check"]: result for result in results}, silver, gold


def test_check_batch_passes(batch):
    manifest, rows = batch
    checks, silver, gold = checked(manifest, rows)
    assert all(result["passed"] for result in checks.values())
    assert silver == reporting.silver_records(rows)
    assert gold == reporting.gold_rows(silver)
    for source in ("manifest", "bronze", "silver", "gold"):
        assert source in checks["totals_match"]["detail"]


def test_check_batch_empty(batch):
    checks, silver, gold = checked(batch[0], [])
    assert not checks["not_empty"]["passed"]
    assert silver is gold is None


def test_check_batch_conflicting_version(batch):
    manifest, rows = batch
    checks, silver, gold = checked(manifest, [*rows, {**rows[0], "event_title": "Changed"}])
    assert not checks["no_duplicates"]["passed"]
    assert "Conflicting versions for booking_id 0001" in checks["no_duplicates"]["detail"]
    assert not checks["totals_match"]["passed"]
    assert checks["totals_match"]["detail"].startswith("not evaluated: ")
    assert silver is gold is None


@pytest.mark.parametrize(("field", "value", "check"), [
    ("event_id", None, "required_fields"),
    ("amount_minor", 2300, "required_fields"),
    ("currency", "bdt", "required_fields"),
    ("confirmed_at", "", "required_fields"),
    ("updated_at", "2026-12-18T04:00:00", "required_fields"),
    ("updated_at", "2026-12-18T05:00:01Z", "values_make_sense"),
    ("created_at", "2026-12-19T05:00:00Z", "values_make_sense"),
    ("confirmed_at", "2026-12-19T05:00:00Z", "values_make_sense"),
    ("status", "UNKNOWN", "values_make_sense"),
    ("payment_status", "UNKNOWN", "values_make_sense"),
    ("amount_minor", "-1", "values_make_sense"),
])
def test_check_batch_invalid_booking(batch, field, value, check):
    manifest, rows = batch
    if value is None:
        del rows[0][field]
    else:
        rows[0][field] = value
    checks, silver, gold = checked(manifest, rows)
    assert not checks[check]["passed"]
    assert field in checks[check]["detail"] and "0001" in checks[check]["detail"]
    assert checks["no_duplicates"]["detail"].startswith("not evaluated: ")
    assert silver is gold is None


@pytest.mark.parametrize(("field", "value"), [
    ("row_count", 4), ("confirmed_count", 1), ("confirmed_amount_minor", 3001),
    ("confirmed_amounts_by_currency", {"BDT": 700, "USD": 2300}),
])
def test_check_batch_reconciliation_failure(batch, field, value):
    manifest, rows = batch
    checks, silver, gold = checked({**manifest, field: value}, rows)
    assert [name for name in checks if not checks[name]["passed"]] == ["totals_match"]
    assert field in checks["totals_match"]["detail"] and str(value) in checks["totals_match"]["detail"]
    assert silver and gold


def test_control_record_columns_and_serialization(batch):
    manifest, _ = batch
    results = [{"passed": True, "check": "not_empty", "detail": "ok"}]
    totals = [{"currency": "BDT", "amount_minor": 2300}]
    record = reporting.control_record(manifest, "r", results, "PUBLISHED", None, None, "published",
                                      totals, START, START)
    fields = reporting.RUNS_DDL.split("(")[1].split(")")[0].split(",")
    assert set(record) == {field.split()[0] for field in fields}
    assert record["checks"] == json.dumps(results, sort_keys=True)
    assert record["published_totals"] == json.dumps(totals, sort_keys=True)
    assert record["window_to"] == json.dumps(manifest["window_to"], sort_keys=True)
    for name in ("business_date", "batch_id", "eligible_through", "row_count",
                 "confirmed_count", "confirmed_amount_minor"):
        assert record[name] == manifest[name]


@pytest.fixture
def report_run(batch, monkeypatch):
    from unittest.mock import Mock

    manifest, rows = batch
    raw = [{name: row[name] for name in reporting.EXPORT_COLUMNS} for row in rows]
    calls = Mock()
    calls.read_batch.return_value = (manifest, raw)
    calls.prior_sales_dates.return_value = {PRIOR_DATE}
    calls.silver_duplicate_count.return_value = 0
    calls.published_totals.return_value = [{"sales_date": DAY, "currency": "USD",
                                           "confirmed_count": 1, "amount_minor": 700}]
    for name in ("read_batch", "write_bronze", "prior_sales_dates", "write_silver",
                 "silver_duplicate_count", "publish_gold", "published_totals", "write_report_run"):
        monkeypatch.setattr(reporting, name, getattr(calls, name))
    spark = object()
    return calls, spark


def test_run_report_success(report_run):
    calls, spark = report_run
    record = reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    assert [call[0] for call in calls.mock_calls] == [
        "read_batch", "write_bronze", "prior_sales_dates", "write_silver",
        "silver_duplicate_count", "publish_gold", "published_totals", "write_report_run",
    ]
    calls.read_batch.assert_called_once_with(VOLUME, DAY, BATCH)
    bronze = calls.write_bronze.call_args.args[1]
    assert bronze[0]["source_file"] == f"{VOLUME}/date={DAY}/{BATCH}.csv"
    assert bronze[0]["run_id"] == "r" and bronze[0]["ingested_at"] == START
    calls.prior_sales_dates.assert_called_once_with(spark, ["0001", "0002", "0003"])
    calls.write_silver.assert_called_once_with(spark, reporting.silver_records(bronze))
    dates = {PRIOR_DATE, SALES_DATE}
    calls.publish_gold.assert_called_once_with(spark, dates, "r", START)
    calls.published_totals.assert_called_once_with(spark, dates)
    calls.write_report_run.assert_called_once_with(spark, record)
    assert record["status"] == "PUBLISHED" and record["publication"] == "published"
    assert record["failed_step"] is record["reason"] is None
    assert record["started_at"] == START and record["finished_at"].tzinfo is timezone.utc
    assert json.loads(record["published_totals"]) == calls.published_totals.return_value
    assert [r["check"] for r in json.loads(record["checks"]) if r["passed"]] == list(CHECKS)


def test_run_report_failed_gate(report_run):
    calls, spark = report_run
    manifest, _ = calls.read_batch.return_value
    manifest["confirmed_count"] = 99
    with pytest.raises(RuntimeError) as raised:
        reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    assert [call[0] for call in calls.mock_calls] == ["read_batch", "write_bronze", "write_report_run"]
    record = calls.write_report_run.call_args.args[1]
    assert (record["status"], record["failed_step"], record["publication"]) == ("FAILED", "check:totals_match", "skipped")
    assert str(raised.value) == f"day={DAY} step=check:totals_match reason={record['reason']}"
    assert "manifest=(3, 99, 3000)" in record["reason"]
    assert [r["check"] for r in json.loads(record["checks"]) if not r["passed"]] == ["totals_match"]


@pytest.mark.parametrize("error", [FileNotFoundError("Missing manifest"), ValueError("Invalid manifest")])
def test_run_report_read_failure(report_run, error):
    calls, spark = report_run
    calls.read_batch.side_effect = error
    with pytest.raises(RuntimeError, match=str(error)):
        reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    assert [call[0] for call in calls.mock_calls] == ["read_batch", "write_report_run"]
    record = calls.write_report_run.call_args.args[1]
    assert (record["status"], record["failed_step"], record["publication"]) == ("FAILED", "read_batch", "skipped")
    assert (record["business_date"], record["batch_id"], record["reason"]) == (DAY, BATCH, str(error))
    assert all(record[name] is None for name in ("eligible_through", "window_to", "row_count",
                                                  "confirmed_count", "confirmed_amount_minor"))


def test_run_report_duplicate_in_silver(report_run):
    calls, spark = report_run
    calls.silver_duplicate_count.return_value = 1
    with pytest.raises(RuntimeError, match="no_duplicates"):
        reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    calls.write_silver.assert_called_once()
    calls.publish_gold.assert_not_called()
    calls.published_totals.assert_not_called()
    calls.write_report_run.assert_called_once()
    record = calls.write_report_run.call_args.args[1]
    assert (record["status"], record["failed_step"], record["publication"]) == ("FAILED", "check:no_duplicates", "skipped")
    assert [r["check"] for r in json.loads(record["checks"]) if not r["passed"]] == ["no_duplicates"]


@pytest.mark.parametrize(("step", "error", "publication"), [
    ("write_bronze", RuntimeError("Bronze write failed"), "skipped"),
    ("write_silver", ValueError("Conflicting stored version for booking_id x"), "skipped"),
    ("publish_gold", RuntimeError("Gold publication failed"), "failed"),
], ids=["write_bronze", "write_silver", "publish_gold"])
def test_run_report_records_write_failure(report_run, step, error, publication):
    calls, spark = report_run
    getattr(calls, step).side_effect = error
    with pytest.raises(RuntimeError) as raised:
        reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    calls.write_report_run.assert_called_once()
    record = calls.write_report_run.call_args.args[1]
    assert (record["status"], record["failed_step"], record["publication"]) == ("FAILED", step, publication)
    assert record["reason"] == str(error)
    assert str(raised.value) == f"day={DAY} step={step} reason={error}"
    assert raised.value.__cause__ is error
    assert json.loads(record["published_totals"]) == []
    if step == "write_bronze":
        assert json.loads(record["checks"]) == []
    if step != "publish_gold":
        calls.publish_gold.assert_not_called()
    calls.published_totals.assert_not_called()


def test_run_report_published_totals_failure(report_run):
    calls, spark = report_run
    calls.published_totals.side_effect = RuntimeError("Totals unavailable")
    record = reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    calls.publish_gold.assert_called_once()
    calls.write_report_run.assert_called_once_with(spark, record)
    assert (record["status"], record["failed_step"], record["publication"]) == (
        "PUBLISHED", "published_totals", "published",
    )
    assert record["reason"] == "RuntimeError: Totals unavailable"
    assert json.loads(record["published_totals"]) == []


def test_history_failure_after_publish_reports_original_error(report_run):
    calls, spark = report_run
    calls.write_report_run.side_effect = [RuntimeError("History\nunavailable"), OSError("Offline")]
    with pytest.raises(RuntimeError) as raised:
        reporting.run_report(spark, VOLUME, DAY, BATCH, "r", START)
    assert str(raised.value) == f"day={DAY} step=write_report_run reason=History unavailable"
    calls.publish_gold.assert_called_once()
    failure = calls.write_report_run.call_args.args[1]
    assert (failure["status"], failure["publication"]) == ("FAILED", "published")


def test_gold_replaces_affected_dates():
    spark = Mock()
    reporting.publish_gold(spark, {SALES_DATE}, "r", START)
    sql = " ".join(spark.sql.call_args.args[0].split())
    assert f"INSERT INTO {reporting.GOLD_TABLE} REPLACE WHERE sales_date IN (DATE '{DAY}')" in sql


@pytest.fixture
def retained_batches(tmp_path, monkeypatch, batch):
    manifest, rows = batch
    raw = [{name: row[name] for name in reporting.EXPORT_COLUMNS} for row in rows]
    raw[1]["event_id"] = "3"
    prior = [{**row, "id": "past-" + row["id"],
              "confirmed_at": row["confirmed_at"].replace(DAY, PRIOR_DATE.isoformat())}
             for row in raw]
    for day, batch_id, records in ((DAY, BATCH, raw), (PRIOR_DATE.isoformat(), OTHER_BATCH, prior)):
        directory = tmp_path / f"date={day}"
        directory.mkdir()
        path = directory / f"{batch_id}.csv"
        with path.open("w", encoding="utf-8", newline="") as stream:
            writer = csv.DictWriter(stream, reporting.EXPORT_COLUMNS)
            writer.writeheader()
            writer.writerows(records)
        controls = {**manifest, "business_date": day, "batch_id": batch_id,
                    "schema_version": 1, "columns": reporting.EXPORT_COLUMNS,
                    "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        path.with_suffix(".manifest.json").write_text(json.dumps(controls), encoding="utf-8")
    monkeypatch.setattr(reporting, "Path", lambda _: tmp_path)
    return tmp_path


@pytest.fixture
def tables(monkeypatch):
    # Model the Delta storage boundary. Reads, validation and projection use the job code.
    silver, gold = {}, {}

    def merge_silver(spark, records):
        for row in records:
            previous = silver.get(row["booking_id"])
            if previous is None or row["updated_at"] > previous["updated_at"]:
                silver[row["booking_id"]] = row

    def replace_gold(spark, dates, run_id, published_at):
        for key in list(gold):
            if key[0] in dates:
                del gold[key]
        for row in reporting.gold_rows(silver.values()):
            if row["sales_date"] in dates:
                key = row["sales_date"], row["event_id"], row["currency"]
                gold[key] = {**row, "run_id": run_id, "published_at": published_at}

    def published_totals(spark, dates):
        totals = {}
        for (day, _, currency), row in gold.items():
            if day in dates:
                total = totals.setdefault((day, currency), {
                    "sales_date": day.isoformat(), "currency": currency,
                    "confirmed_count": 0, "amount_minor": 0,
                })
                for field in ("confirmed_count", "amount_minor"):
                    total[field] += row[field]
        return [totals[key] for key in sorted(totals)]

    monkeypatch.setattr(reporting, "write_bronze", Mock())
    monkeypatch.setattr(reporting, "prior_sales_dates", lambda spark, ids: {
        r["confirmed_at"].astimezone(reporting.DHAKA).date() for key, r in silver.items()
        if key in ids and r["status"] == "CONFIRMED"})
    monkeypatch.setattr(reporting, "write_silver", merge_silver)
    monkeypatch.setattr(reporting, "silver_duplicate_count", lambda spark: 0)
    monkeypatch.setattr(reporting, "published_totals", published_totals)
    monkeypatch.setattr(reporting, "publish_gold", replace_gold)
    monkeypatch.setattr(reporting, "write_report_run", Mock())
    return silver, gold


def test_failed_check_preserves_previous_gold(retained_batches, tables):
    _, gold = tables
    reporting.run_report(None, VOLUME, DAY, BATCH, "first", START)
    previous = gold.copy()
    path = retained_batches / f"date={DAY}" / f"{BATCH}.manifest.json"
    manifest = json.loads(path.read_bytes())
    manifest["confirmed_amounts_by_currency"] = {"BDT": 3000}
    path.write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(RuntimeError) as raised:
        reporting.run_report(None, VOLUME, DAY, BATCH, "fault", START)
    record = reporting.write_report_run.call_args.args[1]
    assert (record["status"], record["business_date"], record["failed_step"]) == ("FAILED", DAY, "check:totals_match")
    assert str(raised.value) == f"day={DAY} step=check:totals_match reason={record['reason']}"
    assert "confirmed_amounts_by_currency" in record["reason"]
    assert gold == previous and len(previous) == 2


def test_replay_preserves_rows_and_totals(retained_batches, tables):
    silver, gold = tables
    first = reporting.run_report(None, VOLUME, DAY, BATCH, "first", START)

    def business_rows():
        fields = ("sales_date", "event_id", "event_title", "currency", "confirmed_count", "amount_minor")
        return sorted(tuple(row[field] for field in fields) for row in gold.values())

    previous = business_rows()
    second = reporting.run_report(None, VOLUME, DAY, BATCH, "second", START)
    assert business_rows() == previous and (len(silver), len(gold)) == (3, 2)
    assert second["published_totals"] == first["published_totals"]


def test_backfill_preserves_other_dates(retained_batches, tables):
    silver, gold = tables
    reporting.run_report(None, VOLUME, DAY, BATCH, "first", START)
    bookings, sales = silver.copy(), gold.copy()
    reporting.run_report(None, VOLUME, PRIOR_DATE.isoformat(), OTHER_BATCH, "backfill", START)
    assert {k: r for k, r in silver.items() if r["business_date"] == DAY} == bookings
    assert {k: r for k, r in gold.items() if k[0] == SALES_DATE} == sales
    assert len(silver) == 6 and len(gold) == 4


def test_rebuild_from_retained_batches(retained_batches, tables):
    silver, gold = tables
    expected = {(day, event, currency): (1, amount) for day in (PRIOR_DATE, SALES_DATE)
                for event, currency, amount in ((2, "BDT", 2300), (3, "USD", 700))}
    for attempt in ("original", "rebuild"):
        silver.clear()
        gold.clear()
        for day, batch_id in ((PRIOR_DATE.isoformat(), OTHER_BATCH), (DAY, BATCH)):
            reporting.run_report(None, VOLUME, day, batch_id, f"{attempt}-{day}", START)
        assert len(silver) == 6
        assert {key: (row["confirmed_count"], row["amount_minor"]) for key, row in gold.items()} == expected


DAILY_REPORT = Path(__file__).resolve().parents[1] / "daily_report.py"


def test_job_runs_build_report_after_verify_batch():
    bundle = DAILY_REPORT.with_name("databricks.yml").read_text(encoding="ascii")
    tasks = bundle.split("\n        - task_key: ")[1:]
    assert [task.splitlines()[0] for task in tasks] == [
        "verify_batch", "build_report", "send_failure_details", "report_published",
    ]
    assert "max_concurrent_runs: 1" in bundle
    verify, build, send, guard = tasks
    assert "notebook_path: ./smoke.py" in verify
    assert "\n          depends_on:\n            - task_key: verify_batch\n" in build
    assert "notebook_path: ./daily_report.py" in build
    assert "depends_on:\n            - task_key: verify_batch\n            - task_key: build_report\n" in send
    assert "run_if: AT_LEAST_ONE_FAILED" in send
    assert "alert_task:\n            alert_id: ${resources.alerts.seatly_report_failure.id}" in send
    assert "warehouse_id: ${var.warehouse_id}" in send
    assert "max_retries: 0" in send and "parameters:" not in send
    assert "depends_on:\n            - task_key: build_report\n          condition_task:" in guard
    assert "run_if:" not in guard
    assert 'op: EQUAL_TO\n            left: "published"\n            right: "published"' in guard


def test_failure_alert_emails_recent_failed_run():
    bundle = DAILY_REPORT.with_name("databricks.yml").read_text(encoding="ascii")
    alert = bundle.split("  alerts:\n    seatly_report_failure:\n")[1].split("\n  dashboards:")[0]
    assert "pause_status: PAUSED" in alert
    assert '        quartz_cron_schedule: "0 0 0 * * ?"\n' in alert
    assert "        timezone_id: Asia/Dhaka\n" in alert
    assert "source:\n          name: failure" in alert and "comparison_operator: IS_NOT_NULL" in alert
    assert "FROM workspace.seatly.report_runs" in alert and "WHERE status = 'FAILED'" in alert
    assert "max_by(" in alert and "INTERVAL 20 MINUTES" in alert
    assert "AS failure" in alert and "No failure record was found. Open the job run for details." in alert
    assert "user_email: ${var.failure_recipient}" in alert and "{{QUERY_RESULT_VALUE}}" in alert


def test_daily_report_without_dbutils_does_nothing(monkeypatch):
    assert DAILY_REPORT.read_text(encoding="ascii").splitlines()[0] == "# Databricks notebook source"
    run_report = Mock()
    monkeypatch.setattr(reporting, "run_report", run_report)
    runpy.run_path(str(DAILY_REPORT))
    run_report.assert_not_called()


@pytest.fixture
def notebook_widgets():
    values = {
        "volume_root": VOLUME, "business_date": DAY,
        "batch_id": "00000000-0000-0000-0000-000000000000", "job_run_id": "42",
    }
    dbutils = Mock()
    dbutils.widgets.get.side_effect = values.__getitem__
    return dbutils, values


def test_daily_report_returns_publication_json(notebook_widgets, monkeypatch):
    dbutils, values = notebook_widgets
    totals = [{"sales_date": DAY, "currency": "BDT", "confirmed_count": 1, "amount_minor": 2300}]
    record = reporting.control_record(values, "42", [], "PUBLISHED", None, None, "published",
                                      totals, START, START)
    run_report = Mock(return_value=record)
    monkeypatch.setattr(reporting, "run_report", run_report)
    spark = object()
    runpy.run_path(str(DAILY_REPORT), init_globals={"dbutils": dbutils, "spark": spark})
    run_report.assert_called_once_with(spark, VOLUME, DAY, values["batch_id"], "42")
    dbutils.notebook.exit.assert_called_once_with(json.dumps({
        "run_id": 42,
        "result": {
            "status": "PUBLISHED", "business_date": DAY, "batch_id": values["batch_id"],
            "publication": "published", "published_totals": totals,
        },
    }, sort_keys=True))


def test_verify_task_returns_smoke_runner_result(notebook_widgets, files, monkeypatch):
    dbutils, values = notebook_widgets
    values["batch_id"] = BATCH
    volume = files[1].parent.parent
    monkeypatch.setattr("pathlib.Path", lambda _: volume)
    write_history = Mock()
    monkeypatch.setattr(reporting, "write_report_run", write_history)
    runpy.run_path(str(DAILY_REPORT.with_name("smoke.py")), init_globals={"dbutils": dbutils})
    write_history.assert_not_called()
    assert json.loads(dbutils.notebook.exit.call_args.args[0]) == {
        "run_id": 42, "result": {"business_date": DAY, "batch_id": BATCH, "rows": 1,
                                 "confirmed_count": 1, "confirmed_amount_minor": 2300,
                                 "sha256": files[0]["sha256"], "status": "SUCCESS"},
    }


def test_build_task_alert_matches_history(notebook_widgets, report_run):
    dbutils, values = notebook_widgets
    values["batch_id"] = BATCH
    calls, spark = report_run
    manifest, _ = calls.read_batch.return_value
    manifest["row_count"] += 1
    with pytest.raises(RuntimeError) as raised:
        runpy.run_path(str(DAILY_REPORT), init_globals={"dbutils": dbutils, "spark": spark})
    record = calls.write_report_run.call_args.args[1]
    assert record["business_date"] == DAY and record["failed_step"] == "check:totals_match"
    assert str(raised.value) == f"day={DAY} step=check:totals_match reason={record['reason']}"
    dbutils.notebook.exit.assert_not_called()


def test_daily_report_propagates_run_report_failure(notebook_widgets, monkeypatch):
    dbutils, _ = notebook_widgets
    error = RuntimeError("totals_match failed")
    monkeypatch.setattr(reporting, "run_report", Mock(side_effect=error))
    with pytest.raises(RuntimeError) as raised:
        runpy.run_path(str(DAILY_REPORT), init_globals={"dbutils": dbutils, "spark": object()})
    assert raised.value is error
    dbutils.notebook.exit.assert_not_called()


def test_daily_sales_dashboard_data_and_widgets():
    path = DAILY_REPORT.with_name("daily-sales.lvdash.json")
    dashboard = json.loads(path.read_text(encoding="ascii"))
    dataset, = dashboard["datasets"]
    assert dataset["name"] == "gold_daily_sales"
    sql = " ".join("".join(dataset["queryLines"]).split())
    assert sql == (
        "SELECT sales_date, event_title, currency, confirmed_count, amount_minor "
        "FROM workspace.seatly.gold_daily_event_sales"
    )

    page, = dashboard["pages"]
    assert page["displayName"] == "Daily sales"
    widgets = [item["widget"] for item in page["layout"]]
    for widget in widgets:
        for query in widget.get("queries", []):
            assert query["query"]["datasetName"] == dataset["name"]

    charts = {w["spec"]["widgetType"]: w for w in widgets if "spec" in w}
    date_filter = charts["filter-single-select"]
    binding, = date_filter["spec"]["encodings"]["fields"]
    date_query, = date_filter["queries"]
    assert binding["queryName"] == date_query["name"]
    assert binding["fieldName"] == "sales_date"
    assert date_query["query"]["fields"] == [{"name": "sales_date", "expression": "`sales_date`"}]

    table = charts["table"]
    columns = ["sales_date", "event_title", "currency", "confirmed_count", "amount_minor"]
    assert [col["fieldName"] for col in table["spec"]["encodings"]["columns"]] == columns
    table_query, = table["queries"]
    assert table_query["query"]["fields"] == [
        {"name": name, "expression": f"`{name}`"} for name in columns
    ]


def test_bundle_defines_private_daily_sales_dashboard():
    bundle = DAILY_REPORT.with_name("databricks.yml").read_text(encoding="ascii")
    lines = bundle.splitlines()
    assert "  dashboards:" in lines
    assert "      file_path: ./daily-sales.lvdash.json" in lines
    assert "      warehouse_id: ${var.warehouse_id}" in lines
    assert "      embed_credentials: false" in lines
    assert "      warehouse: Serverless Starter Warehouse" in lines
    assert "permissions:" not in bundle
    assert sum(line.startswith("        - task_key:") for line in lines) == 4
