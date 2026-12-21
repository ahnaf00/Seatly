#!/usr/bin/env bash
set -euo pipefail
set +x
umask 077
export LC_ALL=C

fail() { printf '%s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'HELP'
Usage: restore.sh (--local DIR | --s3 PREFIX) --target NAME --target-isolated [--verify-only]
NAME must start with drill- and identify a new private target. Use --verify-only
to check a set without starting either database. A load requires a non-root
Linux user and SEATLY_RESTORE_ROOT (absolute private directory). S3 downloads
also require this directory. See README.md for prerequisites and evidence.
HELP
}

local_dir= prefix= target= isolated=0 verify=0
started=$(date -u +%Y-%m-%dT%H:%M:%SZ)
while (( $# )); do
  case $1 in
    --help|-h) usage; exit 0 ;;
    --local|--s3|--target)
      (( $# >= 2 )) && [[ -n $2 && $2 != --* ]] || fail "Missing value for $1"
      case $1 in
        --local) local_dir=$2 ;;
        --s3) prefix=$2 ;;
        --target) target=$2 ;;
      esac
      shift 2 ;;
    --target-isolated) isolated=1; shift ;;
    --verify-only) verify=1; shift ;;
    *) fail "Unknown argument. See --help." ;;
  esac
done
(( isolated )) || fail "Refusing restore without --target-isolated"
[[ $target =~ ^drill-[a-z0-9][a-z0-9-]{0,31}$ && $target != *prod* ]] || fail "Invalid isolated target name"
[[ -n $local_dir && -z $prefix || -z $local_dir && -n $prefix ]] || fail "Select exactly one backup source"
sql=$(cd -- "$(dirname -- "$0")" && pwd -P)/verify-restore.sql
data=(roles.sql events_db.dump bookings_db.dump payments_db.dump redis-data.tar)
files=("${data[@]}" manifest.txt SHA256SUMS)
if [[ -n $local_dir ]]; then
  local_dir=$(cd -- "$local_dir" && pwd -P) || fail "Cannot open backup directory"
  for file in "${files[@]}"; do
    [[ -f $local_dir/$file && ! -L $local_dir/$file && -s $local_dir/$file ]] || fail "Missing or invalid $file"
  done
