import csv
import hashlib
import io
import json
import re
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from uuid import UUID


CATALOG = "workspace"
SCHEMA = "seatly"
BRONZE_TABLE = f"{CATALOG}.{SCHEMA}.bronze_bookings"
EXPORT_COLUMNS = (
    "id", "event_id", "seat_id", "hold_id", "hold_expires_at", "event_title",
    "event_starts_at", "customer_name", "customer_email", "amount_minor",
    "currency", "status", "payment_id", "payment_status", "confirmed_at",
    "created_at", "updated_at",
)
_STRING_COLUMNS = EXPORT_COLUMNS + (
    "business_date", "batch_id", "source_file", "source_sha256", "run_id",
)
BRONZE_DDL = (
    f"CREATE TABLE IF NOT EXISTS {BRONZE_TABLE} (\n"
    + ",\n".join(f"    {name} STRING" for name in _STRING_COLUMNS)
    + ",\n    ingested_at TIMESTAMP\n) USING DELTA"
)


def read_batch(volume_root, business_date, batch_id):
    """Read the named export and verify its manifest before returning string rows."""
    if not re.fullmatch(r"/Volumes/(?:[\w-]+/){3}orders", volume_root, flags=re.ASCII):
        raise ValueError("Use a private Unity Catalog Volume orders path")
    if date.fromisoformat(business_date).isoformat() != business_date or str(UUID(batch_id)) != batch_id:
        raise ValueError("Use a YYYY-MM-DD business date and canonical batch UUID")

    directory = Path(volume_root) / f"date={business_date}"
    manifest = json.loads((directory / f"{batch_id}.manifest.json").read_bytes())
    if not isinstance(manifest, dict):
        raise ValueError("Expected a manifest JSON object")
    if type(manifest.get("schema_version")) is not int or manifest["schema_version"] != 1:
        raise ValueError("Expected manifest schema_version 1")
    if manifest.get("business_date") != business_date or manifest.get("batch_id") != batch_id:
        raise ValueError("Manifest date or batch ID does not match the requested batch")
    contents = (directory / f"{batch_id}.csv").read_bytes()
    if hashlib.sha256(contents).hexdigest() != manifest.get("sha256"):
        raise ValueError("CSV SHA-256 does not match the manifest")

    reader = csv.DictReader(io.StringIO(contents.decode("utf-8"), newline=""), strict=True)
    try:
        if not reader.fieldnames or reader.fieldnames != manifest.get("columns"):
            raise ValueError("CSV header does not match the manifest columns")
        if len(set(reader.fieldnames)) != len(reader.fieldnames):
            raise ValueError("CSV header contains duplicate columns")
        rows = []
        for row in reader:
            if None in row or None in row.values():
                raise ValueError(f"CSV field count differs from the header at line {reader.line_num}")
            rows.append(row)
    except csv.Error as exc:
        raise ValueError(f"Invalid CSV at line {reader.line_num}: {exc}") from exc
    return manifest, rows


def bronze_records(manifest, rows, source_file, run_id, ingested_at):
    """Copy each raw row and attach lineage using the caller's UTC timestamp."""
    lineage = {
        "business_date": manifest["business_date"], "batch_id": manifest["batch_id"],
        "source_file": source_file, "source_sha256": manifest["sha256"],
        "run_id": str(run_id), "ingested_at": ingested_at,
    }
    return [{**row, **lineage} for row in rows]


def write_bronze(spark, records):
    """Insert source bookings whose batch and booking ID are new to Bronze."""
    from pyspark.sql.types import StringType, StructField, StructType, TimestampType

    spark.sql(BRONZE_DDL)
    schema = StructType([StructField(name, StringType()) for name in _STRING_COLUMNS])
    schema.add("ingested_at", TimestampType())
    source = spark.createDataFrame(records, schema)
    spark.sql(f"""
        MERGE INTO {BRONZE_TABLE} AS target
        USING {{source}} AS source
        ON target.batch_id = source.batch_id AND target.id = source.id
        WHEN NOT MATCHED THEN INSERT *
    """, source=source)


