#!/usr/bin/env bash
set -euo pipefail
set -E

if ! command -v python3 >/dev/null 2>&1; then
  printf 'SKIP: python3 not found\n'
  exit 0
fi

source_script="$(dirname -- "${BASH_SOURCE[0]}")/../prod-apply.sh"
scratch="$(mktemp -d /tmp/seatly-prod-apply.XXXXXXXX)"
scripts="$scratch/deploy/kubernetes/scripts"
overlay="$scratch/deploy/kubernetes/overlays/prod"
release="$overlay/release"
bin="$scratch/bin"
slot="$scratch/slot"
render="$scratch/render"
results="$scratch/ci-results/prod"
out="$scratch/output"
bundle_rev=abc1234
slot_rev=def5678
bundle_digest="sha256:$(printf '%064x' 9)"
slot_digest="sha256:$(printf '%064x' 4)"
alloy_image="registry.example/alloy:v1@sha256:$(printf 'a%.0s' {1..64})"
jobs=(migrate-event migrate-booking migrate-payment seed-events)
apps=(event-service booking-service booking-relay payment-service ticket-worker seatly-web)
export FAKE_CALLS="$scratch/calls" FAKE_APPLIED="$scratch/applied"
export SEATLY_KUBECONFIG="$scratch/credential" SEATLY_RELEASE_TAG=v1.0.9
export SEATLY_DRY_RUN=1 FAKE_REVISION="$bundle_rev" FAKE_DIGEST="$bundle_digest"
unset SEATLY_ROLLBACK_DIR SEATLY_RENDER_DIR FAKE_SECRETS FAKE_FAIL_WAIT
unset FAKE_ALLOY_IMAGE FAKE_ALLOY_ID

cleanup() {
  local dir
  cd /
  rm -f -- "$scripts/prod-apply.sh" "$bin/kubectl" "$SEATLY_KUBECONFIG" || true
  rm -f -- "$release/kustomization.yaml" "$release/revision.env" || true
  rm -f -- "$slot/app.json" "$slot/kustomization.yaml" "$slot/revision" "$slot/tag" || true
  rm -f -- "$render/app.json" "$render/kustomization.yaml" || true
  rm -f -- "$results/deploy-$bundle_rev.txt" "$results/rollback-$slot_rev.txt" || true
  rm -f -- "$out" "$FAKE_CALLS" "$FAKE_APPLIED" || true
  for dir in "$release" "$overlay" "$scratch/deploy/kubernetes/overlays" "$scripts" \
    "$scratch/deploy/kubernetes" "$scratch/deploy" "$results" "$scratch/ci-results" \
    "$bin" "$render" "$slot" "$scratch"; do
    if [[ -d "$dir" ]]; then rmdir -- "$dir" || true; fi
  done
}
trap cleanup EXIT
name=setup
fail() { printf 'FAIL %s\n' "$name" >&2; exit 1; }
pass() { printf 'PASS %s\n' "$name"; }
trap fail ERR
mkdir -p -- "$scripts" "$release" "$bin" "$slot" "$render"
cp -- "$source_script" "$scripts/prod-apply.sh"
export PATH="$bin:$PATH" TMPDIR="$scratch"
cd "$scratch"
: > "$SEATLY_KUBECONFIG"

write_images() {
  local app
  printf 'images:\n'
  for app in event-service booking-service payment-service ticket-worker seatly-web; do
    printf '  - name: %s\n    newName: registry.example/%s\n    digest: %s\n' "$app" "$app" "$1"
  done
}
write_images "$bundle_digest" > "$release/kustomization.yaml"
write_images "$slot_digest" > "$slot/kustomization.yaml"
printf 'APP_REVISION=%s\n' "$bundle_rev" > "$release/revision.env"
printf '%s\r\n' "$slot_rev" > "$slot/revision"
printf 'v1.0.4\n' > "$slot/tag"

