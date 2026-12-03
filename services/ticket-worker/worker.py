import base64
import hashlib
import hmac
import json
import logging
import os
import re
import socket
from datetime import UTC, datetime
from uuid import UUID, uuid4

import redis
from prometheus_client import CollectorRegistry, Counter, Gauge, Histogram


def canonical_id(value):
    if not isinstance(value, str):
        return None
    try:
        canonical = str(UUID(value))
    except ValueError:
        return None
    return canonical if canonical == value.lower() else None


def ticket_reference(key, booking_id):
    digest = hmac.digest(key, booking_id.encode("ascii"), hashlib.sha256)
    return "TKT-" + base64.b32encode(digest).decode("ascii")[:20]


class Worker:
    def __init__(self, client):
        self.client = client
        self.key = os.environ.get("TICKET_HMAC_KEY", "").encode()
        if len(self.key) < 32:
            raise ValueError("TICKET_HMAC_KEY must contain at least 32 bytes")
        self.stream = os.getenv("STREAM", "seatly:booking.confirmed")
        self.group = os.getenv("GROUP", "tickets")
        self.consumer = os.getenv("CONSUMER_NAME") or "ticket-worker-" + socket.gethostname()
        self.log_level = logging.getLevelNamesMapping()[os.getenv("LOG_LEVEL", "info").upper()]
        self.log_fields = {
            "service": os.getenv("SERVICE_NAME", "ticket-worker"),
            "env": os.getenv("APP_ENV", "local"),
            "revision": os.getenv("APP_REVISION", "dev"),
        }
        self.registry = CollectorRegistry()
        self.messages = Counter("messages_processed", "Acknowledged deliveries", ["result"], registry=self.registry)
        self.issued = Counter("tickets_issued", "New ticket records issued", registry=self.registry)
        self.latency = Histogram("ticket_issue_latency_seconds", "Time from confirmation to issuance",
                                 buckets=(0.1, 0.5, 1, 2, 5, 10, 30, 60, 300), registry=self.registry)
        self.requests = Counter("http_requests", "Management GET requests", ["route", "status"], registry=self.registry)
        self.lag = Gauge("stream_group_lag", "Entries awaiting delivery", registry=self.registry)
        self.pending = Gauge("stream_group_pending", "Delivered entries awaiting acknowledgement", registry=self.registry)

    def correlation_id(self, supplied):
        if supplied and re.fullmatch(r"[A-Za-z0-9._-]{1,128}", supplied):
            if ("TKT-" not in supplied and self.key not in supplied.encode()
                    and not (os.getenv("REDIS_PASSWORD") and os.environ["REDIS_PASSWORD"] in supplied)):
                return supplied
        return str(uuid4())

    def log(self, level, msg, correlation_id=None, **fields):
        if logging.getLevelNamesMapping()[level.upper()] >= self.log_level:
            print(json.dumps({
                **self.log_fields, "ts": datetime.now(UTC).isoformat(), "level": level,
                "msg": msg, "correlation_id": correlation_id or str(uuid4()), **fields,
            }), flush=True)

    def ensure_group(self):
        try:
            self.client.xgroup_create(self.stream, self.group, id="$", mkstream=True)
        except redis.ResponseError as error:
            if not str(error).startswith("BUSYGROUP"):
                raise

    def group_info(self):
        return next((g for g in self.client.xinfo_groups(self.stream) if g["name"] == self.group), None)

    def process(self, entry_id, fields):
        fields = fields or {}  # A pending entry may have been trimmed from the stream.
        booking_id = canonical_id(fields.get("booking_id"))
        correlation_id = self.correlation_id(fields.get("correlation_id"))
        if fields.get("type") != "booking.confirmed" or fields.get("schema_version") != "1" or not booking_id:
            result = "invalid"
            self.log("error", "invalid confirmation", correlation_id)
        else:
            key = "ticket:" + booking_id
            issued_at = datetime.now(UTC)
            self.client.hset(key, "ticket_ref", ticket_reference(self.key, booking_id))
            created = self.client.hsetnx(key, "issued_at", issued_at.isoformat())
            result = "duplicate"
            if created:
                result = "issued"
                self.issued.inc()
                try:
                    confirmed_at = datetime.fromisoformat(fields.get("confirmed_at", ""))
                    self.latency.observe(max(0, (issued_at - confirmed_at).total_seconds()))
                except (ValueError, TypeError):
                    self.log("warning", "missing or invalid confirmation timestamp", correlation_id, booking_id=booking_id)
                self.log("info", "confirmation sent", correlation_id, booking_id=booking_id)
        self.client.xack(self.stream, self.group, entry_id)
        self.messages.labels(result).inc()

    def consume(self, stop):
        while not stop.is_set():
            try:
                self.ensure_group()
                position = "0"
                while not stop.is_set():
                    streams = self.client.xreadgroup(
                        self.group, self.consumer, {self.stream: position},
                        count=10, block=5000 if position == ">" else None,
                    )
                    entries = streams[0][1] if streams else []
                    if not entries:
                        position = ">"
                    for entry_id, fields in entries:
                        if stop.is_set():
                            return
                        self.process(entry_id, fields)
            except redis.RedisError:
                self.log("error", "Redis operation failed, retrying pending deliveries")
                stop.wait(1)
