#!/usr/bin/env bash
set -euo pipefail

tmpdir=$(mktemp -d)
trap 'rm -rf -- "$tmpdir"' EXIT
cat > "$tmpdir/aws" <<'FAKE_AWS'
#!/usr/bin/env bash
case "$FAKE_AWS_MODE" in
  one) printf '%s\n' i-0123456789abcdef0 ;;
  none) ;;
  two) printf '%s\t%s\n' i-0123456789abcdef0 i-0fedcba9876543210 ;;
  bad) printf '%s\n' i-XYZ ;;
  denied) printf '%s\n' 'AccessDenied arn:aws:iam::111122223333:user/fake' >&2; exit 254 ;;
  *) exit 2 ;;
esac
FAKE_AWS
chmod +x "$tmpdir/aws"
export PATH="$tmpdir:$PATH"
source "$(dirname -- "${BASH_SOURCE[0]}")/../prod-instance.sh"

check_case() {
  local label=$1 mode=$2 expected_rc=$3 expected_out=$4 expected_err=$5 rc=0
  export FAKE_AWS_MODE="$mode"
  if [[ $label == h ]]; then
    (set -euo pipefail; resolve_prod_instance) > "$tmpdir/out" 2> "$tmpdir/err"
  else
    resolve_prod_instance > "$tmpdir/out" 2> "$tmpdir/err" || rc=$?
  fi

  # An expected message occupies exactly one line. An empty stream has zero bytes.
  printf '%s' "${expected_out:+$expected_out$'\n'}" > "$tmpdir/expected-out"
  printf '%s' "${expected_err:+$expected_err$'\n'}" > "$tmpdir/expected-err"
  if [[ $rc != "$expected_rc" ]] || ! cmp -s "$tmpdir/expected-out" "$tmpdir/out" ||
    ! cmp -s "$tmpdir/expected-err" "$tmpdir/err"; then
    printf 'FAIL %s\n' "$label" >&2
    exit 1
  fi
  printf 'PASS %s\n' "$label"
}

found=i-0123456789abcdef0
export SEATLY_PROD_INSTANCE=i-0fedcba9876543210
check_case a one 0 "$found" ''
check_case b none 1 '' 'The PROD node is not running.'
check_case c two 1 '' 'More than one running PROD node; refusing to deploy.'
check_case d bad 1 '' 'Unexpected instance ID format from EC2.'
check_case e denied 0 "$SEATLY_PROD_INSTANCE" 'Node lookup by tag failed; using the configured instance ID.'
unset SEATLY_PROD_INSTANCE
missing='Node lookup by tag failed and SEATLY_PROD_INSTANCE is not set.'
check_case f denied 1 '' "$missing"
export SEATLY_PROD_INSTANCE=not-an-id
check_case g denied 1 '' "$missing"
check_case h one 0 "$found" ''
printf 'All prod-instance tests passed.\n'