SILVER_TABLE = f"{CATALOG}.{SCHEMA}.silver_bookings"
SILVER_COLUMNS = (
    ("booking_id", "STRING"),
    ("event_id", "BIGINT"),
    ("seat_id", "BIGINT"),
    ("hold_id", "STRING"),
    ("hold_expires_at", "TIMESTAMP"),
    ("event_title", "STRING"),
    ("event_starts_at", "TIMESTAMP"),
    ("amount_minor", "BIGINT"),
    ("currency", "STRING"),
    ("status", "STRING"),
    ("payment_id", "STRING"),
    ("payment_status", "STRING"),
    ("confirmed_at", "TIMESTAMP"),
    ("created_at", "TIMESTAMP"),
    ("updated_at", "TIMESTAMP"),
    ("business_date", "STRING"),
    ("batch_id", "STRING"),
    ("source_sha256", "STRING"),
    ("run_id", "STRING"),
)
SILVER_DDL = (
    f"CREATE TABLE IF NOT EXISTS {SILVER_TABLE} (\n"
    + ",\n".join(f"    {name} {sql_type}" for name, sql_type in SILVER_COLUMNS)
    + "\n) USING DELTA"
)
_NULLABLE_FIELDS = {"payment_id", "payment_status", "confirmed_at"}
_VERSION_FIELDS = tuple(
    name for name, _ in SILVER_COLUMNS
    if name not in {"booking_id", "updated_at", "business_date", "batch_id", "source_sha256", "run_id"}
)
_STATUS_VALUES = {
    "status": {"PENDING", "CONFIRMED", "FAILED", "EXPIRED"},
    "payment_status": {"APPROVED", "DECLINED", "VOIDED"},
}


def _silver_value(name, sql_type, value):
    if value == "" and name in _NULLABLE_FIELDS:
        return None
    if not isinstance(value, str) or value == "":
        raise ValueError(f"Expected non-empty text for {name}")
    if sql_type == "BIGINT":
        if not re.fullmatch(r"[0-9]+", value):
            raise ValueError(f"Expected digits for {name}")
        return int(value)
    if sql_type == "TIMESTAMP":
        try:
            timestamp = datetime.fromisoformat(value)
        except ValueError as exc:
            raise ValueError(f"Invalid timestamp for {name}") from exc
        if timestamp.utcoffset() is None:
            raise ValueError(f"Expected timezone-aware timestamp for {name}")
        return timestamp.astimezone(timezone.utc)
    if name in _STATUS_VALUES and value not in _STATUS_VALUES[name]:
        raise ValueError(f"Invalid {name}")
    if name == "currency" and not re.fullmatch(r"[A-Z]{3}", value):
        raise ValueError("Expected three uppercase letters for currency")
    return value


def _silver_record(row):
    projected = {}
    for name, _ in SILVER_COLUMNS:
        source_name = "id" if name == "booking_id" else name
        if source_name not in row:
            raise ValueError(f"Missing source field {source_name} for {name}")
        projected[name] = row[source_name]
    return {name: _silver_value(name, sql_type, projected[name]) for name, sql_type in SILVER_COLUMNS}


def silver_records(bronze_rows):
    """Validate every booking version and return each booking's newest record."""
    versions = {}
    latest = {}
    for row in bronze_rows:
        record = _silver_record(row)
        booking_id = record["booking_id"]
        updated_at = record["updated_at"]
        key = (booking_id, updated_at)
        values = tuple(record[name] for name in _VERSION_FIELDS)
        if versions.setdefault(key, values) != values:
            raise ValueError(f"Conflicting versions for booking_id {booking_id} at {updated_at}")
        if booking_id not in latest or updated_at > latest[booking_id]["updated_at"]:
            latest[booking_id] = record
    return [latest[booking_id] for booking_id in sorted(latest)]


