#!/usr/bin/env bash
set -euo pipefail
umask 077

# The host reads values with the node instance profile. Pods never receive AWS credentials (PLT-MH7-01, PLT-MH7-07).
kubectl="k3s kubectl"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
export AWS_DEFAULT_REGION=ap-southeast-1
ns=seatly-prod
prefix=/trainee-30248/seatly/prod
aws=/snap/bin/aws
[[ -x $aws ]] || aws=$(command -v aws)

$kubectl wait --for=create "namespace/$ns" --timeout=180s

tmp=$(mktemp -d)
trap 'rm -f -- "$tmp"/*; rmdir -- "$tmp"' EXIT
declare -A values
for key in POSTGRES_PASSWORD EVENTS_DB_PASSWORD BOOKINGS_DB_PASSWORD PAYMENTS_DB_PASSWORD \
  EVENT_SERVICE_APP_KEY BOOKINGS_APP_KEY ADMIN_API_TOKEN REDIS_BOOKING_PRODUCER_PASSWORD \
  REDIS_TICKET_WORKER_PASSWORD TICKET_HMAC_KEY EXPORT_DB_PASSWORD; do
  for attempt in 1 2 3 4 5; do
    if values[$key]=$("$aws" ssm get-parameter --with-decryption --name "$prefix/$key" \
      --query Parameter.Value --output text 2>/dev/null) && [[ -n ${values[$key]} && ${values[$key]} != None ]]; then
      break
    fi
    if (( attempt == 5 )); then
      printf 'Failed to load %s\n' "$key" >&2
      exit 1
    fi
    sleep 5
  done
done

apply_secret() {
  local name=$1 pair
  shift
  for pair do
    printf '%s=%s\n' "${pair%%:*}" "${values[${pair##*:}]}" >> "$tmp/$name"
  done
  # A rejected manifest or malformed env file can appear in kubectl diagnostics.
  if ! $kubectl -n "$ns" create secret generic "seatly-$name" --from-env-file="$tmp/$name" \
    --dry-run=client -o yaml 2>/dev/null | $kubectl apply -f - 2>/dev/null; then
    printf 'Failed to apply seatly-%s\n' "$name" >&2
    exit 1
  fi
}

apply_secret postgres POSTGRES_PASSWORD EVENTS_DB_PASSWORD BOOKINGS_DB_PASSWORD PAYMENTS_DB_PASSWORD
apply_secret redis REDIS_BOOKING_PRODUCER_PASSWORD REDIS_TICKET_WORKER_PASSWORD
apply_secret event DB_PASSWORD:EVENTS_DB_PASSWORD APP_KEY:EVENT_SERVICE_APP_KEY ADMIN_API_TOKEN
apply_secret booking DB_PASSWORD:BOOKINGS_DB_PASSWORD APP_KEY:BOOKINGS_APP_KEY ADMIN_API_TOKEN
apply_secret relay DB_PASSWORD:BOOKINGS_DB_PASSWORD APP_KEY:BOOKINGS_APP_KEY REDIS_PASSWORD:REDIS_BOOKING_PRODUCER_PASSWORD
apply_secret payment DB_PASSWORD:PAYMENTS_DB_PASSWORD
apply_secret worker REDIS_PASSWORD:REDIS_TICKET_WORKER_PASSWORD TICKET_HMAC_KEY

apply_secret export EXPORT_DB_PASSWORD

printf '%s\n' 'Synced 8 Secrets from SSM into seatly-prod'
