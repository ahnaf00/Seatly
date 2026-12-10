#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

fail() { printf '%s\n' "$*" >&2; exit 1; }
root=$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)
cd "$root"
overlay=deploy/kubernetes/overlays/prod
release=$overlay/release
[[ -s $release/kustomization.yaml && -s $release/revision.env ]] ||
  fail 'Run prod-release.sh on the DEV VM first.'
revision=$(sed -n 's/\r$//;s/^APP_REVISION=//p' "$release/revision.env")
[[ $revision =~ ^[a-f0-9]{7,40}$ ]] || fail 'Invalid APP_REVISION in the PROD release.'
[[ -n ${SEATLY_RELEASE_TAG:-} ]] || fail 'SEATLY_RELEASE_TAG is required.'
[[ -f ${SEATLY_KUBECONFIG:-} && -r ${SEATLY_KUBECONFIG:-} ]] ||
  fail 'SEATLY_KUBECONFIG must name a readable kubeconfig file.'
dry_run=${SEATLY_DRY_RUN:-0}
[[ $dry_run == 0 || $dry_run == 1 ]] || fail 'SEATLY_DRY_RUN must be 0 or 1.'
tag=$SEATLY_RELEASE_TAG

tmp=$(mktemp -d)
jobs=(migrate-event migrate-booking migrate-payment seed-events)
cleanup() {
  local file name
  for file in app.yaml app.json jobs.json pods.json; do
    rm -f -- "$tmp/$file"
  done
  for name in "${jobs[@]}"; do
    rm -f -- "$tmp/job-$name.json"
  done
  rmdir -- "$tmp"
}
trap cleanup EXIT
k() { kubectl --kubeconfig "$SEATLY_KUBECONFIG" --request-timeout=60s -n seatly-prod "$@"; }

allowed=$(k auth can-i create deployments.apps | tr -d '\r') && [[ $allowed == yes ]] ||
  fail 'Preflight failed: create deployments.apps must return yes.'
# A denied can-i normally returns exit status 1 along with its answer.
rc=0
allowed=$(k auth can-i get secrets | tr -d '\r') || rc=$?
[[ $allowed != yes ]] || fail 'Refusing deployment: an over-privileged credential was supplied.'
[[ $allowed == no && $rc -le 1 ]] || fail 'Preflight failed: get secrets must return no.'
if [[ $dry_run == 1 ]]; then
  for permission in 'create jobs.batch' 'delete jobs.batch' 'patch cronjobs.batch' 'get pods'; do
    read -r verb resource <<< "$permission"
    allowed=$(k auth can-i "$verb" "$resource" | tr -d '\r') && [[ $allowed == yes ]] ||
      fail "Preflight failed: $permission must return yes."
  done
fi

template='{{range .items}}{{with index .spec.template.metadata.labels "seatly/revision"}}{{.}}{{"\n"}}{{end}}{{end}}'
live=$(k get deployments -o go-template="$template" | tr -d '\r' | sort -u | paste -sd, -)
printf 'Live revision(s): %s\nRequested revision %s (tag %s)\n' "${live:-none}" "$revision" "$tag"

# kubectl versions can render either a List or a stream of JSON objects.
render_list() {
  k create --dry-run=client -o json -k "$1" > "$2"
  python3 - "$2" <<'PY'
import json
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as source:
    data = source.read().strip()
decoder = json.JSONDecoder()
items = []
while data:
    obj, end = decoder.raw_decode(data)
    items.extend(obj["items"] if obj["kind"] == "List" else [obj])
    data = data[end:].lstrip()
if not items:
    sys.exit("Empty manifest render")
for item in items:
    if item["kind"] in {"Secret", "Namespace", "ServiceAccount", "Role", "RoleBinding",
                        "ClusterRole", "ClusterRoleBinding", "List"}:
        sys.exit("Forbidden resource kind: " + item["kind"])
    if item["metadata"].get("namespace") != "seatly-prod":
        sys.exit("Rendered resource outside seatly-prod")
with open(path, "w", encoding="utf-8", newline="\n") as output:
    json.dump({"apiVersion": "v1", "kind": "List", "items": items}, output)
PY
}

extract_job() {
  python3 - "$tmp/jobs.json" "$1" "$dry_run" "$2" <<'PY'
import json
import sys

source, name, dry_run, output = sys.argv[1:]
with open(source, encoding="utf-8") as stream:
    matches = [obj for obj in json.load(stream)["items"]
               if obj["kind"] == "Job" and obj["metadata"]["name"] == name]
if len(matches) != 1:
    sys.exit(f"Expected exactly one Job named {name}, found {len(matches)}")
job = matches[0]
if dry_run == "1":
    job["metadata"]["name"] = name + "-dry-run"
    spec = job["spec"]
    spec.pop("selector", None)
    for metadata in (job["metadata"], spec["template"].get("metadata", {})):
        labels = metadata.get("labels", {})
        for key in ("job-name", "batch.kubernetes.io/job-name",
                    "controller-uid", "batch.kubernetes.io/controller-uid"):
            labels.pop(key, None)
with open(output, "w", encoding="utf-8", newline="\n") as stream:
    json.dump(job, stream)
PY
}