def write_silver(spark, records):
    """Reject conflicting stored versions and merge new or newer bookings."""
    from pyspark.sql.types import LongType, StringType, StructField, StructType, TimestampType

    spark.sql(SILVER_DDL)
    types = {"BIGINT": LongType(), "STRING": StringType(), "TIMESTAMP": TimestampType()}
    schema = StructType([
        StructField(name, types[sql_type], nullable=name in _NULLABLE_FIELDS)
        for name, sql_type in SILVER_COLUMNS
    ])
    source = spark.createDataFrame(records, schema)
    differences = " OR ".join(f"NOT (target.{name} <=> source.{name})" for name in _VERSION_FIELDS)
    conflicts = spark.sql(f"""
        SELECT source.booking_id
        FROM {SILVER_TABLE} AS target
        JOIN {{source}} AS source
        ON target.booking_id = source.booking_id AND target.updated_at = source.updated_at
        WHERE {differences}
        LIMIT 1
    """, source=source).collect()
    if conflicts:
        raise ValueError(f"Conflicting stored version for booking_id {conflicts[0].booking_id}")
    spark.sql(f"""
        MERGE INTO {SILVER_TABLE} AS target
        USING {{source}} AS source
        ON target.booking_id = source.booking_id
        WHEN MATCHED AND source.updated_at > target.updated_at THEN UPDATE SET *
        WHEN NOT MATCHED THEN INSERT *
    """, source=source)


DHAKA = timezone(timedelta(hours=6), "Asia/Dhaka")
GOLD_TABLE = f"{CATALOG}.{SCHEMA}.gold_daily_event_sales"
RUNS_TABLE = f"{CATALOG}.{SCHEMA}.report_runs"
CHECK_NAMES = ("not_empty", "no_duplicates", "required_fields", "values_make_sense", "totals_match")
GOLD_DDL = f"""CREATE TABLE IF NOT EXISTS {GOLD_TABLE} (
    sales_date DATE, event_id BIGINT, event_title STRING, currency STRING,
    confirmed_count BIGINT, amount_minor BIGINT, run_id STRING, published_at TIMESTAMP
) USING DELTA"""
_RUNS_COLUMNS = (
    ("run_id", "STRING"), ("business_date", "STRING"), ("batch_id", "STRING"),
    ("eligible_through", "STRING"), ("window_to", "STRING"), ("row_count", "BIGINT"),
    ("confirmed_count", "BIGINT"), ("confirmed_amount_minor", "BIGINT"), ("checks", "STRING"),
    ("status", "STRING"), ("failed_step", "STRING"), ("reason", "STRING"),
    ("publication", "STRING"), ("published_totals", "STRING"),
    ("started_at", "TIMESTAMP"), ("finished_at", "TIMESTAMP"),
)
RUNS_DDL = (
    f"CREATE TABLE IF NOT EXISTS {RUNS_TABLE} (\n"
    + ",\n".join(f"    {name} {kind}" for name, kind in _RUNS_COLUMNS)
    + "\n) USING DELTA"
)
_SALES_DATE_SQL = "to_date(from_utc_timestamp(confirmed_at, 'Asia/Dhaka'))"


def gold_rows(silver_rows):
    """Aggregate the current confirmed bookings by Dhaka sales date, event and currency."""
    groups = {}
    latest = {}
    for row in silver_rows:
        if row["status"] != "CONFIRMED":
            continue
        sales_date = row["confirmed_at"].astimezone(DHAKA).date()
        key = (sales_date, row["event_id"], row["currency"])
        group = groups.setdefault(key, {
            "sales_date": sales_date, "event_id": row["event_id"], "currency": row["currency"],
            "confirmed_count": 0, "amount_minor": 0,
        })
        group["confirmed_count"] += 1
        group["amount_minor"] += row["amount_minor"]
        if key not in latest or latest[key] < row["updated_at"]:
            group["event_title"] = row["event_title"]
            latest[key] = row["updated_at"]
    return [groups[key] for key in sorted(groups)]


