import io
import json
import sys
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import redis
import segno
from prometheus_client import CONTENT_TYPE_LATEST, generate_latest

from worker import canonical_id


def management_server(worker, port, host="0.0.0.0"):
    class Server(ThreadingHTTPServer):
        def handle_error(self, request, client_address):
            if isinstance(sys.exception(), (BrokenPipeError, ConnectionResetError)):
                return  # A probe or caller can close the socket before the response.
            worker.log("error", "management request failed")

    class Handler(BaseHTTPRequestHandler):
        timeout = 10

        def log_message(self, *args):
            pass  # The request target and headers may contain customer data.

        def respond(self, status, body, content_type="application/json"):
            if not isinstance(body, bytes):
                body = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Correlation-Id", self.correlation)
            self.end_headers()
            self.wfile.write(body)
            worker.requests.labels(self.route, str(status)).inc()

        def problem(self, status, detail):
            self.respond(status, {
                "type": "about:blank", "title": HTTPStatus(status).phrase, "status": status,
                "detail": detail, "correlation_id": self.correlation,
            }, "application/problem+json")

        def do_GET(self):
            self.correlation = worker.correlation_id(self.headers.get("X-Correlation-Id"))
            path = self.path.partition("?")[0]
            self.route = path if path in ("/health", "/ready", "/metrics") else "unmatched"
            try:
                if path == "/health":
                    self.respond(200, {"status": "ok"})
                elif path == "/ready":
                    if worker.client.ping() and worker.group_info():
                        self.respond(200, {"status": "ready"})
                    else:
                        self.problem(503, "Ticket consumer group unavailable.")
                elif path == "/metrics":
                    try:
                        group = worker.group_info() or {}
                    except redis.RedisError:
                        group = {}
                    lag = group.get("lag")
                    worker.lag.set(lag if lag is not None else float("nan"))
                    worker.pending.set(group.get("pending", float("nan")))
                    self.respond(200, generate_latest(worker.registry), CONTENT_TYPE_LATEST)
                elif path.startswith("/internal/tickets/"):
                    self.route = "/internal/tickets/{booking_id}"
                    self.lookup(path.removeprefix("/internal/tickets/"))
                else:
                    self.problem(404, "Route not found.")
            except redis.RedisError:
                self.problem(503, "Ticket store unavailable.")

        def lookup(self, value):
            booking_id = canonical_id(value)
            if not booking_id:
                self.problem(400, "A booking UUID is required.")
                return
            ticket = worker.client.hgetall("ticket:" + booking_id)
            if not ticket.get("ticket_ref") or not ticket.get("issued_at"):
                self.problem(404, "Ticket has not been issued.")
                return
            svg = io.BytesIO()
            segno.make_qr(ticket["ticket_ref"]).save(svg, kind="svg", xmldecl=False, scale=4)
            self.respond(200, {"ticket_ref": ticket["ticket_ref"], "issued_at": ticket["issued_at"],
                               "qr_svg": svg.getvalue().decode("utf-8")})

    return Server((host, port), Handler)
