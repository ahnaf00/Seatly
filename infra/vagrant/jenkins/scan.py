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
accepted_keys = set()
triage_errors = []
for number, row in enumerate(triage, 1):
    # Trivy reports an empty fixed version when upstream has no fix.
    if (not required.issubset(row) or not isinstance(row["fixedVersion"], str)
            or not all(isinstance(row[key], str) and row[key].strip() for key in required - {"fixedVersion"})):
        triage_errors.append(f"Incomplete triage record {number}")
        continue
    try:
        expiry = dt.date.fromisoformat(row["dueDate"])
    except ValueError:
        triage_errors.append(f"Invalid due date in triage record {number}")
        continue
    if row["decision"] != "approved" or expiry < today:
        triage_errors.append("Unapproved or expired triage record: " + row["finding"])
        continue
    accepted_keys.add(tuple(row[k] for k in ("service", "finding", "package", "installedVersion", "fixedVersion")))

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
            accepted = key in accepted_keys
            blocked += int(not accepted)
            lines.append(" | ".join([name, result["Target"], vuln["Severity"], *key[1:], "approved" if accepted else "blocked"]))
lines.extend(triage_errors)
lines.append(f"Images scanned: {len(all_results)}. Unapproved findings: {blocked}. Triage errors: {len(triage_errors)}.")
(reports / "trivy-success.json").write_text(json.dumps(all_results) + "\n")
(reports / "trivy-success.txt").write_text("\n".join(lines) + "\n")
print(lines[-1])
raise SystemExit(int(blocked > 0 or bool(triage_errors)))
