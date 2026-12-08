"""Verify the DEV release from its Windows host and write sanitized evidence."""
import argparse
import json
import subprocess
import time
import uuid
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[3]
DEV = ROOT / "deploy/kubernetes/overlays/dev"
NS = "seatly-dev"
KUBE = ["kubectl", "--kubeconfig", str(ROOT / "infra/vagrant/.kube/seatly-dev.yaml"),
        "--namespace", NS, "--request-timeout=180s"]


def kube(*args, stdin=None):
    return subprocess.run([*KUBE, *args], input=stdin, capture_output=True,
                          text=True, encoding="utf-8", check=True).stdout.strip()


def objects(kind):
    return json.loads(kube("get", kind, "-o", "json"))


def http(base, path, body=None, headers=None):
    data = json.dumps(body).encode() if body is not None else None
    req = Request(base + path, data, {"Accept": "application/json",
                  "Content-Type": "application/json", **(headers or {})})
    with urlopen(req, timeout=30) as response:
        return json.load(response)


def save(directory, filename, lines):
    (directory / filename).write_text("\n".join(lines) + "\n", encoding="utf-8")


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def booking_journey(base, evidence):
    events = http(base, "/api/events")
    event = events[0]["id"]
    seats = http(base, f"/api/events/{event}/seats")
    seat = next(s["id"] for s in seats if s["availability"] == "AVAILABLE")
    reservation = http(base, "/api/bookings", {"event_id": event, "seat_id": seat,
                       "customer": {"name": "DEV Verification", "email": "d6@example.test"}})
    booking = reservation["id"]
    headers = {"Authorization": "Bearer " + reservation["access_token"]}
    path = "/api/bookings/" + booking
    checkout = {**headers, "Idempotency-Key": str(uuid.uuid4())}
    body = {"card_token": "tok_visa"}
    paid = http(base, path + "/checkout", body, checkout)
    repeat = http(base, path + "/checkout", body, checkout)
    require(repeat == paid and paid["status"] == "CONFIRMED"
            and paid["payment_status"] == "APPROVED", "Checkout replay mismatch")
    for _ in range(45):
        ticket = http(base, path + "/ticket", headers=headers)
        if ticket.get("ticket_ref"):
            break
        time.sleep(1)
    require(ticket.get("ticket_ref") and ticket["booking_id"] == booking, "Ticket missing")
    save(evidence, "journey-1.log", [f"Windows ingress {base}", f"Events listed: {len(events)}",
         f"Reserved event={event} seat={seat} booking={booking}",
         f"Checkout {paid['status']} payment={paid['payment_status']} payment_id={paid['payment_id']}",
         "Repeated checkout with identical inputs: complete responses equal",
         f"Ticket {ticket['ticket_ref']}"])
    return path, headers, paid, ticket


def db_query(database, sql):
    return kube("exec", "postgres-0", "--", "psql", "-XAt", "-v", "ON_ERROR_STOP=1",
                "-U", "postgres", "-d", database, "-c", sql)


def counts():
    ids = db_query("bookings_db", "SELECT id FROM bookings ORDER BY id").splitlines()
    # The worker ACL permits EXISTS on ticket keys. Check every booking without granting SCAN.
    script = """import os, sys, redis
r = redis.Redis(host=os.environ['REDIS_HOST'], username=os.environ['REDIS_USERNAME'],
                password=os.environ['REDIS_PASSWORD'])
print(sum(r.exists('ticket:' + key.strip()) for key in sys.stdin if key.strip()))"""
    tickets = kube("exec", "-i", "deployment/ticket-worker", "--", "python", "-c", script,
                   stdin="\n".join(ids))
    payments = db_query("payments_db", "SELECT count(*) FROM payments")
    return {"bookings": len(ids), "payments": int(payments), "tickets": int(tickets)}


def persistence(base, evidence, journey):
    path, headers, paid, ticket = journey
    before = counts()
    lines = [f"Before: {before}"]
    for db in ("postgres", "redis"):
        pod = db + "-0"
        old = objects("pod/" + pod)["metadata"]["uid"]
        kube("delete", "pod", pod, "--wait=true", "--timeout=120s")
        kube("rollout", "status", "statefulset/" + db, "--timeout=180s")
        kube("wait", "--for=condition=Ready", "pod/" + pod, "--timeout=180s")
        new = objects("pod/" + pod)["metadata"]["uid"]
        require(old != new, f"{pod} was not replaced")
        lines.append(f"{pod} replaced: {old} -> {new}, Ready")
    kube("rollout", "status", "deployment/ticket-worker", "--timeout=120s")
    current = http(base, path, headers=headers)
    result = http(base, path + "/ticket", headers=headers)
    require(current["id"] == paid["id"] and current["status"] == paid["status"]
            and current["payment_id"] == paid["payment_id"] and result == ticket,
            "Stored booking or ticket changed")
    after = counts()
    require(before == after, "Record counts changed")
    lines += [f"After: {after}", f"Same confirmed booking {current['id']}, ticket {result['ticket_ref']}",
              kube("get", "pods", "-o", "custom-columns=POD:.metadata.name,RESTARTS:.status.containerStatuses[*].restartCount")]
    save(evidence, "persistence.log", lines)


