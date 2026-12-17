#!/usr/bin/env bash
set -euo pipefail
set -E

for tool in bash python3 jq tar base64 timeout; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    printf 'SKIP: %s not found\n' "$tool"
    exit 0
  fi
done

source_dir="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d /tmp/seatly-prod-ssm.XXXXXXXX)"
readonly scratch
root="$scratch/repo"
k8s="$root/deploy/kubernetes"
scripts="$k8s/scripts"
overlay="$k8s/overlays/prod"
results="$root/ci-results/prod"
bin="$scratch/bin"
node_out="$scratch/node.out"
out="$scratch/stdout"
err="$scratch/stderr"
copied=(prod-deploy-ssm.sh prod-node-run.sh prod-releases.sh prod-apply.sh prod-smoke.py)
name=setup
fail() { printf 'FAIL %s\n' "$name" >&2; exit 1; }
pass() { printf 'PASS %s\n' "$name"; }
trap fail ERR

check_scratch() { [[ "$scratch" =~ ^/tmp/seatly-prod-ssm\.[A-Za-z0-9]{8}$ ]]; }
clear_evidence() {
  check_scratch || fail
  rm -f -- "$results/evidence-a.txt" || true
}
cleanup() {
  local file dir
  check_scratch || return 1
  clear_evidence
  for file in "${copied[@]}" prod-gate.sh prod-instance.sh; do
    rm -f -- "$scripts/$file" || true
  done
  for file in "$bin/git" "$bin/aws" "$bin/sleep" "$scratch/aws.log" "$scratch/gate.log" "$scratch/params.json" \
      "$node_out" "$out" "$err" "$scripts/__pycache__/x.pyc" "$k8s/base/kustomization.yaml" \
      "$overlay/kustomization.yaml" "$overlay/NOTES.md" "$overlay/release/revision.env"; do
    rm -f -- "$file" || true
  done
  for dir in "$overlay/release" "$scripts/__pycache__" "$overlay" "$k8s/overlays" "$scripts" \
      "$k8s/base" "$k8s" "$root/deploy" "$results" "$root/ci-results" "$root" "$bin" "$scratch"; do
    if [[ -d "$dir" ]]; then rmdir -- "$dir" || true; fi
  done
}
trap cleanup EXIT

mkdir -p -- "$scripts/__pycache__" "$k8s/base" "$overlay/release" "$bin"
for file in "${copied[@]}"; do
  cp -- "$source_dir/$file" "$scripts/$file"
done
printf 'resources: []\n' > "$k8s/base/kustomization.yaml"
printf 'resources: []\n' > "$overlay/kustomization.yaml"
printf 'APP_REVISION=abcdef1234567\n' > "$overlay/release/revision.env"
printf 'excluded\n' > "$overlay/NOTES.md"
printf 'excluded\n' > "$scripts/__pycache__/x.pyc"
cat > "$scripts/prod-gate.sh" <<'SH'
prod_gate() {
  printf 'gate\n' >> "$HOME/gate.log"
  revision=abcdef1234567
  tag="${SEATLY_RELEASE_TAG:-dry-run}"
  mode="$SEATLY_DRY_RUN"
}
SH
cat > "$scripts/prod-instance.sh" <<'SH'
resolve_prod_instance() { printf 'i-0fake0000000000000\n'; }
SH

cat > "$bin/git" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == -C ]]; then shift 2; fi
[[ "$#" == 2 && "$1" == rev-parse && "$2" == --show-toplevel ]] || exit 1
printf '%s\n' "$FAKE_ROOT"
SH
cat > "$bin/aws" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$HOME/aws.log"
[[ "$1" == ssm ]] || exit 1
case "$2" in
  send-command)
    [[ "$3" == --cli-input-json && "$4" == file://* ]] || exit 1
    cp -- "${4#file://}" "$HOME/params.json"
    printf '11111111-2222-3333-4444-555555555555\n' ;;
  get-command-invocation)
    case "$*" in
      *' --query Status --output text') printf '%s\n' "$FAKE_STATUS" ;;
      *' --output json')
        if [[ "$FAKE_RESULT_FAIL" == 1 ]]; then
          printf 'SECRET-AWS-ERROR arn:aws:ssm:fake\n' >&2
          exit 255
        fi
        jq -n --rawfile stdout "$FAKE_STDOUT" '{StandardOutputContent: $stdout, StandardErrorContent: ""}' ;;
      *) exit 1 ;;
    esac ;;
  *) exit 1 ;;