def _required_fields(row):
    fields = [("id", "STRING"), ("event_id", "BIGINT"), ("updated_at", "TIMESTAMP"),
              ("status", "STRING"), ("currency", "STRING"), ("amount_minor", "BIGINT")]
    if row.get("status") == "CONFIRMED":
        fields.append(("confirmed_at", "TIMESTAMP"))
    for name, kind in fields:
        value = row.get(name)
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"Missing or invalid {name}")
        if name == "status":
            continue
        try:
            parsed = _silver_value(name, kind, value)
        except (ValueError, OverflowError) as exc:
            raise ValueError(f"Invalid {name}: {exc}") from exc
        if kind == "BIGINT" and parsed > 2**63 - 1:
            raise ValueError(f"{name} exceeds BIGINT range")


def _sensible_values(row, now):
    for name, allowed in _STATUS_VALUES.items():
        value = row.get(name)
        if name == "payment_status" and value in ("", None):
            continue
        if not isinstance(value, str) or value not in allowed:
            raise ValueError(f"Invalid {name}")
    if int(row.get("amount_minor", "")) < 0:
        raise ValueError("Negative amount_minor")
    for name in ("created_at", "updated_at", "confirmed_at"):
        if row.get(name) not in (None, "") and _silver_value(name, "TIMESTAMP", row[name]) > now:
            raise ValueError(f"{name} is later than the run start")


def _validate_rows(rows, validate, *args):
    for index, row in enumerate(rows, start=1):
        if not isinstance(row, dict):
            return False, f"Row {index} has no booking id"
        try:
            validate(row, *args)
        except (ValueError, TypeError, OverflowError) as exc:
            return False, f"Booking {row.get('id') or '<missing id>'}: {exc}"
    return True, f"Validated {len(rows)} rows"


def _booking_totals(rows):
    confirmed = [row for row in rows if row["status"] == "CONFIRMED"]
    return (len(rows), len(confirmed), sum(int(row["amount_minor"]) for row in confirmed))


def _compare_totals(manifest, bronze, silver, gold):
    fields = ("row_count", "confirmed_count", "confirmed_amount_minor")
    expected = tuple(manifest.get(name) for name in fields)
    bronze_counts = _booking_totals(bronze)
    silver_counts = _booking_totals(silver)
    gold_counts = (sum(row["confirmed_count"] for row in gold), sum(row["amount_minor"] for row in gold))
    passed = all(type(n) is int for n in expected) and bronze_counts == silver_counts == expected
    detail = (f"{fields}: manifest={expected}, bronze={bronze_counts}, silver={silver_counts}; "
              f"gold (confirmed_count, confirmed_amount_minor)={gold_counts}")
    passed = passed and gold_counts == expected[1:]
    if "confirmed_amounts_by_currency" in manifest:
        amounts = {}
        for row in gold:
            currency = row["currency"]
            amounts[currency] = amounts.get(currency, 0) + row["amount_minor"]
        expected_amounts = manifest["confirmed_amounts_by_currency"]
        passed = passed and amounts == expected_amounts
        detail += f"; confirmed_amounts_by_currency: manifest={expected_amounts}, gold={amounts}"
    return passed, detail


def _quality_results(checks):
    return [{"check": name, "passed": checks[name][0], "detail": checks[name][1]} for name in CHECK_NAMES]