def isolation(base, evidence):
    lines = []
    for source, denied in [("EVENTS", "bookings_db"), ("BOOKINGS", "payments_db"), ("PAYMENTS", "events_db")]:
        cmd = f"""export PGPASSWORD="${source}_DB_PASSWORD"
psql -w -h postgres -U "${source}_DB_USER" -d "${source}_DATABASE" -Atc 'SELECT 1' >/dev/null || exit 2
msg=$(psql -w -h postgres -U "${source}_DB_USER" -d {denied} -Atc 'SELECT 1' 2>&1) && exit 3
case "$msg" in *"permission denied for database"*) echo "CONNECT denied";; *) exit 4;; esac"""
        lines.append(f"{source} login, own DB succeeds, {denied}: " + kube("exec", "postgres-0", "--", "sh", "-ec", cmd))
    ip = objects("svc/postgres")["spec"]["clusterIP"]
    # Supply a numeric address so DNS failure cannot masquerade as policy enforcement.
    kube("exec", "deployment/booking-service", "--", "php", "-r",
         f"exit(is_resource(fsockopen('{ip}',5432,$errno,$errstr,3)) ? 0 : 1);")
    result = kube("exec", "deployment/seatly-web", "--", "sh", "-ec",
                  f"command -v nc >/dev/null; if nc -w 3 {ip} 5432 </dev/null; then exit 1; fi; echo blocked")
    lines.append("Booking API to PostgreSQL connected; web to same address: " + result)
    for path in ("/health", "/ready", "/metrics", "/internal/test", "/stub_status", "/api/unknown"):
        try:
            with urlopen(base + path, timeout=10) as response:
                raise RuntimeError(f"Public {path} returned {response.status}")
        except HTTPError as error:
            require(error.code == 404, f"{path}: {error.code}")
            lines.append(f"GET {path} -> 404")
    save(evidence, "isolation.log", lines)


def digests(evidence):
    rev = (DEV / "release/revision.env").read_text().strip().split("=", 1)[1]
    lines = ["Image build commit " + rev]
    for pod in objects("pods")["items"]:
        containers = {c["name"]: c for c in pod["spec"]["containers"]}
        for status in pod["status"].get("containerStatuses", []):
            image = containers[status["name"]]["image"]
            repo, expected = image.split("@")
            actual = status["imageID"].split("@")[-1]
            if repo.startswith("192.168.56.10:5000/"):
                host, name = repo.split("/", 1)
                req = Request(f"http://{host}/v2/{name}/manifests/{rev}", method="HEAD",
                              headers={"Accept": "application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"})
                with urlopen(req, timeout=10) as result:
                    require(result.headers["Docker-Content-Digest"] == expected, "Registry digest mismatch")
            require(actual == expected, f"Runtime digest mismatch for {pod['metadata']['name']}: {actual} vs {expected}")
            lines.append(f"{pod['metadata']['name']} declared={image} runtime={status['imageID']}")
    save(evidence, "digests.txt", lines)


def resources(evidence):
    totals = [0, 0, 0, 0]
    declared = [0, 0, 0, 0]
    lines = []
    for workload in objects("deploy,sts,cronjob,job")["items"]:
        kind = workload["kind"]
        if kind == "Job" and not workload["metadata"]["name"].startswith(("migrate-", "seed-")):
            continue
        spec = workload["spec"]
        pod = spec["jobTemplate"]["spec"]["template"] if kind == "CronJob" else spec["template"]
        group = "release" if kind == "Job" else "cron" if kind == "CronJob" else "steady"
        for c in pod["spec"]["containers"]:
            vals = []
            for key in ("requests", "limits"):
                q = c["resources"][key]
                cpu = q["cpu"]
                vals.extend([int(cpu[:-1]) if cpu.endswith("m") else int(cpu)*1000,
                             int(q["memory"].removesuffix("Mi"))])
            lines.append(f"{group} {workload['metadata']['name']} request/limit (mCPU, Mi): {vals}")
            declared = [a + b * spec.get("replicas", 1) for a, b in zip(declared, vals)]
            if group != "release":
                totals = [a + b * spec.get("replicas", 1) for a, b in zip(totals, vals)]
    lines += [f"Steady + one cron slot (mCPU, Mi request; mCPU, Mi limit): {totals}",
              f"All declarations including four serial release Jobs: {declared}",
              "Each serial release job adds 25m/48Mi requests and 300m/128Mi limits.",
              kube("top", "pods"), kube("top", "node")]
    save(evidence, "resources.txt", lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    args = parser.parse_args()
    evidence = args.evidence.resolve()
    require(not evidence.is_relative_to(ROOT), "Evidence must be outside the repository")
    evidence.mkdir(parents=True, exist_ok=True)
    base = args.base_url.rstrip("/")
    journey = booking_journey(base, evidence)
    persistence(base, evidence, journey)
    isolation(base, evidence)
    name = "expire-holds-manual"
    kube("delete", "job", name, "--ignore-not-found")
    kube("create", "job", "--from=cronjob/expire-holds", name)
    kube("wait", "--for=condition=complete", "job/"+name, "--timeout=120s")
    save(evidence, "hold-expiry.log", [kube("logs", "job/"+name)])
    save(evidence, "k8s-objects.txt", [kube("get", "pods,svc,ingress,pvc,cronjob,jobs,networkpolicy", "-o", "wide")])
    digests(evidence)
    resources(evidence)
    bearer = journey[1]["Authorization"].split(" ", 1)[1].encode()
    for path in evidence.iterdir():
        if path.is_file():
            require(bearer not in path.read_bytes(), "Booking credential found in evidence")
    print("Verified checkout, replay, persistence, isolation, expiry, digests and resources.")


if __name__ == "__main__":
    main()