esac
SH
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$bin/sleep"
chmod +x "$bin/git" "$bin/aws" "$bin/sleep"

run_deploy() {
  local status="$1" dry="${2:-0}" tag="${3-v1.0.5}" result_fail="${4:-0}"
  clear_evidence
  rc=0
  (
    cd "$root" || exit 1
    env -i PATH="$bin:$PATH" HOME="$scratch" SEATLY_RELEASE_TAG="$tag" SEATLY_DRY_RUN="$dry" \
      SEATLY_CONFIRM_REVISION=abcdef1234567 FAKE_ROOT="$root" FAKE_STATUS="$status" \
      FAKE_STDOUT="$node_out" FAKE_RESULT_FAIL="$result_fail" bash deploy/kubernetes/scripts/prod-deploy-ssm.sh
  ) > "$out" 2> "$err" || rc="$?"
}
run_rollback() {
  local status="$1" dry="$2" confirm="$3" rollback="${4:-1}"
  clear_evidence
  rm -f -- "$scratch/gate.log" "$scratch/aws.log" "$scratch/params.json"
  rc=0
  (
    cd "$root" || exit 1
    env -i PATH="$bin:$PATH" HOME="$scratch" SEATLY_ROLLBACK="$rollback" SEATLY_DRY_RUN="$dry" \
      SEATLY_CONFIRM_REVISION="$confirm" FAKE_ROOT="$root" FAKE_STATUS="$status" \
      FAKE_STDOUT="$node_out" FAKE_RESULT_FAIL=0 bash deploy/kubernetes/scripts/prod-deploy-ssm.sh
  ) > "$out" 2> "$err" || rc="$?"
}
check_request() {
  python3 - "$scratch/params.json" "$1" "$2" <<'PY'
import json
import sys
from pathlib import Path

request = json.loads(Path(sys.argv[1]).read_text())
commands = request["Parameters"]["commands"]
assert commands[-1] == sys.argv[2], commands[-1]
assert request["Comment"] == sys.argv[3], request["Comment"]
assert not any("SEATLY_RELEASE_TAG" in command for command in commands)
PY
}
no_aws_call() { [[ ! -e "$scratch/aws.log" && ! -e "$scratch/params.json" && ! -e "$scratch/gate.log" ]]; }
write_evidence() {
  printf 'SEATLY-FILE-BEGIN evidence-a.txt\n'
  printf 'sample evidence\n' | base64
  printf 'SEATLY-FILE-END\n'
}
check_evidence() { cmp -- "$results/evidence-a.txt" <(printf 'sample evidence\n'); }
no_rollback_message() {
  [[ "$rc" != 0 ]]
  cmp -- "$err" <(printf 'SSM command ended with status Failed.\n')
}

name='a - deploy bundle and timeouts'
write_evidence > "$node_out"
printf 'SEATLY-NODE-RUN-OK\n' >> "$node_out"
run_deploy Success
[[ "$rc" == 0 ]]
python3 - "$scratch/params.json" <<'PY'
import base64
import io
import json
import re
import sys
import tarfile
from pathlib import Path

request = json.loads(Path(sys.argv[1]).read_text())
params = request["Parameters"]
assert params["executionTimeout"] == ["7200"]
assert request["TimeoutSeconds"] == 120
chunk = re.compile(r'''printf %s '([A-Za-z0-9+/=]+)' >> "\$d/bundle\.b64"''')
chunks = [match[1] for command in params["commands"] if (match := chunk.fullmatch(command))]
bundle = base64.b64decode("".join(chunks), validate=True)
with tarfile.open(fileobj=io.BytesIO(bundle), mode="r:gz") as archive:
    names = set(archive.getnames())
required = {
    "scripts/prod-node-run.sh", "scripts/prod-releases.sh", "scripts/prod-apply.sh",
    "scripts/prod-smoke.py", "base/kustomization.yaml", "overlays/prod/release/revision.env",
}
assert {"deploy/kubernetes/" + path for path in required} <= names
assert not any({"NOTES.md", "__pycache__"}.intersection(Path(path).parts) for path in names)
PY
pass

name='b - successful deploy saves evidence'
[[ "$rc" == 0 ]]
grep -Fq 'PROD deploy over SSM passed' "$out"
check_evidence
pass

name='c - successful dry run'
printf 'SEATLY-NODE-RUN-OK\n' > "$node_out"
run_deploy Success 1 ''
[[ "$rc" == 0 ]]
grep -Fq 'PROD dry run over SSM passed' "$out"
pass

