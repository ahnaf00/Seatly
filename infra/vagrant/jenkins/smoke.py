"""Check the booking journey and trace the release to the running application pods."""
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
from urllib.request import Request, urlopen

root = Path.cwd()
release = root / "deploy/kubernetes/overlays/dev/release"
out = root / "ci-results/smoke"
out.mkdir(parents=True, exist_ok=True)
verify = runpy.run_path(str(root / "deploy/kubernetes/scripts/verify-dev.py"))
verify["booking_journey"]("http://192.168.56.10", out)
records = json.loads((release / "digest-record.json").read_text())
pods = json.loads(subprocess.check_output(["kubectl", "-n", "seatly-dev", "get", "pods", "-o", "json"]))["items"]
revision = subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], text=True).strip()
lines = ["Sources: git rev-parse HEAD; registry GET /v2/<repository>/manifests/<revision>;",
         "sha256sum release/manifests/<service>.json; kubectl -n seatly-dev get pods -o json"]
seen = set()
for record in records:
    name = record["service"]
    repo = record["repository"]
    digest = record["digest"]
    manifest = (release / "manifests" / (name + ".json")).read_bytes()
    archived = "sha256:" + hashlib.sha256(manifest).hexdigest()
    request = Request("http://" + repo.split("/")[0] + "/v2/" + repo.split("/", 1)[1]
                      + "/manifests/" + revision, headers={"Accept": json.loads(manifest)["mediaType"]})
    with urlopen(request, timeout=15) as response:
        registered = response.headers["Docker-Content-Digest"]
    if archived != digest or registered != digest or record["commit"] != os.environ["SEATLY_COMMIT"] or record["build"] != os.environ["BUILD_NUMBER"]:
        raise ValueError("Release record mismatch for " + name)
    apps = {"booking-service", "booking-relay"} if name == "booking-service" else {name}
    for pod in pods:
        labels = pod["metadata"].get("labels", {})
        app = labels.get("app.kubernetes.io/name")
        if app not in apps or pod["status"]["phase"] != "Running" or pod["metadata"].get("deletionTimestamp"):
            continue
        if labels.get("seatly/revision") != revision:
            raise ValueError("Stale pod " + pod["metadata"]["name"])
        statuses = {s["name"]: s for s in pod["status"].get("containerStatuses", [])}
        matched = False
        for c in pod["spec"]["containers"]:
            status = statuses.get(c["name"], {})
            actual = status.get("imageID", "").split("@")[-1]
            declared = c["image"].split("@")[-1]
            if not status.get("ready") or actual != declared:
                raise ValueError("Pod image or readiness mismatch: " + pod["metadata"]["name"])
            if c["image"] == repo + "@" + digest:
                matched = True
                lines.append(f"{record['commit']} -> build {record['build']} -> {repo}@{registered} -> archived {archived} -> {pod['metadata']['name']} {status['imageID']} revision={revision}")
        if not matched:
            raise ValueError("Expected application image missing: " + app)
        seen.add(app)
if seen != {"booking-service", "booking-relay", "event-service", "payment-service", "ticket-worker", "seatly-web"}:
    raise ValueError("Missing running workload in digest trace")
(out / "trace.txt").write_text("\n".join(lines) + "\n")
print("Booking journey passed. Verified five manifest digests across six running workloads.")
