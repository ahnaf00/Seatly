#!/usr/bin/env bash
set -euo pipefail
set -E

for tool in bash python3 flock; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'SKIP: %s not found\n' "$tool"
    exit 0
  fi
done

source_dir="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d /tmp/seatly-prod-node.XXXXXXXX)"
root="$scratch/root"
scripts="$root/deploy/kubernetes/scripts"
release="$root/deploy/kubernetes/overlays/prod/release"
results="$root/ci-results/prod"
run="$root/.run"
bin="$scratch/bin"
store="$scratch/var/releases"
calls="$scratch/calls"
outputs=()
rev1=abc1234
rev2=def5678
rev3=ffff001
name=setup

fail() { printf 'FAIL %s\n' "$name" >&2; exit 1; }
pass() { printf 'PASS %s\n' "$name"; }
trap fail ERR

remove_dirs() {
  local dir
  for dir in "$@"; do
    if [[ -d "$dir" ]]; then rmdir -- "$dir" || true; fi
  done
}
clear_run() {
  local file
  for file in kubeconfig bin/kubectl apply.log rollback.log smoke.out smoke-rollback.out \
      render/app.json render/kustomization.yaml report evidence.out; do
    rm -f -- "$run/$file" || true
  done
  for file in deploy-1.txt rollback-2.txt smoke-1.log smoke-2.log x-full.txt y-over.txt z-last.txt; do
    rm -f -- "$results/$file" || true
  done
  remove_dirs "$run/bin" "$run/render" "$run" "$results" "$root/ci-results"
}
cleanup() {
  local dir slot file
  clear_run
  for dir in "$store" "$scratch/saved"; do
    for slot in current previous candidate; do
      for file in revision tag app.json kustomization.yaml; do
        rm -f -- "$dir/$slot/$file" "$dir/$slot/$file.tmp" || true
      done
      rm -f -- "$dir/$slot/.unexpected" || true
      remove_dirs "$dir/$slot"
    done
    remove_dirs "$dir"
  done
  rm -f -- "$bin/id" "$bin/k3s" "$scratch/ca" "$calls" "$scratch/var/deploy.lock" "$scratch/deploy.lock" \
    "$scratch/bad-parent" "$release/revision.env" "${outputs[@]}" || true
  for file in prod-node-run.sh prod-releases.sh prod-apply.sh prod-smoke.py; do
    rm -f -- "$scripts/$file" || true
  done
  remove_dirs "$release" "$root/deploy/kubernetes/overlays/prod" "$root/deploy/kubernetes/overlays" \
    "$scripts" "$root/deploy/kubernetes" "$root/deploy" "$root" "$bin" "$scratch/var" "$scratch"
}
trap cleanup EXIT

mkdir -p -- "$scripts" "$release" "$bin"
cp -- "$source_dir/prod-node-run.sh" "$source_dir/prod-releases.sh" "$scripts/"
real_k3s=/usr/local/bin/k3s
real_ca=/var/lib/rancher/k3s/server/tls/server-ca.crt
sed -i -e "s|$real_k3s|$bin/k3s|g" -e "s|$real_ca|$scratch/ca|g" "$scripts/prod-node-run.sh"
if grep -Fq -e "$real_k3s" -e "$real_ca" "$scripts/prod-node-run.sh"; then fail; fi
printf 'fixture CA\n' > "$scratch/ca"
cat > "$bin/id" <<'SH'
#!/usr/bin/env bash
[[ "$*" == -u ]] && printf '0\n'
SH
cat > "$bin/k3s" <<'SH'
#!/usr/bin/env bash
case "$*" in
  'kubectl -n seatly-prod create token seatly-deployer --duration=1h')
    printf 'token\n' >> "$FAKE_CALLS"
    printf 'FAKE-TOKEN-SECRET\n' ;;
  'kubectl -n kube-system get service traefik -o jsonpath={.spec.clusterIP}')
    printf '10.43.0.10\n' ;;
esac
SH
chmod +x "$bin/id" "$bin/k3s"

cat > "$scripts/prod-apply.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
[[ ! -e /proc/self/fd/9 ]] || exit 2
render=unset
rollback=unset
kind=deploy
rc="${FAKE_APPLY_FAIL:-0}"
if [[ -v SEATLY_RENDER_DIR ]]; then
  render=set
  printf '{"tag":"%s"}\n' "$SEATLY_RELEASE_TAG" > "$SEATLY_RENDER_DIR/app.json"
  printf 'release: %s\n' "$SEATLY_RELEASE_TAG" > "$SEATLY_RENDER_DIR/kustomization.yaml"
fi
if [[ -v SEATLY_ROLLBACK_DIR ]]; then
  rollback=set
  kind=rollback
  rc="${FAKE_ROLLBACK_FAIL:-0}"
