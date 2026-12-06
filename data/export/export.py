import argparse
import csv
import io
import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path
from uuid import uuid4

from psycopg import sql
from psycopg.rows import dict_row

from batch import COLUMNS, DHAKA, OUT_DIR, connect, point_to_json, sha256, watermark


def export_batch(conn, out_dir, source_commit, lag_minutes=5):
    if lag_minutes < 0:
        raise ValueError("Lag must be nonnegative")
    if not re.fullmatch(r"(?:[0-9a-f]{40}|[0-9a-f]{64})", source_commit):
        raise ValueError("Supply the source Git commit SHA")
    with conn.transaction():
        conn.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        lower = watermark(conn)
        cutoff = conn.execute(
            "SELECT now() - make_interval(mins => %s)", (lag_minutes,),
        ).fetchone()[0]
        query = sql.SQL("SELECT {} FROM bookings WHERE updated_at <= %s").format(
            sql.SQL(", ").join(map(sql.Identifier, COLUMNS)),
        )
        params = (cutoff,)
        if lower is not None:
            query += sql.SQL(" AND (updated_at, id) > (%s, %s)")
            params += lower
        query += sql.SQL(" ORDER BY updated_at, id")

        contents = io.StringIO(newline="")
        writer = csv.DictWriter(contents, COLUMNS, lineterminator="\r\n")
        writer.writeheader()
        rows = confirmed = amount = 0
        currencies = {}
        upper = None
        with conn.cursor(name="booking_extract", row_factory=dict_row) as cursor:
            cursor.execute(query, params)
            for row in cursor:
                writer.writerow(row)
                rows += 1
                upper = row["updated_at"], row["id"]
                if row["status"] == "CONFIRMED":
                    confirmed += 1
                    amount += row["amount_minor"]
                    currency = row["currency"]
                    currencies[currency] = currencies.get(currency, 0) + row["amount_minor"]

    if not rows:
        return None

    content = contents.getvalue().encode("utf-8")
    created = datetime.now(timezone.utc)
    batch_id = str(uuid4())
    manifest = {
        "schema_version": 1, "batch_id": batch_id,
        "business_date": created.astimezone(DHAKA).date().isoformat(),
        "created_at": created.isoformat(), "source_git_commit": source_commit,
        "window_from": point_to_json(lower), "window_to": point_to_json(upper),
        "eligible_through": cutoff.isoformat(),
        "row_count": rows, "confirmed_count": confirmed,
        "confirmed_amount_minor": amount, "confirmed_amounts_by_currency": currencies,
        "columns": list(COLUMNS), "sha256": sha256(content),
    }
    out_dir.mkdir(parents=True, exist_ok=True)
    csv_path = out_dir / f"{batch_id}.csv"
    manifest_path = out_dir / f"{batch_id}.manifest.json"
    temporary_manifest = manifest_path.with_suffix(".tmp")
    csv_path.write_bytes(content)
    temporary_manifest.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    temporary_manifest.replace(manifest_path)
    return manifest_path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--lag-minutes", type=int, default=5)
    parser.add_argument("--source-git-commit", default=os.environ.get("SOURCE_GIT_COMMIT", ""))
    parser.add_argument("--out-dir", type=Path, default=OUT_DIR)
    args = parser.parse_args()
    with connect() as conn:
        path = export_batch(conn, args.out_dir, args.source_git_commit, args.lag_minutes)
    print(json.dumps({"status": "EXTRACTED", "manifest_name": path.name}) if path else
          json.dumps({"status": "EMPTY", "message": "No changed bookings older than the lag."}))


if __name__ == "__main__":
    main()