cat > "$bin/kubectl" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$FAKE_CALLS"
if [[ "$1" == --kubeconfig ]]; then shift 5; fi
case "$*" in
  'auth can-i get secrets')
    printf '%s\n' "${FAKE_SECRETS:-no}"
    [[ "${FAKE_SECRETS:-no}" == yes ]] ;;
  'auth can-i '*) printf 'yes\n' ;;
  'get deployments -o go-template='*) printf 'abc1234\n' ;;
  'kustomize '*) printf 'kind: List\nitems: []\n' ;;
  'create --dry-run=client -o json -k '*)
    python3 - "$6" "${FAKE_ALLOY_IMAGE:-}" <<'PY'
import json
import sys

def item(kind, name):
    return {"kind": kind, "metadata": {"name": name, "namespace": "seatly-prod"}}

if sys.argv[1].endswith("/jobs"):
    items = [dict(item("Job", name), spec={"template": {}})
             for name in ("migrate-event", "migrate-booking", "migrate-payment", "seed-events")]
else:
    items = [item("Deployment", "event-service"), item("ConfigMap", "config"),
             item("CronJob", "expire-holds")]
    if sys.argv[2]:
        alloy = item("Deployment", "seatly-alloy")
        container = {"name": "alloy", "image": sys.argv[2]}
        alloy["spec"] = {"template": {"spec": {"containers": [container]}}}
        items.append(alloy)
print(json.dumps({"apiVersion": "v1", "kind": "List", "items": items}))
PY
    ;;
  'get pods -o json')
    python3 - "$FAKE_REVISION" "$FAKE_DIGEST" "${FAKE_ALLOY_IMAGE:-}" "${FAKE_ALLOY_ID:-}" <<'PY'
import json
import sys

revision, digest, alloy_image, alloy_id = sys.argv[1:]
pods = []
for app in ("event-service", "booking-service", "booking-relay", "payment-service", "ticket-worker", "seatly-web"):
    service = "booking-service" if app == "booking-relay" else app
    image = f"registry.example/{service}@{digest}"
    pods.append({
        "metadata": {"name": app + "-pod", "labels": {"app.kubernetes.io/name": app, "seatly/revision": revision}},
        "spec": {"containers": [{"name": app, "image": image}]},
        "status": {"phase": "Running", "containerStatuses": [{"name": app, "ready": True, "imageID": image}]},
    })
if alloy_image:
    labels = {"app.kubernetes.io/name": "seatly-alloy", "seatly/revision": revision}
    status = {"name": "alloy", "ready": True, "imageID": alloy_id or alloy_image}
    pods.append({
        "metadata": {"name": "seatly-alloy-pod", "labels": labels},
        "spec": {"containers": [{"name": "alloy", "image": alloy_image}]},
        "status": {"phase": "Running", "containerStatuses": [status]},
    })
print(json.dumps({"items": pods}))
PY
    ;;
  'apply -f '*) cp -- "$3" "$FAKE_APPLIED" ;;
  'wait '*) [[ ! -v FAKE_FAIL_WAIT ]] ;;
  'logs '*) printf 'fake log\n' ;;
  *) exit 0 ;;
esac
FAKE
chmod +x "$bin/kubectl"

run_apply() {
  : > "$FAKE_CALLS"
  bash "$scripts/prod-apply.sh" > "$out" 2>&1
}
reject() {
  if run_apply; then fail; fi
  grep -Fq -- "$1" "$out"
  if grep -Fq -- ' apply ' "$FAKE_CALLS"; then fail; fi
}