name='d - automatic rollback saves evidence and keeps the build red'
write_evidence > "$node_out"
printf '%s\n' 'SEATLY-ROLLED-BACK 1234567 v1.0.4' 'PROD deploy failed on the node.' >> "$node_out"
run_deploy Failed
[[ "$rc" != 0 ]]
grep -Fxq 'PROD deploy of abcdef1234567 (v1.0.5) failed; PROD was rolled back automatically to 1234567 (v1.0.4) and the smoke test passed. The build stays red.' "$err"
check_evidence
if grep -Fq 'passed' "$out"; then fail; fi
pass

name='e - last marker reports rollback failure'
printf '%s\n' 'SEATLY-ROLLED-BACK 1234567 v1.0.4' 'SEATLY-ROLLBACK-FAILED' > "$node_out"
run_deploy Failed
[[ "$rc" != 0 ]]
grep -Fxq 'PROD deploy of abcdef1234567 (v1.0.5) failed and the automatic rollback also failed. PROD needs manual action; see ci-results/prod.' "$err"
if grep -Fq 'rolled back automatically' "$err"; then fail; fi
pass

name='f - rollback unavailable'
printf 'SEATLY-ROLLBACK-UNAVAILABLE no saved release\n' > "$node_out"
run_deploy Failed
[[ "$rc" != 0 ]]
grep -Fxq 'PROD deploy of abcdef1234567 (v1.0.5) failed and no saved release exists to roll back to. PROD needs manual action; see ci-results/prod.' "$err"
pass

name='g - failure without a marker'
printf 'PROD deploy failed on the node.\n' > "$node_out"
run_deploy Failed
no_rollback_message
pass

name='h - spoofed markers'
printf '%s\n' 'xSEATLY-ROLLED-BACK 1234567 v1.0.4' 'SEATLY-ROLLED-BACK zzz v1.0.4' > "$node_out"
run_deploy Failed
no_rollback_message
pass

name='i - result read failure hides AWS error'
printf 'SEATLY-NODE-RUN-OK\n' > "$node_out"
run_deploy Success 0 v1.0.5 1
[[ "$rc" != 0 ]]
grep -Fxq 'Could not read the SSM command result.' "$err"
if grep -Fq 'SECRET-AWS-ERROR' "$out" "$err"; then fail; fi
pass

name='j - manual rollback skips the gate and sends the rollback command'
write_evidence > "$node_out"
printf '%s\n' 'SEATLY-MANUAL-ROLLED-BACK 1234567 v1.0.4' 'SEATLY-NODE-RUN-OK' >> "$node_out"
run_rollback Success 0 1234567
[[ "$rc" == 0 ]]
[[ ! -e "$scratch/gate.log" ]]
check_request 'SEATLY_ROLLBACK=1 SEATLY_ROLLBACK_REVISION=1234567 SEATLY_DRY_RUN=0 bash "$d/deploy/kubernetes/scripts/prod-node-run.sh"' \
  'Seatly PROD rollback to 1234567 mode 0'
grep -Fxq 'Sending PROD manual rollback to 1234567 to the node over SSM.' "$out"
grep -Fxq 'PROD manual rollback over SSM passed: PROD now runs 1234567 (v1.0.4).' "$out"
check_evidence
pass

name='k - manual rollback dry run'
printf 'SEATLY-NODE-RUN-OK\n' > "$node_out"
run_rollback Success 1 1234567
[[ "$rc" == 0 ]]
[[ ! -e "$scratch/gate.log" ]]
check_request 'SEATLY_ROLLBACK=1 SEATLY_ROLLBACK_REVISION=1234567 SEATLY_DRY_RUN=1 bash "$d/deploy/kubernetes/scripts/prod-node-run.sh"' \
  'Seatly PROD rollback to 1234567 mode 1'
grep -Fxq 'PROD manual rollback dry run over SSM passed for 1234567: nothing was changed; the smoke made one synthetic booking on the live release.' "$out"
pass

name='l - manual rollback success needs the matching marker'
printf 'SEATLY-NODE-RUN-OK\n' > "$node_out"
run_rollback Success 0 1234567
[[ "$rc" != 0 ]]
grep -Fxq 'Node output was incomplete (missing SEATLY-MANUAL-ROLLED-BACK).' "$err"
if grep -Fq 'over SSM passed' "$out"; then fail; fi
printf '%s\n' 'SEATLY-MANUAL-ROLLED-BACK 7654321 v1.0.4' 'SEATLY-NODE-RUN-OK' > "$node_out"
run_rollback Success 0 1234567
[[ "$rc" != 0 ]]
grep -Fxq 'Node output was incomplete (missing SEATLY-MANUAL-ROLLED-BACK).' "$err"
pass