def check_batch(manifest, bronze_rows, now):
    """Evaluate the five publication checks and retain any candidates built."""
    if bronze_rows is None:
        bronze_rows = []
    checks = dict.fromkeys(CHECK_NAMES, (False, "not evaluated: batch is empty"))
    checks["not_empty"] = (bool(bronze_rows), f"Bronze row count: {len(bronze_rows)}")
    if not bronze_rows:
        return _quality_results(checks), None, None

    checks["required_fields"] = _validate_rows(bronze_rows, _required_fields)
    checks["values_make_sense"] = _validate_rows(bronze_rows, _sensible_values, now)
    failed = [name for name in ("required_fields", "values_make_sense") if not checks[name][0]]
    if failed:
        checks["no_duplicates"] = checks["totals_match"] = (False, "not evaluated: " + ", ".join(failed))
        return _quality_results(checks), None, None
    try:
        silver = silver_records(bronze_rows)
    except (ValueError, OverflowError) as exc:
        checks["no_duplicates"] = (False, str(exc))
        checks["totals_match"] = (False, "not evaluated: Silver candidate could not be built")
        return _quality_results(checks), None, None

    unique = len({row["booking_id"] for row in silver})
    checks["no_duplicates"] = (unique == len(silver), f"{unique} unique booking IDs in {len(silver)} rows")
    try:
        gold = gold_rows(silver)
    except OverflowError:
        checks["totals_match"] = (False, "not evaluated: Dhaka sales date is out of range")
        return _quality_results(checks), silver, None
    manifest = manifest if isinstance(manifest, dict) else {}
    checks["totals_match"] = _compare_totals(manifest, bronze_rows, silver, gold)
    return _quality_results(checks), silver, gold


def control_record(manifest, run_id, results, status, failed_step, reason, publication,
                   published_totals, started_at, finished_at):
    fields = ("business_date", "batch_id", "eligible_through", "window_to", "row_count",
              "confirmed_count", "confirmed_amount_minor")
    record = {name: (manifest or {}).get(name) for name in fields}
    if isinstance(record["window_to"], dict):
        record["window_to"] = json.dumps(record["window_to"], sort_keys=True)
    return {
        "run_id": str(run_id), **record, "checks": json.dumps(results, sort_keys=True),
        "status": status, "failed_step": failed_step, "reason": reason, "publication": publication,
        "published_totals": json.dumps(published_totals, sort_keys=True),
        "started_at": started_at, "finished_at": finished_at,
    }


def prior_sales_dates(spark, booking_ids):
    from pyspark.sql import functions as F

    spark.sql("SET TIME ZONE 'UTC'")
    spark.sql(SILVER_DDL)
    dates = (spark.table(SILVER_TABLE)
             .where((F.col("status") == "CONFIRMED") & F.col("booking_id").isin(list(booking_ids)))
             .selectExpr(f"{_SALES_DATE_SQL} AS sales_date").distinct())
    return {row.sales_date for row in dates.collect() if row.sales_date is not None}


def silver_duplicate_count(spark):
    from pyspark.sql import functions as F

    return spark.table(SILVER_TABLE).groupBy("booking_id").count().where(F.col("count") > 1).count()


def _date_literals(sales_dates):
    if any(type(day) is not date for day in sales_dates):
        raise ValueError("Expected date objects for Gold sales dates")
    return ", ".join(f"DATE '{day.isoformat()}'" for day in sorted(sales_dates))


def publish_gold(spark, sales_dates, run_id, published_at):
    if not sales_dates:
        return
    dates = _date_literals(sales_dates)
    spark.sql("SET TIME ZONE 'UTC'")
    spark.sql(GOLD_DDL)
    spark.sql(f"""
        INSERT INTO {GOLD_TABLE} REPLACE WHERE sales_date IN ({dates})
        SELECT {_SALES_DATE_SQL} AS sales_date, event_id, max_by(event_title, updated_at), currency,
               count(*), sum(amount_minor), :run_id, :published_at
        FROM {SILVER_TABLE}
        WHERE status = 'CONFIRMED' AND {_SALES_DATE_SQL} IN ({dates})
        GROUP BY {_SALES_DATE_SQL}, event_id, currency
    """, args={"run_id": str(run_id), "published_at": published_at})