# Compare complete command sequences after omitting preflight reads and temporary path prefixes.
actions() {
  sed -e 's/^--kubeconfig .* --request-timeout=60s -n seatly-prod //' \
      -e '/^auth can-i /d' -e '/^get deployments /d' -e 's@ -f .*/@ -f @' "$FAKE_CALLS"
}
bundle_render() {
  printf 'kustomize deploy/kubernetes/overlays/prod\n'
  printf 'create --dry-run=client -o json -k deploy/kubernetes/overlays/prod\n'
}
render_jobs='create --dry-run=client -o json -k deploy/kubernetes/overlays/prod/jobs'
patch='patch cronjob expire-holds --type=merge -p {"spec":{"suspend":false}}'
real_actions() {
  local mode="$1" job app
  if [[ "$mode" == deploy ]]; then bundle_render; fi
  printf 'apply -f app.json\n'
  printf 'rollout status statefulset/%s --timeout=5m\n' postgres redis
  if [[ "$mode" == deploy ]]; then printf '%s\n' "$render_jobs"; fi
  for job in "${jobs[@]}"; do
    printf 'delete job %s --ignore-not-found --wait=true\n' "$job"
    if [[ "$mode" == deploy ]]; then
      printf 'create -f job-%s.json\n' "$job"
      printf 'wait --for=condition=complete job/%s --timeout=4m\n' "$job"
    fi
  done
  printf '%s\n' "$patch"
  for app in "${apps[@]}"; do printf 'rollout status deployment/%s --timeout=5m\n' "$app"; done
  if [[ "${2:-}" == alloy ]]; then printf 'rollout status deployment/seatly-alloy --timeout=3m\n'; fi
  printf 'get pods -o json\n'
}
check_evidence() {
  local header columns
  {
    IFS= read -r header
    IFS= read -r columns
  } < "$1"
  [[ "$header" == "$2 "* && "$columns" == $'pod\tcontainer\tspec image\timageID' ]] || fail
  [[ "$(wc -l < "$1")" -eq "${3:-8}" ]] || fail
}

name='a - bundle dry run'
run_apply
grep -Fq 'PROD dry run passed' "$out"
diff -u <(bundle_render
  printf 'apply --dry-run=server -f app.json\n%s\n' "$render_jobs"
  printf 'create --dry-run=server -f job-%s.json\n' "${jobs[@]}"
  printf '%s --dry-run=server\n' "$patch") <(actions)
pass

name='b - bundle deploy'
export SEATLY_DRY_RUN=0
run_apply
check_evidence "$results/deploy-$bundle_rev.txt" "Revision $bundle_rev (tag v1.0.9)"
diff -u <(real_actions deploy) <(actions)
pass

name='c - capture applied manifests and refuse overwrite'
export SEATLY_RENDER_DIR="$render"
run_apply
cmp -- "$FAKE_APPLIED" "$render/app.json"
cmp -- "$release/kustomization.yaml" "$render/kustomization.yaml"
python3 - "$render/app.json" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as source:
    manifest = json.load(source)
assert manifest["kind"] == "List" and manifest["items"]
PY
reject 'Render destination already exists'
pass

name='d - refuse capture during dry run'
export SEATLY_DRY_RUN=1
reject 'SEATLY_RENDER_DIR requires SEATLY_DRY_RUN=0.'
unset SEATLY_RENDER_DIR
pass

name='e - roll back from saved manifests with and without bundle'
# A live Alloy pod must be ignored when the saved manifest predates Alloy.
export FAKE_ALLOY_IMAGE="$alloy_image"
export SEATLY_ROLLBACK_DIR="$slot" FAKE_REVISION="$slot_rev" FAKE_DIGEST="$slot_digest" SEATLY_DRY_RUN=0
cat > "$slot/app.json" <<'JSON'
{"apiVersion":"v1","kind":"List","items":[
  {"apiVersion":"v1","kind":"ConfigMap","metadata":{"name":"saved","namespace":"seatly-prod"}}
]}
JSON
run_apply
grep -Fxq 'Rolling back from tag v1.0.9' "$out"
grep -Fxq "Rolling back to revision $slot_rev (tag v1.0.4)" "$out"
grep -Fq "PROD rollback to $slot_rev (v1.0.4) complete; evidence:" "$out"
grep -Fq '"name": "saved"' "$FAKE_APPLIED"
check_evidence "$results/rollback-$slot_rev.txt" "Rollback to revision $slot_rev (tag v1.0.4)"
diff -u <(real_actions rollback) <(actions)
rm -f -- "$release/kustomization.yaml" "$release/revision.env"
rmdir -- "$release"
unset SEATLY_RELEASE_TAG
run_apply
diff -u <(real_actions rollback) <(actions)
unset FAKE_ALLOY_IMAGE
pass

