import json
from http.client import HTTPConnection
from threading import Event, Thread
from xml.etree import ElementTree

import fakeredis
import pytest
import redis

from management import management_server
from worker import Worker, ticket_reference


BOOKING = "01234567-89ab-4cde-8fab-0123456789ab"
FIELDS = {
    "booking_id": BOOKING, "type": "booking.confirmed", "schema_version": "1",
    "confirmed_at": "2026-01-01T00:00:00Z", "correlation_id": "checkout-123",
}


@pytest.fixture
def worker(monkeypatch):
    monkeypatch.setenv("TICKET_HMAC_KEY", "a" * 32)
    monkeypatch.setenv("REDIS_PASSWORD", "worker-test-password")
    return Worker(fakeredis.FakeRedis(decode_responses=True))


def deliver(worker, fields):
    worker.ensure_group()
    entry = worker.client.xadd(worker.stream, fields)
    worker.client.xreadgroup(worker.group, worker.consumer, {worker.stream: ">"})
    worker.process(entry, fields)


@pytest.fixture
def get(worker):
    with management_server(worker, 0, "127.0.0.1") as server:
        thread = Thread(target=server.serve_forever)
        thread.start()

        def request(path):
            client = HTTPConnection(*server.server_address, timeout=10)
            try:
                client.request("GET", path, headers={"X-Correlation-Id": "http-test"})
                response = client.getresponse()
                assert response.getheader("X-Correlation-Id") == "http-test"
                content = response.read()
                if "json" in response.getheader("Content-Type"):
                    content = json.loads(content)
                return response.status, content
            finally:
                client.close()

        try:
            yield request
        finally:
            server.shutdown()
            thread.join()


@pytest.mark.parametrize("key", [None, "short", "a" * 31])
def test_key_required(monkeypatch, key):
    monkeypatch.delenv("TICKET_HMAC_KEY", raising=False)
    if key is not None:
        monkeypatch.setenv("TICKET_HMAC_KEY", key)
    with pytest.raises(ValueError, match="32 bytes"):
        Worker(None)


def test_hmac_vector():
    assert ticket_reference(b"a" * 32, BOOKING) == "TKT-PHHG5LAPY3XII4ZJXLVT"


def test_replay_and_logs(worker, capsys):
    deliver(worker, FIELDS)
    ticket = worker.client.hgetall("ticket:" + BOOKING)
    deliver(worker, FIELDS)
    assert worker.client.hgetall("ticket:" + BOOKING) == ticket
    assert set(ticket) == {"ticket_ref", "issued_at"}
    assert worker.client.ttl("ticket:" + BOOKING) == -1
    assert worker.registry.get_sample_value("tickets_issued_total") == 1
    assert worker.registry.get_sample_value("messages_processed_total", {"result": "duplicate"}) == 1
    logs = capsys.readouterr().out
    assert worker.key.decode() not in logs and ticket["ticket_ref"] not in logs
    assert "worker-test-password" not in logs
    record, = [json.loads(line) for line in logs.splitlines()]
    assert record["msg"] == "confirmation sent"
    assert record["correlation_id"] == FIELDS["correlation_id"] and record["booking_id"] == BOOKING


def test_recover_own_pending_before_new_work(worker, monkeypatch):
    ack = worker.client.xack
    key = "ticket:" + BOOKING

    def interrupt_ack(*args):
        assert set(worker.client.hgetall(key)) == {"ticket_ref", "issued_at"}
        raise redis.ConnectionError("connection lost before acknowledgement")

    monkeypatch.setattr(worker.client, "xack", interrupt_ack)
    with pytest.raises(redis.ConnectionError):
        deliver(worker, FIELDS)
    first = worker.client.hgetall(key)
    assert worker.client.xpending(worker.stream, worker.group)["pending"] == 1
    new_entry = worker.client.xadd(worker.stream, {**FIELDS, "type": "unknown"})
    seen = []
    stop = Event()

    def record_ack(stream, group, entry):
        seen.append(entry)
        if entry == new_entry:
            stop.set()
        return ack(stream, group, entry)

    monkeypatch.setattr(worker.client, "xack", record_ack)
    thread = Thread(target=worker.consume, args=(stop,), daemon=True)
    thread.start()
    thread.join(timeout=10)
    stop.set()
    assert not thread.is_alive()
    assert len(seen) == 2 and seen[-1] == new_entry
    assert worker.client.hgetall(key) == first
    assert worker.client.xpending(worker.stream, worker.group)["pending"] == 0


@pytest.mark.parametrize("override", [{"type": "other"}, {"schema_version": "2"}, {"booking_id": "bad"}])
def test_invalid_messages(worker, override):
    deliver(worker, {**FIELDS, **override})
    assert worker.client.xpending(worker.stream, worker.group)["pending"] == 0
    assert worker.registry.get_sample_value("messages_processed_total", {"result": "invalid"}) == 1
    assert worker.client.keys("ticket:*") == []


def test_lookup(worker, get):
    path = "/internal/tickets/"
    for target, expected in [("bad", 400), (BOOKING + "-", 400), (BOOKING, 404)]:
        status, body = get(path + target)
        assert status == body["status"] == expected
        assert body["correlation_id"] == "http-test"
    worker.client.hset("ticket:" + BOOKING, "ticket_ref", ticket_reference(worker.key, BOOKING))
    assert get(path + BOOKING)[0] == 404  # Concurrent read between the two writes.
    deliver(worker, FIELDS)
    status, ticket = get(path + BOOKING)
    assert status == 200 and set(ticket) == {"ticket_ref", "issued_at", "qr_svg"}
    assert ElementTree.fromstring(ticket["qr_svg"]).tag == "{http://www.w3.org/2000/svg}svg"


def test_management(worker, get):
    assert get("/health")[0] == 200
    assert get("/ready")[0] == 503
    worker.ensure_group()
    assert get("/ready")[0] == 200
    deliver(worker, FIELDS)
    status, metrics = get("/metrics")
    assert status == 200
    for sample in [b"tickets_issued_total 1.0", b"ticket_issue_latency_seconds_count 1.0",
                   b"stream_group_pending 0.0", b"stream_group_lag", b"http_requests_total"]:
        assert sample in metrics