def published_totals(spark, sales_dates):
    from pyspark.sql import functions as F

    if not sales_dates:
        return []
    totals = (spark.table(GOLD_TABLE).where(F.col("sales_date").isin(list(sales_dates)))
              .groupBy("sales_date", "currency")
              .agg(F.sum("confirmed_count").alias("confirmed_count"), F.sum("amount_minor").alias("amount_minor"))
              .orderBy("sales_date", "currency"))
    return [{**row.asDict(), "sales_date": row.sales_date.isoformat()} for row in totals.collect()]


def write_report_run(spark, record):
    from pyspark.sql.types import LongType, StringType, StructField, StructType, TimestampType

    spark.sql(RUNS_DDL)
    types = {"BIGINT": LongType(), "STRING": StringType(), "TIMESTAMP": TimestampType()}
    schema = StructType([StructField(name, types[kind]) for name, kind in _RUNS_COLUMNS])
    source = spark.createDataFrame([record], schema)
    spark.sql(f"""
        MERGE INTO {RUNS_TABLE} AS target
        USING {{source}} AS source ON target.run_id = source.run_id
        WHEN MATCHED THEN UPDATE SET *
        WHEN NOT MATCHED THEN INSERT *
    """, source=source)


def fail_run(spark, manifest, business_date, batch_id, run_id, started_at, results, step, error):
    reason = " ".join(str(error).split()) or type(error).__name__
    line = f"day={business_date} step={step} reason={reason}"
    publication = {"publish_gold": "failed", "write_report_run": "published"}.get(step, "skipped")
    record = control_record(manifest, run_id, results, "FAILED", step, reason, publication, [],
                            started_at, datetime.now(timezone.utc))
    record.update(business_date=business_date, batch_id=batch_id)
    try:
        write_report_run(spark, record)
    except Exception as history_error:
        raise RuntimeError(line) from history_error
    raise RuntimeError(line) from error


def run_report(spark, volume_root, business_date, batch_id, run_id, now=None):
    started_at = now or datetime.now(timezone.utc)
    manifest = None
    results = []
    step = "read_batch"
    try:
        manifest, rows = read_batch(volume_root, business_date, batch_id)
        step = "write_bronze"
        source_file = f"{volume_root}/date={business_date}/{batch_id}.csv"
        bronze = bronze_records(manifest, rows, source_file, run_id, started_at)
        write_bronze(spark, bronze)

        step = "quality_gate"
        results, silver, gold = check_batch(manifest, bronze, started_at)
        failed = [r for r in results if not r["passed"]]
        if failed:
            cause = next((r for r in failed if not r["detail"].startswith("not evaluated:")), failed[0])
            step = f"check:{cause['check']}"
            raise ValueError(cause["detail"])

        step = "prior_sales_dates"
        dates = prior_sales_dates(spark, [row["booking_id"] for row in silver])
        dates = dates.union(row["sales_date"] for row in gold)
        step = "write_silver"
        write_silver(spark, silver)
        step = "check:no_duplicates"
        duplicates = silver_duplicate_count(spark)
        if duplicates > 0:
            reason = f"{duplicates} duplicate booking IDs in Silver"
            results[CHECK_NAMES.index("no_duplicates")].update(passed=False, detail=reason)
            raise ValueError(reason)

        step = "publish_gold"
        publish_gold(spark, dates, run_id, started_at)
        failed_step = reason = None
        try:
            totals = published_totals(spark, dates)
        except Exception as exc:
            failed_step = "published_totals"
            reason = f"{type(exc).__name__}: {exc}"
            totals = []

        step = "write_report_run"
        record = control_record(manifest, run_id, results, "PUBLISHED", failed_step, reason, "published",
                                totals, started_at, datetime.now(timezone.utc))
        write_report_run(spark, record)
        return record
    except Exception as exc:
        fail_run(spark, manifest, business_date, batch_id, run_id, started_at, results, step, exc)
