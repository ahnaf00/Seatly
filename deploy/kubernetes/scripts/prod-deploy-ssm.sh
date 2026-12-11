#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

fail() { printf '%s\n' "$*" >&2; exit 1; }
repo=$(git -C "$(dirname -- "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
cd "$repo"
# Jenkins PROD deploy through SSM Run Command, no tunnel or MFA (#660605).
source "$repo/deploy/kubernetes/scripts/prod-gate.sh"
prod_gate
[[ $# == 0 ]] || fail 'Configure this script through environment variables only.'
export AWS_REGION=ap-southeast-1 AWS_DEFAULT_REGION=ap-southeast-1 AWS_PAGER=''
for tool in aws jq tar base64 python3; do
  command -v "$tool" > /dev/null || fail "$tool is required."
done
source "$repo/deploy/kubernetes/scripts/prod-instance.sh"
instance=$(resolve_prod_instance) || fail 'Cannot find the PROD node.'

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tar -czf "$tmp/bundle.tgz" --exclude='__pycache__' --exclude='.release.*' --exclude='*.md' \
  deploy/kubernetes/base deploy/kubernetes/overlays/prod deploy/kubernetes/scripts/prod-apply.sh \
  deploy/kubernetes/scripts/prod-smoke.py deploy/kubernetes/scripts/prod-node-run.sh
b64=$(base64 -w0 < "$tmp/bundle.tgz")
(( ${#b64} <= 40000 )) || fail 'The deploy bundle is too large for SSM Run Command.'
printf 'Deploy bundle: %s bytes (%s bytes base64).\n' "$(wc -c < "$tmp/bundle.tgz")" "${#b64}"

commands=(
  '#!/usr/bin/env bash'
  'set -euo pipefail'
  'umask 077'
  'd=$(mktemp -d /tmp/seatly-deploy.XXXXXXXX)'
  "trap 'rm -rf -- \"\$d\"' EXIT"
)
for ((i=0; i<${#b64}; i+=4000)); do
  commands+=("printf %s '${b64:i:4000}' >> \"\$d/bundle.b64\"")
done
commands+=(
  'base64 -d "$d/bundle.b64" | tar -xzf - -C "$d"'
  "SEATLY_RELEASE_TAG=$tag SEATLY_DRY_RUN=$mode bash \"\$d/deploy/kubernetes/scripts/prod-node-run.sh\""
)
comment="Seatly PROD deploy $revision $tag mode $mode"
jq -n --arg instance "$instance" --arg comment "${comment:0:99}" --args '{
  DocumentName: "AWS-RunShellScript",
  InstanceIds: [$instance],
  TimeoutSeconds: 120,
  Comment: $comment,
  Parameters: {commands: $ARGS.positional, executionTimeout: ["3600"]}
}' "${commands[@]}" > "$tmp/params.json"

action=deploy
if [[ $mode == 1 ]]; then
  action='dry run'
fi
printf 'Sending PROD %s for %s (%s) to the node over SSM.\n' "$action" "$revision" "$tag"
command_id=$(aws ssm send-command --cli-input-json "file://$tmp/params.json" --query Command.CommandId --output text 2>"$tmp/send.err") || fail 'SSM send-command failed.'
[[ $command_id =~ ^[0-9a-f-]{36}$ ]] || fail 'Invalid command ID from SSM.'

invocation=(ssm get-command-invocation --command-id "$command_id" --instance-id "$instance")
start=$SECONDS
deadline=$((start + 3900))
next_progress=$((start + 60))
errors=0
while (( SECONDS < deadline )); do
  remaining=$((deadline - SECONDS))
  (( remaining > 0 )) || break
  if status=$(timeout "${remaining}s" aws "${invocation[@]}" --query Status --output text 2>"$tmp/status.err"); then
    errors=0
  else
    status=Pending
    if [[ $(<"$tmp/status.err") == *InvocationDoesNotExist* ]]; then
      errors=0
    else
      (( ++errors < 6 )) || fail 'Could not read the SSM command status.'
    fi
  fi
  case "$status" in
    Pending|InProgress|Delayed|Cancelling) ;;
    *) break ;;
  esac
  if (( SECONDS >= next_progress )); then
    printf 'SSM command %s after %s seconds.\n' "$status" "$((SECONDS - start))"
    next_progress=$((SECONDS + 60))
  fi
  remaining=$((deadline - SECONDS))
  (( remaining > 0 )) || break
  sleep "$((remaining < 10 ? remaining : 10))"
done
(( SECONDS < deadline )) || fail 'Timed out waiting for the SSM command.'

aws "${invocation[@]}" --output json > "$tmp/result.json"
jq -r '.StandardErrorContent // "" | select(length > 0) | "Node stderr:\n" + .' "$tmp/result.json" >&2
filter_failed=0
python3 - "$tmp/result.json" "$repo/ci-results/prod" <<'PY' || filter_failed=1
import base64
import json
import re
import sys
from pathlib import Path

result, evidence = map(Path, sys.argv[1:])
with result.open(encoding="utf-8") as source:
    lines = iter(json.load(source)["StandardOutputContent"].splitlines())
evidence.mkdir(parents=True, exist_ok=True)
ok = False
for line in lines:
    if line.startswith("SEATLY-FILE-BEGIN "):
        name = line[len("SEATLY-FILE-BEGIN "):]
        if not re.fullmatch(r"[A-Za-z0-9._-]+", name) or name in {".", ".."}:
            sys.exit("Invalid evidence filename.")
        payload = next(lines, None)
        if payload is None or next(lines, None) != "SEATLY-FILE-END":
            sys.exit(f"Incomplete evidence block for {name}.")
        try:
            data = base64.b64decode(payload, validate=True)
            with (evidence / name).open("xb") as output:
                output.write(data)
        except FileExistsError:
            sys.exit(f"Refusing to overwrite ci-results/prod/{name}.")
        except ValueError:
            sys.exit(f"Invalid base64 evidence for {name}.")
        print(f"Saved ci-results/prod/{name}")
    else:
        print(line)
        if line == "SEATLY-NODE-RUN-OK":
            ok = True
sys.exit(0 if ok else 1)
PY
[[ $status == Success ]] || fail "SSM command ended with status $status."
[[ $filter_failed == 0 ]] || fail 'Node output was incomplete (missing SEATLY-NODE-RUN-OK).'
if [[ $mode == 1 ]]; then
  printf 'PROD dry run over SSM passed for %s: cluster objects unchanged; the smoke made one synthetic booking on the live release.\n' "$revision"
else
  printf 'PROD deploy over SSM passed for %s (%s).\n' "$revision" "$tag"
fi
