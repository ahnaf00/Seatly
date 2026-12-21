#!/usr/bin/env bash
set -euo pipefail

script="$(dirname -- "${BASH_SOURCE[0]}")/../prod-auto-release.sh"
scratch=$(mktemp -d)
trap 'rm -f -- "$scratch"/{git,date,refs,calls,out,err,expected}; rmdir -- "$scratch"' EXIT
export scratch PATH="$scratch:$PATH"
commit=abcdef0123456789abcdef0123456789abcdef01
other=1234def0123456789abcdef0123456789abcdef0
export SEATLY_COMMIT=$commit SEATLY_AUTO_RELEASE_NOW='1 0910'
export fetched=$commit tag=v1.0.8

cat > "$scratch/git" <<'STUB'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$1" >> "$scratch/calls"
case "$1" in
  ls-remote)
    [[ $# == 4 && $2 == --tags && $3 == origin && $4 == 'refs/tags/v1.0.*' ]] || exit 2
    cat "$scratch/refs"
    exit "${lookup_status:-0}" ;;
  fetch)
    [[ $# == 4 && $2 == --no-tags && $3 == origin && $4 == "+refs/tags/$tag:refs/tags/$tag" ]] || exit 2
    echo 'Fetch progress'
    exit "${fetch_status:-0}" ;;
  rev-parse)
    [[ $# == 3 && $2 == --verify && $3 == "refs/tags/$tag^{commit}" ]] || exit 2
    printf '%s\n' "$fetched" ;;
  *) exit 2 ;;
esac
STUB
cat > "$scratch/date" <<'STUB'
#!/usr/bin/env bash
[[ ${TZ:-} == BDT-6 && $# == 1 && $1 == '+%u %H%M' ]] || exit 2
echo '5 1429'
STUB
chmod +x "$scratch/git" "$scratch/date"

check() {
  local label=$1 expected_rc=$2 output=$3 message=$4 calls=$5 rc=0
  : > "$scratch/calls"
  bash "$script" > "$scratch/out" 2> "$scratch/err" || rc=$?
  printf '%s' "${output:+$output$'\n'}" > "$scratch/expected"
  if [[ $rc != "$expected_rc" || $(<"$scratch/calls") != "$calls" ]] ||
    ! cmp -s "$scratch/expected" "$scratch/out" || ! grep -Fq -- "$message" "$scratch/err"; then
    printf 'FAIL %s (exit %s)\n' "$label" "$rc" >&2
    cat "$scratch/err" >&2
    exit 1
  fi
  printf 'PASS %s\n' "$label"
}

no_tag='No v1.0.<n> tag on this commit: DEV only, PROD is not changed.'
outside="$tag is outside the release window. PROD was not changed. Start it with Build with Parameters in working hours."
release_calls=$'ls-remote\nfetch\nrev-parse'
ref() { printf '%s\trefs/tags/%s\n' "$1" "$2"; }

: > "$scratch/refs"
check 'no tag' 0 '' "$no_tag" ls-remote
ref "$other" "$tag" > "$scratch/refs"
check 'tag on another commit' 0 '' "$no_tag" ls-remote
ref "$commit" "$tag-rc1" > "$scratch/refs"
ref "$commit" 'v1.0.x^{}' >> "$scratch/refs"
check 'malformed tags' 0 '' "$no_tag" ls-remote
ref "$other" "$tag" > "$scratch/refs"
ref "$commit" "$tag^{}" >> "$scratch/refs"
check 'annotated tag at 0910' 0 "$tag" 'Fetch progress' "$release_calls"
ref "$commit" 'v1.0.9' >> "$scratch/refs"
check 'two release tags' 1 '' 'More than one release tag' ls-remote

ref "$commit" "$tag" > "$scratch/refs"
SEATLY_AUTO_RELEASE_NOW='5 1429' check 'lightweight tag at 1429' 0 "$tag" 'Fetch progress' "$release_calls"
for now in '1 0909' '5 1430' '6 0910'; do
  SEATLY_AUTO_RELEASE_NOW=$now check "outside window $now" 0 '' "$outside" ls-remote
done
for now in '' '8 0910' '1 2400' '1 0960' '1 910' '1 09:10'; do
  SEATLY_AUTO_RELEASE_NOW=$now check "invalid clock [$now]" 1 '' SEATLY_AUTO_RELEASE_NOW ls-remote
done
lookup_status=1 check 'failed lookup with partial output' 1 '' 'Could not read release tags' ls-remote
fetch_status=1 check 'failed fetch' 1 '' 'Fetch progress' $'ls-remote\nfetch'
fetched=$other check 'tag moved before fetch' 1 '' 'does not match SEATLY_COMMIT' "$release_calls"
for invalid in '' "${commit:1}" "${commit^^}"; do
  SEATLY_COMMIT=$invalid check 'invalid commit' 1 '' SEATLY_COMMIT ''
done
unset SEATLY_AUTO_RELEASE_NOW
check 'uses the Dhaka clock' 0 "$tag" 'Fetch progress' "$release_calls"
printf 'All prod-auto-release tests passed.\n'
