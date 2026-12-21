#!/usr/bin/env bash
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ ${SEATLY_COMMIT:-} =~ ^[0-9a-f]{40}$ ]] || fail 'SEATLY_COMMIT must be 40 lowercase hex characters.'

refs=$(git ls-remote --tags origin 'refs/tags/v1.0.*') || fail 'Could not read release tags from origin.'
tag=''
release_ref='^refs/tags/(v1\.0\.[0-9]+)(\^\{\})?$'
while read -r object ref; do
  # A commit ID appears on the plain ref for a lightweight tag or the peeled ref for an annotated tag.
  [[ $object == "$SEATLY_COMMIT" && $ref =~ $release_ref ]] || continue
  candidate=${BASH_REMATCH[1]}
  [[ -z $tag || $tag == "$candidate" ]] || fail "More than one release tag on this commit: $tag and $candidate."
  tag=$candidate
done <<< "$refs"

if [[ -z $tag ]]; then
  printf 'No v1.0.<n> tag on this commit: DEV only, PROD is not changed.\n' >&2
  exit 0
fi

if [[ -v SEATLY_AUTO_RELEASE_NOW ]]; then
  now=$SEATLY_AUTO_RELEASE_NOW
else
  now=$(TZ=BDT-6 date '+%u %H%M')
fi
clock_format='^([1-7]) (([01][0-9]|2[0-3])[0-5][0-9])$'
[[ $now =~ $clock_format ]] || fail 'Expected a weekday (1-7) and HHMM for SEATLY_AUTO_RELEASE_NOW.'
weekday=${BASH_REMATCH[1]}
hhmm=$((10#${BASH_REMATCH[2]}))
if (( weekday > 5 || hhmm < 910 || hhmm >= 1430 )); then
  printf '%s is outside the release window. PROD was not changed. Start it with Build with Parameters in working hours.\n' "$tag" >&2
  exit 0
fi

git fetch --no-tags origin "+refs/tags/$tag:refs/tags/$tag" >&2
commit=$(git rev-parse --verify "refs/tags/$tag^{commit}") || fail "Cannot resolve fetched tag $tag to a commit."
[[ $commit == "$SEATLY_COMMIT" ]] || fail "Fetched tag $tag does not match SEATLY_COMMIT."
printf '%s\n' "$tag"