kubectl kustomize "$overlay" > "$tmp/app.yaml"
render_list "$overlay" "$tmp/app.json"
if [[ $dry_run == 1 ]]; then
  k apply --dry-run=server -f "$tmp/app.json"
  render_list "$overlay/jobs" "$tmp/jobs.json"
  for name in "${jobs[@]}"; do
    manifest=$tmp/job-$name.json
    extract_job "$name" "$manifest"
    k create --dry-run=server -f "$manifest"
  done
  k patch cronjob expire-holds --type=merge -p '{"spec":{"suspend":false}}' --dry-run=server
  printf 'PROD dry run passed for %s (%s): nothing was changed.\n' "$revision" "$tag"
  exit 0
fi
k apply -f "$tmp/app.json"
for db in postgres redis; do
  k rollout status "statefulset/$db" --timeout=5m
done
render_list "$overlay/jobs" "$tmp/jobs.json"
for name in "${jobs[@]}"; do
  manifest=$tmp/job-$name.json
  extract_job "$name" "$manifest"
  k delete job "$name" --ignore-not-found --wait=true
  k create -f "$manifest"
  if ! k wait --for=condition=complete "job/$name" --timeout=4m; then
    k logs "job/$name" --tail=50 >&2 || true
    fail "Job $name did not complete."
  fi
done
k patch cronjob expire-holds --type=merge -p '{"spec":{"suspend":false}}'
for name in event-service booking-service booking-relay payment-service ticket-worker seatly-web; do
  k rollout status "deployment/$name" --timeout=5m
done

k get pods -o json > "$tmp/pods.json"
mkdir -p ci-results/prod
evidence=$root/ci-results/prod/deploy-$revision.txt
python3 - "$tmp/pods.json" "$release/kustomization.yaml" "$revision" "$evidence" <<'PY'
import json
import os
import re
import sys
from datetime import datetime, timezone

pods_path, release_path, revision, evidence_path = sys.argv[1:]
services = {"event-service", "booking-service", "payment-service", "ticket-worker", "seatly-web"}
images = {}
with open(release_path, encoding="ascii") as source:
    in_images = False
    name = None
    for line in source:
        if not line[:1].isspace():
            in_images = line.strip() == "images:"
            continue
        if not in_images:
            continue
        key, _, value = line.strip().partition(":")
        value = value.strip()
        if key == "- name":
            name = value
            if name in services:
                if name in images:
                    sys.exit(f"Duplicate release image for {name}")
                images[name] = {}
        elif name in services and key in {"newName", "digest"}:
            images[name][key] = value

expected = {}
for name in sorted(services):
    image = images.get(name, {})
    if not image.get("newName") or not re.fullmatch(r"sha256:[0-9a-f]{64}", image.get("digest", "")):
        sys.exit(f"Incomplete release image for {name}")
    expected[name] = image["newName"] + "@" + image["digest"]
expected["booking-relay"] = expected["booking-service"]

with open(pods_path, encoding="utf-8") as source:
    pods = json.load(source)["items"]
seen = set()
rows = []
for pod in pods:
    meta, status = pod["metadata"], pod.get("status", {})
    labels = meta.get("labels", {})
    app = labels.get("app.kubernetes.io/name")
    if app not in expected or status.get("phase") != "Running" or meta.get("deletionTimestamp"):
        continue
    pod_name = meta["name"]
    if labels.get("seatly/revision") != revision:
        sys.exit(f"{pod_name}: incorrect revision")
    containers = {c["name"]: c["image"] for c in pod["spec"]["containers"]}
    statuses = {c["name"]: c for c in status.get("containerStatuses", [])}
    if containers.get(app) != expected[app]:
        sys.exit(f"{pod_name}: application image differs from release")
    if containers.keys() != statuses.keys():
        sys.exit(f"{pod_name}: container status names differ from spec")
    for name, image in containers.items():
        container = statuses[name]
        image_id = container.get("imageID", "")
        _, at, digest = image.rpartition("@")
        if not container.get("ready"):
            sys.exit(f"{pod_name}/{name}: container is not ready")
        if not at or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
            sys.exit(f"{pod_name}/{name}: spec image lacks a pinned digest")
        if image_id.rsplit("@", 1)[-1] != digest:
            sys.exit(f"{pod_name}/{name}: running digest differs from pinned image")
        rows.append(f"{pod_name}\t{name}\t{image}\t{image_id}")
    seen.add(app)
if missing := expected.keys() - seen:
    sys.exit("Missing running pods for " + ", ".join(sorted(missing)))
timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with open(evidence_path, "w", encoding="utf-8", newline="\n") as output:
    output.write(f"Revision {revision} (tag {os.environ['SEATLY_RELEASE_TAG']}) {timestamp}\n")
    output.write("pod\tcontainer\tspec image\timageID\n")
    output.writelines(row + "\n" for row in sorted(rows))
PY
printf 'PROD deploy %s (%s) complete; evidence: %s\n' "$revision" "$tag" "$evidence"
