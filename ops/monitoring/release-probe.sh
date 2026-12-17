#!/usr/bin/env bash
# Release probe (#660613). Run it in the DEV VM during a release.
#   1. Checks / and /api/events in order and writes each result to the CSV.
#   2. Prints failures as they happen and reports the counts every minute.
#   3. Prints and saves the summary on Ctrl+C or SIGTERM.
# Usage: bash /seatly/ops/monitoring/release-probe.sh <dev|prod> <out.csv> [interval_seconds]
# The PROD check does not verify the certificate. Traefik serves its self-signed
# default certificate, the same limit as the Blackbox probe.
set -euo pipefail
set +x

usage() {
  printf '%s\n' 'Usage: bash /seatly/ops/monitoring/release-probe.sh <dev|prod> <out.csv> [interval_seconds]' >&2
  exit 2
}

[[ $# == 2 || $# == 3 ]] || usage
environment=$1
out=$2
[[ $environment == dev || $environment == prod ]] || usage
[[ -n $out ]] || usage
[[ ${3-2} =~ ^0*([1-9]|[1-5][0-9]|60)$ ]] || usage
interval=${BASH_REMATCH[1]}
summary=${out%.csv}-summary.txt
for path in "$out" "$summary"; do
  if [[ -e $path || -L $path ]]; then
    printf 'File already exists: %s\n' "$path" >&2
    usage
  fi
done

for tool in curl date; do
  if ! command -v "$tool" > /dev/null; then
    printf '%s is required.\n' "$tool" >&2
    exit 1
  fi
done

base=http://192.168.56.10
curl_options=()
if [[ $environment == prod ]]; then
  base=https://prod.seatly.internal
  hosts=/etc/seatly-monitoring/blackbox/hosts
  if ! address=$(awk '
    { sub(/#.*/, "") }
    $2 == "prod.seatly.internal" {
      matches++
      address = $1
    }
    END {
      if (matches != 1 || split(address, octet, /[.]/) != 4) exit 1
      for (i = 1; i <= 4; i++)
        if (octet[i] !~ /^[0-9]+$/ || length(octet[i]) > 3 || octet[i] + 0 > 255) exit 1
      print address
    }
  ' "$hosts" 2> /dev/null); then
    printf '%s\n' 'No PROD address in /etc/seatly-monitoring/blackbox/hosts. Start ops/monitoring/prod-tunnel.sh first.' >&2
    exit 1
  fi
  curl_options=(--resolve "prod.seatly.internal:443:$address" -k)
fi

targets=(/ /api/events)
probes=(0 0)
failures=(0 0)
first=none
last=none
child=
stopping=0
utc() { date -u +%Y-%m-%dT%H:%M:%SZ; }

stop() {
  trap '' INT TERM
  stopping=1
  if [[ -n $child ]]; then
    kill "$child" 2> /dev/null || true
  fi
}

print_summary() {
  printf 'Release probe summary (#660613)\n'
  printf 'Environment: %s\n' "$environment"
  printf 'Interval: %s s, timeout 10 s, success = HTTP 2xx\n' "$interval"
  printf 'First probe (UTC): %s\nLast probe (UTC): %s\n' "$first" "$last"
  printf 'Probes: %d (/: %d, /api/events: %d)\n' "$((probes[0] + probes[1]))" "${probes[@]}"
  printf 'Failures: %d (/: %d, /api/events: %d)\n' "$((failures[0] + failures[1]))" "${failures[@]}"
  printf 'CSV: %s\n' "$out"
}

# Wait on a pipe so a signal can interrupt curl or sleep, and a minute can
# expire during either one. Curl writes its timing just before closing the pipe.
run_and_wait() {
  local fd part remaining read_exit
  command_output=
  command_exit=0
  exec {fd}< <(exec "$@")
  child=$!
  if (( stopping )); then
    kill "$child" 2> /dev/null || true
  fi
  while (( ! stopping )); do
    remaining=$((next_progress - SECONDS))
    if (( remaining <= 0 )); then
      printf '%s %d probes, %d failures\n' "$(utc)" "$((probes[0] + probes[1]))" "$((failures[0] + failures[1]))"
      next_progress=$((SECONDS + 60))
      continue
    fi
    read_exit=0
    IFS= read -r -u "$fd" -t "$remaining" part || read_exit=$?
    command_output+=${part-}
    (( read_exit > 128 )) || break
  done
  wait "$child" || command_exit=$?
  exec {fd}<&-
  child=
}

set -C
trap stop INT TERM
exec 3> "$out"
printf 'utc,target,http_code,seconds,curl_exit,result\n' >&3
printf 'Probing %s every %s s into %s. Ctrl+C stops and prints the summary.\n' "$environment" "$interval" "$out"
next_progress=$((SECONDS + 60))
while (( ! stopping )); do
  for i in "${!targets[@]}"; do
    target=${targets[i]}
    run_and_wait curl -s -o /dev/null -L --max-redirs 5 --max-time 10 \
      -w '%{http_code} %{time_total}' "${curl_options[@]}" "$base$target"
    (( ! stopping )) || break
    code=${command_output%% *}
    seconds=${command_output#* }
    result=fail
    if (( command_exit != 0 )); then
      code=000
    elif [[ $code == 2[0-9][0-9] ]]; then
      result=ok
    fi
    if ! timestamp=$(utc); then
      (( stopping )) && break
      exit 1
    fi
    last=$timestamp
    [[ $first != none ]] || first=$last
    printf '%s,%s,%s,%s,%d,%s\n' "$last" "$target" "$code" "${seconds:-0}" "$command_exit" "$result" >&3
    ((probes[i] += 1))
    if [[ $result == fail ]]; then
      ((failures[i] += 1))
      printf '%s FAIL %s http=%s curl_exit=%d\n' "$last" "$target" "$code" "$command_exit"
    fi
  done
  (( ! stopping )) || break
  run_and_wait sleep "$interval"
done
print_summary
print_summary > "$summary"
exit 0
