import hashlib
import os
from datetime import date, datetime, timezone
from pathlib import Path
from uuid import UUID
from zoneinfo import ZoneInfo

import psycopg

JOB = "orders"
OUT_DIR = Path(__file__).resolve().parent.parent / "out"
DHAKA = ZoneInfo("Asia/Dhaka")
COLUMNS = (
    "id", "event_id", "seat_id", "hold_id", "hold_expires_at", "event_title",
    "event_starts_at", "customer_name", "customer_email", "amount_minor",
    "currency", "status", "payment_id", "payment_status", "confirmed_at",
    "created_at", "updated_at",
)


def connect():
    return psycopg.connect(
        host=os.environ.get("EXPORT_DB_HOST", "127.0.0.1"),
        port=os.environ.get("EXPORT_DB_PORT", "5432"),
        dbname=os.environ.get("EXPORT_DB_NAME", "bookings_db"),
        user="export_ro",
        password=os.environ["EXPORT_DB_PASSWORD"],
        connect_timeout=5,
        options="-c timezone=UTC -c search_path=public",
    )


def watermark(conn):
    return conn.execute(
        "SELECT last_updated_at, last_booking_id FROM export_watermarks WHERE job = %s",
        (JOB,),
    ).fetchone()


def point_to_json(point):
    if point is None:
        return None
    timestamp, booking_id = point
    return {"updated_at": timestamp.astimezone(timezone.utc).isoformat(), "booking_id": str(booking_id)}


def point_from_json(point):
    timestamp = datetime.fromisoformat(point["updated_at"])
    if timestamp.utcoffset() is None:
        raise ValueError("Watermark timestamp must include a time zone")
    return timestamp, UUID(point["booking_id"])


def batch_names(manifest):
    day = date.fromisoformat(manifest["business_date"]).isoformat()
    batch_id = str(UUID(manifest["batch_id"]))
    if day != manifest["business_date"] or batch_id != manifest["batch_id"]:
        raise ValueError("Noncanonical business date or batch ID")
    return day, batch_id


def sha256(content):
    return hashlib.sha256(content).hexdigest()