name='m - failed manual rollback restored the live release'
write_evidence > "$node_out"
printf '%s\n' 'SEATLY-ROLLBACK-RESTORED abcdef1234567 v1.0.5' 'The manual rollback apply failed on the node.' >> "$node_out"
run_rollback Failed 0 1234567
[[ "$rc" != 0 ]]
grep -Fxq 'PROD manual rollback to 1234567 failed; PROD was restored to abcdef1234567 (v1.0.5) and the smoke test passed. The build stays red.' "$err"
check_evidence
if grep -Fq 'over SSM passed' "$out"; then fail; fi
pass

name='n - failed manual rollback and failed restore'
printf '%s\n' 'SEATLY-ROLLBACK-RESTORED abcdef1234567 v1.0.5' 'SEATLY-ROLLBACK-FAILED' > "$node_out"
run_rollback Failed 0 1234567
[[ "$rc" != 0 ]]
grep -Fxq 'PROD manual rollback to 1234567 failed and restoring the live release also failed. PROD needs manual action; see ci-results/prod.' "$err"
if grep -Fq 'was restored to' "$err"; then fail; fi
pass

name='o - manual rollback without a previous release'
printf 'SEATLY-ROLLBACK-UNAVAILABLE no previous release\n' > "$node_out"
run_rollback Failed 0 1234567
[[ "$rc" != 0 ]]
grep -Fxq 'PROD manual rollback refused: no previous release is saved on the node; nothing was changed.' "$err"
pass

name='p - markers are read only in their own mode'
printf 'SEATLY-ROLLED-BACK 1234567 v1.0.4\n' > "$node_out"
run_rollback Failed 0 1234567
no_rollback_message
printf 'SEATLY-ROLLBACK-UNAVAILABLE no saved release\n' > "$node_out"
run_rollback Failed 0 1234567
no_rollback_message
for marker in 'SEATLY-ROLLBACK-RESTORED 1234567 v1.0.4' 'SEATLY-ROLLBACK-UNAVAILABLE no previous release' \
    'SEATLY-MANUAL-ROLLED-BACK 1234567 v1.0.4'; do
  printf '%s\n' "$marker" > "$node_out"
  run_deploy Failed
  no_rollback_message
done
pass

name='q - invalid manual rollback input is refused before any AWS call'
printf 'SEATLY-NODE-RUN-OK\n' > "$node_out"
for confirm in '' ABCDEF1 abc123 'abc1234 x' 'abc1234;id' "$(printf 'a%.0s' {1..41})"; do
  run_rollback Success 0 "$confirm"
  [[ "$rc" != 0 ]]
  cmp -- "$err" <(printf 'Set SEATLY_CONFIRM_REVISION to the previous release revision to approve the rollback.\n')
  no_aws_call
done
run_rollback Success 0 1234567 2
[[ "$rc" != 0 ]]
cmp -- "$err" <(printf 'SEATLY_ROLLBACK must be 0 or 1.\n')
no_aws_call
run_rollback Success 2 1234567
[[ "$rc" != 0 ]]
cmp -- "$err" <(printf 'SEATLY_DRY_RUN must be 0 or 1.\n')
no_aws_call
pass

name='r - deploy mode still uses the gate and the deploy command'
printf 'SEATLY-NODE-RUN-OK\n' > "$node_out"
rm -f -- "$scratch/gate.log"
run_deploy Success
[[ "$rc" == 0 ]]
[[ "$(< "$scratch/gate.log")" == gate ]]
python3 - "$scratch/params.json" <<'PY'
import json
import sys
from pathlib import Path

request = json.loads(Path(sys.argv[1]).read_text())
assert request["Parameters"]["commands"][-1] == 'SEATLY_RELEASE_TAG=v1.0.5 SEATLY_DRY_RUN=0 bash "$d/deploy/kubernetes/scripts/prod-node-run.sh"'
assert request["Comment"] == "Seatly PROD deploy abcdef1234567 v1.0.5 mode 0"
assert not any("SEATLY_ROLLBACK" in command for command in request["Parameters"]["commands"])
PY
grep -Fxq 'Sending PROD deploy for abcdef1234567 (v1.0.5) to the node over SSM.' "$out"
pass

printf 'All prod-deploy-ssm tests passed.\n'