name='f - rollback dry run'
export SEATLY_DRY_RUN=1
run_apply
grep -Fxq "PROD rollback dry run passed for $slot_rev (v1.0.4): nothing was changed." "$out"
diff -u <(printf 'apply --dry-run=server -f app.json\n%s --dry-run=server\n' "$patch") <(actions)
pass

name='g - reject invalid rollback slots before apply'
export SEATLY_DRY_RUN=0
rm -f -- "$slot/tag"
reject 'Rollback tag must be'
printf 'v1.1.0\n' > "$slot/tag"
reject 'Invalid rollback tag.'
printf 'v1.0.4\n' > "$slot/tag"
printf 'bad-revision\n' > "$slot/revision"
reject 'Invalid rollback revision.'
printf '%s\n\n' "$slot_rev" > "$slot/revision"
reject 'Invalid rollback revision.'
printf '%s\n' "$slot_rev" > "$slot/revision"
printf '{"kind":"Secret","metadata":{"namespace":"seatly-prod"}}\n' > "$slot/app.json"
reject 'Forbidden resource kind: Secret'
printf '{"kind":"ConfigMap","metadata":{"namespace":"default"}}\n' > "$slot/app.json"
reject 'Rendered resource outside seatly-prod'
cp -- "$render/app.json" "$slot/app.json"
pass

name='h - refuse simultaneous rollback and capture'
export SEATLY_RENDER_DIR="$render"
reject 'SEATLY_ROLLBACK_DIR and SEATLY_RENDER_DIR are mutually exclusive.'
unset SEATLY_RENDER_DIR
pass

name='i - reject pods running the wrong revision'
export FAKE_REVISION="$bundle_rev"
if run_apply; then fail; fi
grep -Fq 'incorrect revision' "$out"
pass

name='j - refuse over-privileged credentials in both modes'
export FAKE_SECRETS=yes
reject 'Refusing deployment: an over-privileged credential was supplied.'
unset SEATLY_ROLLBACK_DIR
mkdir -- "$release"
cp -- "$render/kustomization.yaml" "$release/kustomization.yaml"
printf 'APP_REVISION=%s\n' "$bundle_rev" > "$release/revision.env"
export SEATLY_RELEASE_TAG=v1.0.9
reject 'Refusing deployment: an over-privileged credential was supplied.'
pass

name='k - wait for Alloy and record its pinned image'
unset FAKE_SECRETS
export FAKE_REVISION="$bundle_rev" FAKE_DIGEST="$bundle_digest" FAKE_ALLOY_IMAGE="$alloy_image"
run_apply
diff -u <(real_actions deploy alloy) <(actions)
check_evidence "$results/deploy-$bundle_rev.txt" "Revision $bundle_rev (tag v1.0.9)" 9
grep -Fxq $'seatly-alloy-pod\talloy\t'"$alloy_image"$'\t'"$alloy_image" "$results/deploy-$bundle_rev.txt"
pass

name='l - reject a running Alloy digest that differs from the pin'
export FAKE_ALLOY_ID="registry.example/alloy@$bundle_digest"
if run_apply; then fail; fi
grep -Fq 'seatly-alloy-pod/alloy: running digest differs from pinned image' "$out"
unset FAKE_ALLOY_ID
pass

name='m - reject an unpinned Alloy image before apply'
export FAKE_ALLOY_IMAGE=registry.example/alloy:v1
reject 'seatly-alloy: expected one alloy container with a pinned image digest'
export SEATLY_DRY_RUN=1
reject 'seatly-alloy: expected one alloy container with a pinned image digest'
pass

printf 'All prod-apply tests passed.\n'
