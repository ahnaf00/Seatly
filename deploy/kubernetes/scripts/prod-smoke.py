#!/usr/bin/env python3
import argparse
import json
import ssl
import sys
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, HTTPSHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def journey(base, log):
    # PROD uses Traefik's self-signed default certificate and restricts ingress to approved /32s.
    context = ssl.create_default_context()
    context.check_hostname = False
    context.verify_mode = ssl.CERT_NONE
    opener = build_opener(HTTPSHandler(context=context), NoRedirect())

    def request(path, body=None, headers=None, *, expect_404=False, timeout=10):
        data = None if body is None else json.dumps(body).encode("utf-8")
        req = Request(base + path, data=data, headers=headers or {})
        if data is not None:
            req.add_header("Content-Type", "application/json")
        try:
            with opener.open(req, timeout=timeout) as response:
                if expect_404:
                    raise ValueError(f"{path}: expected HTTP 404, got {response.status}")
                return json.load(response)
        except HTTPError as error:
            error.close()
            if expect_404 and error.code == 404:
                return
            raise ValueError(f"{req.get_method()} {path}: HTTP {error.code}") from error
        except (URLError, OSError) as error:
            raise ValueError(f"{req.get_method()} {path} failed: {error}") from error

    log("PROD ingress")
    for path in ("/health", "/ready", "/metrics", "/internal/test"):
        request(path, expect_404=True)
        log(f"GET {path}: HTTP 404")
    events = request("/api/events")
    log(f"Events listed: {len(events)}")
    if not events:
        raise ValueError("No events available")
    event = events[0]["id"]
    seats = request(f"/api/events/{event}/seats")
    seat = next((s["id"] for s in seats if s["availability"] == "AVAILABLE"), None)
    if seat is None:
        raise ValueError(f"Event {event} has no AVAILABLE seat")
    customer = {"name": "PROD Synthetic Check", "email": "synthetic@example.test"}
    reservation = request("/api/bookings", {"event_id": event, "seat_id": seat, "customer": customer})
    booking = reservation["id"]
    log(f"Reserved event={event} seat={seat} booking={booking}")
    headers = {"Authorization": "Bearer " + reservation["access_token"]}
    checkout = {**headers, "Idempotency-Key": str(uuid.uuid4())}
    path = f"/api/bookings/{booking}"
    body = {"card_token": "tok_visa"}
    paid = request(path + "/checkout", body, checkout)
    repeat = request(path + "/checkout", body, checkout)
    if paid != repeat:
        raise ValueError("Repeated checkout returned a different response")
    if paid["status"] != "CONFIRMED" or paid["payment_status"] != "APPROVED":
        raise ValueError(f"Checkout was not confirmed and approved for booking {booking}")
    log(f"Checkout CONFIRMED payment=APPROVED payment_id={paid['payment_id']}")
    log("Repeated checkout with identical inputs: complete responses equal")
    deadline = time.monotonic() + 45
    while (remaining := deadline - time.monotonic()) > 0:
        ticket = request(path + "/ticket", headers=headers, timeout=min(10, remaining))
        ref = ticket.get("ticket_ref")
        if ref:
            if ticket["booking_id"] != booking:
                raise ValueError("Ticket belongs to a different booking")
            log(f"Ticket {ref}")
            return booking, ref
        time.sleep(max(0, min(1, deadline - time.monotonic())))
    raise ValueError(f"No ticket for booking {booking} within 45 seconds")


def main():
    parser = argparse.ArgumentParser(description="Run the PROD synthetic booking check (PLT-MH1-03).")
    parser.add_argument("base_url")
    parser.add_argument("--evidence", type=Path, default=Path(__file__).resolve().parents[3] / "ci-results/prod")
    args = parser.parse_args()
    url = urlsplit(args.base_url)
    if not args.base_url.startswith("https://") or not url.hostname or url.username is not None:
        parser.error("Supply an HTTPS ingress URL in the form https://<host>")
    if url.path not in ("", "/") or url.query or url.fragment:
        parser.error("Supply the ingress origin without a path, query or fragment")
    print("TLS verification disabled: self-signed Traefik default certificate", flush=True)
    args.evidence.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    with (args.evidence / f"smoke-{stamp}.log").open("x", encoding="utf-8", newline="\n") as evidence:
        booking, ref = journey(args.base_url.rstrip("/"), lambda line: print(line, file=evidence, flush=True))
    print(f"PROD synthetic booking passed: booking {booking}, ticket {ref}")


if __name__ == "__main__":
    try:
        main()
    except KeyError as error:
        sys.exit(f"PROD synthetic booking failed: missing response field {error}")
    except (ValueError, TypeError, AttributeError, IndexError, OSError) as error:
        sys.exit(f"PROD synthetic booking failed: {error}")