fi
if (( ! verify )) || [[ -n $prefix ]]; then
  root=${SEATLY_RESTORE_ROOT-}
  [[ $root =~ ^/[a-zA-Z0-9_/-]+$ && -d $root && -O $root ]] || fail "Set an owned, private restore root"
  [[ $(realpath -- "$root") == "$root" && $(stat -c %a -- "$root") == 700 ]] || fail "Restore root must be canonical and mode 0700"
  work=$root/$target
  mkdir -m 700 -- "$work" || fail "Target must be new. Choose another drill name."
  mkdir -- "$work/set"
  cd -- "$work/set"
  if [[ -n $prefix ]]; then
    [[ $prefix == s3://*/* ]] || fail "Expected a dated S3 backup prefix"
    for file in "${files[@]}"; do
      aws s3 cp --only-show-errors "${prefix%/}/$file" "$file" 2>/dev/null || fail "Could not download $file"
    done
  else
    for file in "${files[@]}"; do cp -- "$local_dir/$file" "$file"; done
  fi
else
  cd -- "$local_dir"
fi

# Hash raw bytes on every platform. backup.sh writes GNU's Linux checksum list.
sha256sum --binary -- "${data[@]}" manifest.txt | sed 's/ \*/  /' | cmp -s - SHA256SUMS ||
  fail "SHA256SUMS mismatch or incomplete backup set"
python3 - <<'PY'
from datetime import datetime
from pathlib import Path
import re
import tarfile

def require(condition, message):
    if not condition:
        raise SystemExit(message)

manifest = {}
for line in Path("manifest.txt").read_text(encoding="utf-8").splitlines():
    key, sep, value = line.partition("=")
    require(sep and value and key not in manifest, "Malformed or duplicate manifest field")
    manifest[key] = value

def field(key, pattern):
    require(re.fullmatch(pattern, manifest.get(key, "")), "Invalid manifest field: " + key)
    return manifest[key]

utc = r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}"
stamp = field("created_utc", utc + "Z")
def check_date(value):
    try:
        datetime.fromisoformat(value[:-1])
    except ValueError:
        raise SystemExit("Invalid UTC date in manifest")
check_date(stamp)
field("namespace", r"[a-z0-9-]+")
field("release_revision", r"[a-zA-Z0-9.,_-]+")
field("databases", "events_db,bookings_db,payments_db")
total, confirmed, amount = (int(field(k, "[0-9]+")) for k in
                           ("bookings_total", "bookings_confirmed", "confirmed_amount_minor"))
require(confirmed <= total and (confirmed or not amount), "Inconsistent booking summary")
uuid = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
field("latest_confirmed_booking_id", uuid if confirmed else "none")
latest = field("latest_confirmed_at", utc + r"\.[0-9]{6}Z" if confirmed else "none")
if confirmed:
    check_date(latest)
for name in ("roles.sql", "events_db.dump", "bookings_db.dump", "payments_db.dump", "redis-data.tar"):
    size = Path(name).stat().st_size
    require(size and field("size_" + name, "[0-9]+") == str(size), "Manifest size mismatch: " + name)

with tarfile.open("redis-data.tar", "r:") as archive:
    members = archive.getmembers()
    paths = set()
    for entry in members:
        name = entry.name.removeprefix("./")
        require((entry.isfile() or entry.isdir()) and name not in paths and
                re.fullmatch(r"[A-Za-z0-9._/-]+", name) and not name.startswith("/") and
                ".." not in name.split("/"), "Unsafe Redis archive member")
        paths.add(name)
    require(any(m.isfile() and m.name.removeprefix("./") in
                ("appendonlydir/appendonly.aof.manifest", "dump.rdb") for m in members),
            "Redis persistence file missing")
    require(str(len(members)) == field("redis_files", "[1-9][0-9]*"), "Redis entry count mismatch")
PY
printf 'Manifest and all six SHA-256 checksums passed.\n'
(( ! verify )) || exit 0

(( EUID != 0 )) || fail "Use an unprivileged restore user"
for cmd in initdb pg_ctl pg_restore psql redis-server redis-cli; do
  command -v "$cmd" >/dev/null || fail "Required program missing: $cmd"
done
[[ $(pg_ctl --version) == *' 16.'* && $(redis-server --version) == *'v=7.4.'* ]] || fail "Use PostgreSQL 16 and Redis 7.4"
[[ -r $sql ]] || fail "Verification SQL missing"
for db in events_db bookings_db payments_db; do
  pg_restore --list "$db.dump" >/dev/null 2>&1 || fail "Invalid custom dump for $db"
done
mkdir -- "$work/socket" "$work/redis" "$work/check"
# Only these generated local settings reach the database clients and servers.
sock=$work/socket
(( ${#sock} < 82 )) || fail "Restore root is too long for local sockets"
local_run() { env -i PATH="$PATH" LC_ALL=C PGHOST="$sock" PGUSER=restore_admin "$@" 2>>"$work/restore.log"; }
pg() { local_run psql -X -w -qAt -v ON_ERROR_STOP=1 --dbname "$1" "${@:2}"; }
redis() { local_run redis-cli -e --raw -s "$sock/redis" "$@"; }
pg_up=0
redis_up=0
stop_stores() {
  local failed=0
  if (( redis_up )); then
    if redis shutdown nosave >/dev/null; then redis_up=0; else failed=1; fi
  fi
  if (( pg_up )); then
    if local_run pg_ctl -D "$work/postgres" -m fast -w stop >/dev/null; then pg_up=0; else failed=1; fi
  fi
  return "$failed"
}
trap 'stop_stores' EXIT
trap 'exit 1' HUP INT TERM
local_run initdb -D "$work/postgres" -U restore_admin --encoding=UTF8 --auth-local=trust --auth-host=reject >/dev/null
local_run pg_ctl -D "$work/postgres" -l "$work/postgres.log" \
  -o "-c listen_addresses='' -k $sock" -w start >/dev/null
pg_up=1
# The isolated cluster uses its own administrator to grant role memberships.
sed -E '/^GRANT /s/ GRANTED BY ("([^"]|"")*"|[^[:space:]";]+);$/;/' roles.sql >"$work/roles.load.sql" || fail "Could not write role load copy"
pg postgres -1 -f "$work/roles.load.sql" >/dev/null 2>&1 || fail "Role restore failed"
for db in events_db bookings_db payments_db; do
  # --create restores the archived database name, owner and database ACLs.
  local_run pg_restore --exit-on-error --create --dbname=postgres "$db.dump" >/dev/null 2>&1 || fail "Restore failed for $db"
done

tar --no-same-owner --no-same-permissions -xf redis-data.tar -C "$work/redis"
aof=no
if [[ -d $work/redis/appendonlydir ]]; then
  [[ -s $work/redis/appendonlydir/appendonly.aof.manifest ]] || fail "Incomplete Redis AOF set"
  aof=yes
fi
local_run redis-server --port 0 --unixsocket "$sock/redis" --unixsocketperm 700 \
  --dir "$work/redis" --appendonly "$aof" --aof-load-truncated no --save '' \
  --daemonize yes --pidfile "$work/redis.pid" --logfile "$work/redis.log"
redis_up=1
for ((i=0; i<120; i++)); do
  if [[ $(redis ping 2>/dev/null) == PONG ]]; then break; fi
  sleep 1
done
[[ $(redis ping 2>/dev/null) == PONG ]] || fail "Redis persistence did not load"
cd -- "$work/check"
stream=seatly:booking.confirmed
stream_length=$(redis xlen "$stream") || fail "Cannot inspect confirmation stream"
stream_last=$(redis eval_ro "local r=redis.call('XREVRANGE',KEYS[1],'+','-','COUNT',1); return r[1] and r[1][1] or 'none'" 1 "$stream") ||
  fail "Cannot inspect retained confirmation boundary"
[[ $stream_length =~ ^[0-9]+$ && ( $stream_last == none || $stream_last =~ ^[0-9]+-[0-9]+$ ) ]] ||
  fail "Invalid confirmation stream summary"
# Project only the columns needed for cross-store joins. No application writers run.
pg events_db -c 'COPY (SELECT id, venue_id FROM events) TO STDOUT' > events
pg events_db -c 'COPY (SELECT id, venue_id FROM seats) TO STDOUT' > seats
pg events_db -c 'COPY (SELECT id, booking_id, event_id, seat_id, status FROM seat_holds) TO STDOUT' > holds
pg payments_db -c 'COPY (SELECT id, booking_id, status, currency, amount_minor FROM payments) TO STDOUT' > payments
pg payments_db -c 'COPY (SELECT payment_id, currency, amount_minor FROM ledger_entries) TO STDOUT' > ledger
redis --scan --pattern 'ticket:*' | sort -u > ticket-keys
uuid='[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}'
while IFS= read -r key; do
  [[ $key =~ ^ticket:($uuid)$ ]] || fail "Invalid ticket key"
  ref=$(redis hget "$key" ticket_ref) || fail "Invalid ticket hash"
  issued_len=$(redis hstrlen "$key" issued_at) || fail "Could not read ticket issuance"
  [[ $ref =~ ^TKT-[A-Z2-7]{20}$ && $issued_len =~ ^[1-9][0-9]*$ ]] || fail "Incomplete ticket hash"
  printf '%s\t%s\n' "${key#ticket:}" "$ref"
done < ticket-keys > tickets
# Temporary projections live only in this session. Verification itself is read-only.
{
  cat <<'SQL'
CREATE TEMP TABLE events(id bigint PRIMARY KEY, venue_id bigint);
CREATE TEMP TABLE seats(id bigint PRIMARY KEY, venue_id bigint);
CREATE TEMP TABLE seat_holds(id uuid PRIMARY KEY, booking_id uuid, event_id bigint, seat_id bigint, status text);
CREATE TEMP TABLE payments(id uuid PRIMARY KEY, booking_id uuid, status text, currency text, amount_minor integer);
CREATE TEMP TABLE ledger_entries(payment_id uuid, currency text, amount_minor integer);
CREATE TEMP TABLE tickets(booking_id uuid PRIMARY KEY, ticket_ref text UNIQUE);
\copy events from 'events'
\copy seats from 'seats'
\copy seat_holds from 'holds'
\copy payments from 'payments'
\copy ledger_entries from 'ledger'
\copy tickets from 'tickets'
SQL
  cat -- "$sql"
} | pg bookings_db > checks.txt 2>/dev/null || fail "Cross-store verification query failed"
for key in bookings_total bookings_confirmed confirmed_amount_minor latest_confirmed_booking_id latest_confirmed_at; do
  expected=$(grep "^$key=" "$work/set/manifest.txt")
  grep -Fxq -- "$expected" checks.txt || fail "Restored $key differs from manifest"
done
if grep -Eq '^invalid_[^=]+=[1-9]' checks.txt || ! grep -q '^latest_confirmed_booking_id=' checks.txt; then
  fail "Linked record verification failed. Inspect private check/checks.txt."
fi
stop_stores || fail "Could not stop isolated stores"
{
  grep -E '^(created_utc|namespace|release_revision)=' "$work/set/manifest.txt"
  printf 'sha256=PASS (6/6)\ntarget=%s\n' "$target"
  printf 'restore_started_utc=%s\nrestore_finished_utc=%s\n' "$started" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'stream_entries=%s\nlatest_retained_stream_id=%s\n' "$stream_length" "$stream_last"
  sha256sum -- "$work/set/manifest.txt" | awk '{print "manifest_sha256=" $1}'
  cat checks.txt
} > "$work/result.tmp"
mv -- "$work/result.tmp" "$work/result.txt"
printf 'Restore verified. Evidence is in the target directory, result.txt.\n'
