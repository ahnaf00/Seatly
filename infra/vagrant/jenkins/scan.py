"""Scan exactly the local images built in this workspace and evaluate approved triage."""
import datetime as dt
import json
from pathlib import Path
import subprocess

release = Path("deploy/kubernetes/overlays/dev/release")
reports = Path("ci-results/trivy")
reports.mkdir(parents=True, exist_ok=True)
triage = json.loads(Path("infra/vagrant/jenkins/triage.json").read_text())
today = dt.datetime.now(dt.timezone.utc).date()
required = {"service", "finding", "package", "installedVersion", "fixedVersion", "decision",
            "owner", "dueDate", "evidence", "exposure", "compensatingControl"}
for row in triage:
    if not required.issubset(row) or not all(row[key] for key in required):
        raise ValueError("Incomplete triage record")
    if row["decision"] != "approved" or dt.date.fromisoformat(row["dueDate"]) < today:
        raise ValueError("Unapproved or expired triage record: " + row["finding"])

all_results = {}
lines = ["SERVICE | TARGET | SEVERITY | FINDING | PACKAGE | INSTALLED | FIXED | DECISION"]
blocked = 0
for name in ("event-service", "booking-service", "payment-service", "ticket-worker", "seatly-web"):
    image = (release / (name + ".id")).read_text().strip()
    path = reports / (name + ".json")
    subprocess.run(["trivy", "image", "--image-src", "docker", "--scanners", "vuln",
                    "--severity", "HIGH,CRITICAL", "--no-progress", "--format", "json",
                    "--output", str(path), image], check=True)
    report = json.loads(path.read_text())
    if report.get("Metadata", {}).get("ImageID") != image:
        raise ValueError("Scan did not identify built image " + name)
    all_results[name] = report
    for result in report.get("Results", []):
        for vuln in result.get("Vulnerabilities", []):
            key = (name, vuln["VulnerabilityID"], vuln["PkgName"], vuln["InstalledVersion"], vuln.get("FixedVersion", ""))
            accepted = any(tuple(row[k] for k in ("service", "finding", "package", "installedVersion", "fixedVersion")) == key for row in triage)
            blocked += int(not accepted)
            lines.append(" | ".join([name, result["Target"], vuln["Severity"], *key[1:], "approved" if accepted else "blocked"]))
lines.append(f"Images scanned: {len(all_results)}. Unapproved findings: {blocked}.")
(reports / "trivy-success.json").write_text(json.dumps(all_results) + "\n")
(reports / "trivy-success.txt").write_text("\n".join(lines) + "\n")
print(lines[-1])
raise SystemExit(int(blocked > 0))