fi
printf 'apply dry=%s render=%s rollback=%s tag=%s\n' "$SEATLY_DRY_RUN" "$render" "$rollback" \
  "${SEATLY_RELEASE_TAG:-none}" >> "$FAKE_CALLS"
if [[ "$rollback" == set ]]; then
  printf 'slot %s %s\n' "${SEATLY_ROLLBACK_DIR##*/}" "$(< "$SEATLY_ROLLBACK_DIR/revision")" >> "$FAKE_CALLS"
fi
n="$(grep -c '^apply ' "$FAKE_CALLS")"
mkdir -p ci-results/prod
printf '%s\n' "$kind" > "ci-results/prod/$kind-$n.txt"
if [[ "${FAKE_BIG_LOG:-0}" == 1 ]]; then
  printf '%050000d' 0
  printf '%06500d' 0 > ci-results/prod/x-full.txt
  printf '%01000d' 0 > ci-results/prod/y-over.txt
  printf 'last\n' > ci-results/prod/z-last.txt
fi
exit "$rc"
SH

cat > "$scripts/prod-smoke.py" <<'PY'
import argparse
import os
from pathlib import Path
import sys

parser = argparse.ArgumentParser()
parser.add_argument("url", choices=["https://10.43.0.10"])
parser.add_argument("--evidence", required=True, type=Path)
args = parser.parse_args()
assert not Path("/proc/self/fd/9").exists()
calls = Path(os.environ["FAKE_CALLS"])
index = calls.read_text().splitlines().count("smoke")
with calls.open("a") as log:
    log.write("smoke\n")
(args.evidence / f"smoke-{index + 1}.log").write_text("smoke\n")
if os.environ.get("FAKE_BIG_LOG") == "1":
    print("s" * 50000)
steps = os.environ.get("FAKE_SMOKE", "").split(",")
sys.exit(int(index < len(steps) and steps[index] == "fail"))
PY

run_node() {
  local dry="$1" tag="$2" revision="$3"
  shift 3
  clear_run
  [[ ! -e "$run" && ! -e "$results" ]]
  printf 'APP_REVISION=%s\r\n' "$revision" > "$release/revision.env"
  : > "$calls"
  out="$scratch/${#outputs[@]}.out"
  outputs+=("$out")
  rc=0
  env -i PATH="$bin:$PATH" HOME="$scratch" SEATLY_RELEASES_DIR="${test_store:-$store}" \
    SEATLY_RELEASE_TAG="$tag" SEATLY_DRY_RUN="$dry" FAKE_CALLS="$calls" "$@" \
    bash "$scripts/prod-node-run.sh" > "$out" 2>&1 || rc="$?"
}
line() { grep -Fxq -- "$1" "$out"; }
ok() { [[ "$rc" == 0 ]]; line 'SEATLY-NODE-RUN-OK'; }
failed() {
  [[ "$rc" == 1 ]]
  if grep -Fq 'SEATLY-NODE-RUN-OK' "$out"; then fail; fi
}
expect_calls() { diff -u <(printf '%s\n' "$@") "$calls"; }
snapshot() (
  cd "$store"
  find . -print | LC_ALL=C sort
  find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum --
)
check_slot() {
  local slot="$store/$1"
  [[ "$(< "$slot/revision")" == "$2" && "$(< "$slot/tag")" == "$3" ]]
  cmp -- "$slot/app.json" <(printf '{"tag":"%s"}\n' "$3")
  cmp -- "$slot/kustomization.yaml" <(printf 'release: %s\n' "$3")
}

name='a - dry run without a store'
run_node 1 dry-run "$rev1"
ok
line 'No saved release yet: automatic rollback is not available.'
expect_calls token 'apply dry=1 render=unset rollback=unset tag=dry-run' smoke
[[ ! -e "$store" ]]
pass

name='b - first deploy'
run_node 0 v1.0.5 "$rev1"
ok
expect_calls token 'apply dry=0 render=set rollback=unset tag=v1.0.5' smoke
line "Saved $rev1 (v1.0.5) as the release for automatic rollback."
check_slot current "$rev1" v1.0.5
[[ ! -e "$store/previous" && ! -e "$store/candidate" ]]
pass

name='c - second deploy'
run_node 0 v1.0.6 "$rev2"
ok
check_slot current "$rev2" v1.0.6
check_slot previous "$rev1" v1.0.5
[[ ! -e "$store/candidate" ]]
saved="$(snapshot)"
pass

name='d - dry run with a saved release'
run_node 1 dry-run "$rev3"
ok
line "Saved release for automatic rollback: $rev2 (v1.0.6)."
[[ "$(snapshot)" == "$saved" ]]
pass

