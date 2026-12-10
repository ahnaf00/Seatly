#!/usr/bin/env bash
set -euo pipefail
umask 077

# The host timer backs up PostgreSQL and Redis at 17:30 Asia/Dhaka before the 18:00 stop.
# Per the technical specification, the service window has ended and there is no traffic
# to change data between captures. Only the host uploads to S3. Pods hold no AWS credentials.
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
export AWS_DEFAULT_REGION=ap-southeast-1
export LC_ALL=C

fail() { printf '%s\n' "$*" >&2; exit 1; }

ns=${SEATLY_BACKUP_NAMESPACE-seatly-prod}
root=${SEATLY_BACKUP_DIR-/var/lib/seatly/backup}
upload=${SEATLY_BACKUP_UPLOAD-1}
[[ $ns =~ ^[a-z0-9-]+$ ]] || fail "SEATLY_BACKUP_NAMESPACE must match ^[a-z0-9-]+$"
[[ $root == /* ]] || fail "SEATLY_BACKUP_DIR must be an absolute path"
[[ $upload == 0 || $upload == 1 ]] || fail "SEATLY_BACKUP_UPLOAD must be 0 or 1"
if [[ $upload == 1 ]]; then
  [[ ${BACKUP_BUCKET-} =~ ^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$ ]] || fail "Invalid BACKUP_BUCKET"
  [[ ${BACKUP_ROLE_ARN-} =~ ^arn:aws:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_-]+$ ]] || fail "Invalid BACKUP_ROLE_ARN"
  aws=/snap/bin/aws
  [[ -x $aws ]] || aws=$(command -v aws) || fail "AWS CLI is required for upload"
fi

exec 9>/run/seatly-backup.lock
flock -n 9 || fail "A backup is already running"
k() { k3s kubectl -n "$ns" --request-timeout=60s "$@"; }

ts=$(date -u +%Y%m%dT%H%M%SZ)
trap 'if (( $? != 0 )); then printf "Backup %s failed\n" "$ts" >&2; fi' EXIT
dir="$root/$ts"
[[ ! -L $root && ( ! -e $root || -O $root ) ]] || fail "Backup root must be owned by the current user and cannot be a symlink"
install -d -m 0700 -- "$root"
free_kib=$(df -Pk -- "$root" | awk 'END {print $4}')
[[ $free_kib =~ ^[0-9]+$ ]] && (( free_kib >= 524288 )) || fail "Backup root needs at least 512 MiB free"
[[ ! -e $dir && ! -L $dir ]] || fail "Backup directory already exists: $dir"
install -d -m 0700 -- "$dir"
cd -- "$dir"
k wait --for=condition=Ready pod/postgres-0 pod/redis-0 --timeout=180s

k exec postgres-0 -c postgres -- sh -c \
  'exec pg_dumpall --username "$POSTGRES_USER" --roles-only --no-role-passwords' > roles.sql
[[ -s roles.sql ]] || fail "Empty roles.sql"
for db in events_db bookings_db payments_db; do
  k exec postgres-0 -c postgres -- sh -c \
    'exec pg_dump --username "$POSTGRES_USER" --format=custom --dbname "$1"' sh "$db" > "$db.dump"
  [[ -s $db.dump ]] || fail "Empty $db.dump"
  k exec -i postgres-0 -c postgres -- pg_restore --list > /dev/null < "$db.dump"
done

k exec -i postgres-0 -c postgres -- sh -c \
  'exec psql --username "$POSTGRES_USER" --dbname "$1" -X -v ON_ERROR_STOP=1 -At -F " "' \
  sh bookings_db <<'SQL' | tr -d '\r' > summary.tmp
WITH latest AS (
  SELECT id, confirmed_at FROM bookings WHERE status = 'CONFIRMED'
  ORDER BY confirmed_at DESC NULLS LAST, id DESC LIMIT 1
)
SELECT count(*), count(*) FILTER (WHERE status = 'CONFIRMED'),
       coalesce(sum(amount_minor) FILTER (WHERE status = 'CONFIRMED'), 0),
       coalesce((SELECT id::text FROM latest), 'none'),
       coalesce((SELECT to_char(confirmed_at AT TIME ZONE 'UTC',
                                'YYYY-MM-DD"T"HH24:MI:SS.US"Z"') FROM latest), 'none')
FROM bookings;
SQL
read -r total confirmed amount latest_id latest_at < summary.tmp
[[ -n $latest_at ]] || fail "Incomplete booking summary"

k exec redis-0 -c redis -- tar -C /data -cf - . > redis-data.tar
redis_files=$(tar -tf redis-data.tar | awk '
  { sub(/^\.\//, "") }
  /^appendonlydir(\/|$)/ || /^dump\.rdb$/ { found = 1 }
  END { print NR; if (!found) exit 1 }
') || fail "Cannot verify Redis archive with appendonlydir or dump.rdb"

revisions=$(k get deployments -o go-template='{{range .items}}{{with .spec.template.metadata.labels}}{{with index . "seatly/revision"}}{{println .}}{{end}}{{end}}{{end}}' |
  sort -u | paste -sd, -)
created_utc="${ts:0:4}-${ts:4:2}-${ts:6:2}T${ts:9:2}:${ts:11:2}:${ts:13:2}Z"
data_files=(roles.sql events_db.dump bookings_db.dump payments_db.dump redis-data.tar)
{
  printf 'created_utc=%s\nnamespace=%s\nrelease_revision=%s\n' "$created_utc" "$ns" "${revisions:-none}"
  printf 'databases=events_db,bookings_db,payments_db\n'
  printf 'bookings_total=%s\nbookings_confirmed=%s\nconfirmed_amount_minor=%s\n' "$total" "$confirmed" "$amount"
  printf 'latest_confirmed_booking_id=%s\nlatest_confirmed_at=%s\nredis_files=%s\n' "$latest_id" "$latest_at" "$redis_files"
  for file in "${data_files[@]}"; do
    size=$(stat -c %s -- "$file")
    printf 'size_%s=%s\n' "$file" "$size"
  done
} > manifest.txt
rm -f -- summary.tmp
sha256sum -- "${data_files[@]}" manifest.txt > SHA256SUMS
sha256sum --check --quiet SHA256SUMS

files=("${data_files[@]}" manifest.txt SHA256SUMS)
destination="kept locally in $dir (upload disabled)"
if [[ $upload == 1 ]]; then
  prefix="s3://$BACKUP_BUCKET/daily/$ts/"
  (
    session=$("$aws" sts assume-role --role-arn "$BACKUP_ROLE_ARN" --role-session-name "seatly-backup-$ts" \
      --duration-seconds 900 --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
    IFS=$'\t' read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN <<< "$session"
    [[ -n $AWS_ACCESS_KEY_ID && -n $AWS_SECRET_ACCESS_KEY && -n $AWS_SESSION_TOKEN ]] || fail "Incomplete role session"
    export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
    for file in "${files[@]}"; do
      "$aws" s3 cp --only-show-errors --sse AES256 --checksum-algorithm SHA256 "$file" "$prefix$file"
    done
  )
  destination="uploaded to $prefix"
fi

# In the C locale these fixed-width UTC directory names sort chronologically.
folders=()
for folder in "$root"/*; do
  if [[ -d $folder && ! -L $folder && ${folder##*/} =~ ^[0-9]{8}T[0-9]{6}Z$ ]]; then
    folders+=("$folder")
  fi
done
for ((i=0; i<${#folders[@]}-2; i++)); do
  folder=${folders[i]}
  find "$folder" -mindepth 1 -maxdepth 1 -type f -exec rm -f -- {} +
  rmdir -- "$folder"
done

bytes=$(stat -c %s -- "${files[@]}" | awk '{sum += $1} END {printf "%.0f", sum}')
printf 'Backup %s complete: %s files, %s bytes, %s\n' "$ts" "${#files[@]}" "$bytes" "$destination"
