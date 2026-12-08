#!/usr/bin/env bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
ns=seatly-dev
kubectl get node seatly-dev >/dev/null
kubectl apply -f namespace.yaml
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
declare -A values
if [[ -f secrets.env ]]; then
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    [[ -z $line || $line == \#* ]] && continue
    key=${line%%=*}
    [[ $line == *=* && $key =~ ^[A-Z][A-Z0-9_]*$ ]] || { echo "Invalid secrets.env entry" >&2; exit 1; }
    values[$key]=${line#*=}
  done < secrets.env
fi
# Preserve the logins of existing PVCs if a file was accidentally removed.
existing=$(kubectl -n "$ns" get secret seatly-postgres --ignore-not-found -o name)
while IFS='=' read -r key _; do
  if [[ -z ${values[$key]:-} ]]; then
    [[ -z $existing ]] || { echo "Restore the missing $key from the original DEV secrets file" >&2; exit 1; }
    case "$key" in
      *_APP_KEY) values[$key]="base64:$(openssl rand -base64 32)" ;;
      *) values[$key]=$(openssl rand -hex 32) ;;
    esac
  fi
  printf '%s=%s\n' "$key" "${values[$key]}" >> "$tmp/all"
done < secrets.env.example
if ! cmp -s "$tmp/all" secrets.env; then
  # The temporary file lives on the same filesystem and in an ignored directory.
  mkdir -p release
  cp "$tmp/all" release/.secrets.tmp
  mv -f release/.secrets.tmp secrets.env
fi

apply_secret() {
  local name=$1 pair
  shift
  for pair do
    printf '%s=%s\n' "${pair%%:*}" "${values[${pair##*:}]}" >> "$tmp/$name"
  done
  kubectl -n "$ns" create secret generic "seatly-$name" --from-env-file="$tmp/$name" \
    --dry-run=client -o yaml | kubectl apply -f -
}
apply_secret postgres POSTGRES_PASSWORD EVENTS_DB_PASSWORD BOOKINGS_DB_PASSWORD PAYMENTS_DB_PASSWORD
apply_secret redis REDIS_BOOKING_PRODUCER_PASSWORD REDIS_TICKET_WORKER_PASSWORD
apply_secret event DB_PASSWORD:EVENTS_DB_PASSWORD APP_KEY:EVENT_SERVICE_APP_KEY ADMIN_API_TOKEN
apply_secret booking DB_PASSWORD:BOOKINGS_DB_PASSWORD APP_KEY:BOOKINGS_APP_KEY ADMIN_API_TOKEN
apply_secret relay DB_PASSWORD:BOOKINGS_DB_PASSWORD APP_KEY:BOOKINGS_APP_KEY REDIS_PASSWORD:REDIS_BOOKING_PRODUCER_PASSWORD
apply_secret payment DB_PASSWORD:PAYMENTS_DB_PASSWORD
apply_secret worker REDIS_PASSWORD:REDIS_TICKET_WORKER_PASSWORD TICKET_HMAC_KEY