deploy='apply dry=0 render=set rollback=unset tag=v1.0.7'
rollback='apply dry=0 render=unset rollback=set tag=v1.0.7'
slot="slot current $rev2"
rollback_result() {
  failed
  line "$1"
  line 'PROD deploy failed on the node.'
  line 'SEATLY-FILE-BEGIN rollback-2.txt'
  [[ "$(snapshot)" == "$saved" ]]
}
recovered="SEATLY-ROLLED-BACK $rev2 v1.0.6"
name='e - apply failure rolls back'
run_node 0 v1.0.7 "$rev3" FAKE_APPLY_FAIL=1
rollback_result "$recovered"
expect_calls token "$deploy" token "$rollback" "$slot" smoke
pass

name='f - smoke failure rolls back'
run_node 0 v1.0.7 "$rev3" FAKE_SMOKE=fail,ok
rollback_result "$recovered"
expect_calls token "$deploy" smoke token "$rollback" "$slot" smoke
line 'SEATLY-FILE-BEGIN smoke-2.log'
pass

name='g - rollback apply failure'
run_node 0 v1.0.7 "$rev3" FAKE_APPLY_FAIL=1 FAKE_ROLLBACK_FAIL=1
rollback_result 'SEATLY-ROLLBACK-FAILED'
expect_calls token "$deploy" token "$rollback" "$slot"
pass

name='h - rollback smoke failure'
run_node 0 v1.0.7 "$rev3" FAKE_SMOKE=fail,fail
rollback_result 'SEATLY-ROLLBACK-FAILED'
expect_calls token "$deploy" smoke token "$rollback" "$slot" smoke
pass

name='i - failed deploy without a saved release'
mv -- "$store" "$scratch/saved"
run_node 0 v1.0.7 "$rev3" FAKE_APPLY_FAIL=1
failed
line 'SEATLY-ROLLBACK-UNAVAILABLE no saved release'
line 'SEATLY-FILE-BEGIN deploy-1.txt'
expect_calls token "$deploy"
rmdir -- "$store"
mv -- "$scratch/saved" "$store"
pass

name='j - dry run failure emits evidence'
run_node 1 dry-run "$rev3" FAKE_APPLY_FAIL=1
failed
expect_calls token 'apply dry=1 render=unset rollback=unset tag=dry-run'
line 'SEATLY-FILE-BEGIN deploy-1.txt'
[[ "$(snapshot)" == "$saved" ]]
pass

name='k - concurrent deploy refused before token mint'
exec 8>>"$scratch/var/deploy.lock"
flock -n 8
run_node 0 v1.0.7 "$rev3" 8>&-
exec 8>&-
failed
line 'Another PROD run is in progress on this node.'
[[ ! -s "$calls" ]]
pass

name='l - failed save preserves the good deploy'
mkdir -- "$store/candidate"
: > "$store/candidate/.unexpected"
run_node 0 v1.0.7 "$rev3"
ok
line 'WARNING: the deploy passed but could not be saved for automatic rollback.'
check_slot current "$rev2" v1.0.6
rm -f -- "$store/candidate/.unexpected"
rmdir -- "$store/candidate"
pass

name='m - bounded output retains rollback result and complete evidence'
for trigger in FAKE_APPLY_FAIL=1 FAKE_SMOKE=fail,ok; do
  run_node 0 v1.0.7 "$rev3" FAKE_BIG_LOG=1 "$trigger"
  rollback_result "$recovered"
  [[ "$(wc -c < "$out")" -lt 22000 ]]
  line 'SEATLY-FILE-SKIPPED y-over.txt (output limit)'
  line 'SEATLY-FILE-SKIPPED z-last.txt (output limit)'
  python3 - "$out" "$results" <<'PY'
import base64
from pathlib import Path
import sys

lines = iter(Path(sys.argv[1]).read_text().splitlines())
names = []
total = 0
for line in lines:
    if line.startswith("SEATLY-FILE-BEGIN "):
        name = line.split()[1]
        names.append(name)
        payload = next(lines)
        total += len(payload)
        assert base64.b64decode(payload, validate=True) == (Path(sys.argv[2]) / name).read_bytes()
        assert next(lines) == "SEATLY-FILE-END"
assert names == sorted(names) and "x-full.txt" in names and total <= 9000
PY
done
pass

name='n - token secrecy'
if grep -Fq 'FAKE-TOKEN-SECRET' "${outputs[@]}"; then fail; fi
pass

name='o - unavailable release store fails before apply'
: > "$scratch/bad-parent"
for test_store in "$scratch/bad-parent/releases" "$scratch/bad-parent"; do
  run_node 0 v1.0.7 "$rev3"
  failed
  line 'Release store unavailable; refusing to deploy without rollback support.'
  [[ ! -s "$calls" ]]
  if grep -Fq 'FAKE-TOKEN-SECRET' "$out"; then fail; fi
done
pass

printf 'All prod-node-run tests passed.\n'
