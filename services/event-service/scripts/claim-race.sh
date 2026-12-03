#!/usr/bin/env bash
set -euo pipefail

endpoint="http://127.0.0.1:${MANAGEMENT_PORT:-8081}/internal/holds"
event_id=${EVENT_ID:-1}
seat_id=${SEAT_ID:-2}
[[ $event_id =~ ^[1-9][0-9]*$ && $seat_id =~ ^[1-9][0-9]*$ ]] || exit 2

claim() {
    local booking response body status hold
    # Random UUIDv4 with the request number in the tail to guarantee distinct IDs.
    printf -v booking '%04x%04x-%04x-4%03x-8%03x-%04x%04x%04x' \
        "$RANDOM" "$RANDOM" "$RANDOM" "$((RANDOM % 4096))" "$((RANDOM % 4096))" "$RANDOM" "$RANDOM" "$1"
    body=$(printf '{"event_id":%s,"seat_id":%s,"booking_id":"%s"}' "$event_id" "$seat_id" "$booking")
    if ! response=$(curl --silent --show-error --max-time 90 --header 'Content-Type: application/json' \
        --data "$body" --write-out $'\n%{http_code}' "$endpoint"); then
        printf '000\n'
        return
    fi
    status=${response##*$'\n'}
    hold=$(sed -n 's/.*"hold_id":"\([0-9a-f-]*\)".*/\1/p' <<< "$response")
    printf '%s %s\n' "$status" "$hold"
}

results=$(
    for ((i=1; i<=20; i++)); do claim "$i" & done
    wait
)
created=0
conflicts=0
while read -r status hold; do
    case "$status" in
        201)
            created=$((created + 1))
            # Release only a claim made by this run so the script can be repeated.
            if [[ -z $hold ]] || ! curl --fail --silent --show-error --max-time 30 \
                -X POST "$endpoint/$hold/release" >/dev/null; then
                echo 'FAIL: could not release the winning hold' >&2
                exit 1
            fi
            ;;
        409) conflicts=$((conflicts + 1)) ;;
        *) echo "Unexpected HTTP status $status" >&2 ;;
    esac
done <<< "$results"

if ((created == 1 && conflicts == 19)); then
    echo 'PASS: 20 requests, 1 HTTP 201, 19 HTTP 409'
else
    echo "FAIL: 20 requests, $created HTTP 201, $conflicts HTTP 409" >&2
    exit 1
fi
