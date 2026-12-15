#!/usr/bin/env bash
# Run as root on the k3s node after applying the monitoring overlay.
# Each run rotates monitor_ro's password and updates the exporter Secret.
# The script never prints the password or writes it to a local file.
set +x
set +a
set -euo pipefail
umask 077
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

fail() { printf '%s\n' "$*" >&2; exit 1; }
k() { k3s kubectl --request-timeout=60s "$@"; }

if [[ $# != 1 || ( ${1-} != seatly-dev && ${1-} != seatly-prod ) ]]; then
  printf 'Usage: %s <seatly-dev|seatly-prod>\n' "${0##*/}" >&2
  exit 2
fi
ns=$1
(( EUID == 0 )) || fail "Run as root on the k3s node"
k get namespace monitoring >/dev/null || fail "Cannot access namespace monitoring"
k -n "$ns" wait --for=condition=Ready pod/postgres-0 --timeout=180s >/dev/null ||
  fail "Pod $ns/postgres-0 is not Ready"

# Serialize rotations so overlapping runs cannot publish an older password.
exec 9<"$0"
flock -n 9 || fail "Another password rotation is running"
unset pw
if ! pw=$(openssl rand -hex 32 2>/dev/null); then
  pw=$(od -An -N32 -tx1 -v /dev/urandom | tr -d '[:space:]')
fi
[[ $pw =~ ^[0-9a-f]{64}$ ]] || fail "Could not generate a 32-byte password"

# POSTGRES_USER and MON_PW are expanded by the shell inside the pod.
# shellcheck disable=SC2016
{
  printf '%s\n' "$pw"
  cat <<'SQL'
SET log_statement = 'none';
SET log_min_error_statement = 'panic';
SET log_min_duration_statement = -1;
SET log_min_duration_sample = -1;
\getenv mon_pw MON_PW
BEGIN;
SELECT 'CREATE ROLE monitor_ro'
WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'monitor_ro')
\gexec
ALTER ROLE monitor_ro LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS INHERIT CONNECTION LIMIT 3 PASSWORD :'mon_pw';
ALTER ROLE monitor_ro SET default_transaction_read_only = on;
GRANT pg_monitor TO monitor_ro;
GRANT CONNECT ON DATABASE postgres TO monitor_ro;
COMMIT;
SQL
} | k -n "$ns" exec -i postgres-0 -c postgres -- sh -c \
  'IFS= read -r MON_PW && export MON_PW && exec psql -X -q -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres' \
  >/dev/null 2>&1 || fail "Could not update monitor_ro in $ns"
printf '%s\n' "monitor_ro role updated"

printf '%s' "$pw" | k -n monitoring create secret generic postgres-exporter-auth \
  --from-literal=DATA_SOURCE_USER=monitor_ro --from-file=DATA_SOURCE_PASS=/dev/stdin \
  --dry-run=client -o yaml 2>/dev/null | k apply --server-side --force-conflicts --field-manager=create-db-monitor -f - >/dev/null 2>&1 ||
  fail "Could not update Secret monitoring/postgres-exporter-auth; rerun to rotate again"
unset pw
k -n monitoring label --overwrite secret/postgres-exporter-auth \
  app.kubernetes.io/part-of=seatly-monitoring >/dev/null
printf '%s\n' "Secret monitoring/postgres-exporter-auth updated"

deployment=$(k -n monitoring get deployment/postgres-exporter --ignore-not-found -o name)
if [[ -n $deployment ]]; then
  k -n monitoring rollout restart deployment/postgres-exporter >/dev/null
  k -n monitoring rollout status deployment/postgres-exporter --timeout=120s >/dev/null
  printf '%s\n' "postgres-exporter restarted"
fi

printf "k3s kubectl -n %s exec postgres-0 -c postgres -- psql -X -U monitor_ro -d bookings_db -c 'SELECT count(*) FROM public.bookings'\n" "$ns"
printf '%s\n' "expected: permission denied (monitor_ro has no CONNECT on bookings_db)"
