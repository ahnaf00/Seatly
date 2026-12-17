#!/usr/bin/env bash
set -euo pipefail
set -E

source "$(dirname -- "${BASH_SOURCE[0]}")/../prod-releases.sh"
scratch="$(mktemp -d)"
export SEATLY_RELEASES_DIR="$scratch/releases"
store="$SEATLY_RELEASES_DIR"
cleanup() {
  if [[ -L "$store/candidate" ]]; then
    rm -f -- "$store/candidate" || true
  elif [[ -L "$store/candidate/tag" ]]; then
    rm -f -- "$store/candidate/tag" || true
  fi
  rm -f -- "$store/candidate/.unexpected" "$scratch/store-link" || true
  release_discard candidate || true
  release_discard current || true
  release_discard previous || true
  rm -f -- "$scratch/app1" "$scratch/app2" "$scratch/app3" "$scratch/kustomization" || true
  rm -f -- "$scratch/empty" "$scratch/link" || true
  rmdir -- "$store" || true
  rmdir -- "$scratch" || true
}
trap cleanup EXIT

fail() { printf 'FAIL %s\n' "$name" >&2; exit 1; }
pass() { printf 'PASS %s\n' "$name"; }
trap fail ERR

returns_one() {
  local status=0
  "$@" >/dev/null 2>&1 || status="$?"
  [[ "$status" == 1 ]] || fail
}

rev1=abc0123
rev2=abcdef0123456789abcdef0123456789abcdef01
rev3=1234def
tag1=v1.0.1
tag2=v1.0.22
tag3=v1.0.333
kust="$scratch/kustomization"

name='store initialization and permissions'
printf '{"version":1}\n' > "$scratch/app1"
printf '{"version":2}\r\n' > "$scratch/app2"
printf '{"version":3}' > "$scratch/app3"
printf 'resources: [app.json]\n' > "$kust"
: > "$scratch/empty"
release_store_init
[[ -d "$store" ]]
check_mode=0
# Probe a fixture independently so a real store permission regression fails.
if stat -c %a -- "$scratch/empty" >/dev/null 2>&1 &&
    chmod 600 -- "$scratch/empty" && [[ "$(stat -c %a -- "$scratch/empty")" == 600 ]] &&
    chmod 700 -- "$scratch/empty" && [[ "$(stat -c %a -- "$scratch/empty")" == 700 ]]; then
  [[ "$(stat -c %a -- "$store")" == 700 ]] || fail
  check_mode=1
else
  printf 'NOTE skipping mode check (stat -c or Unix modes unavailable).\n'
fi
pass

name='empty store'
returns_one release_has current
returns_one release_info current
pass

name='stage a valid release'
release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
release_has candidate
if [[ "$check_mode" == 1 ]]; then
  [[ "$(stat -c %a -- "$store/candidate")" == 700 ]] || fail
fi
[[ "$(release_info candidate)" == "$rev1 $tag1" ]]
cmp -- "$kust" "$store/candidate/kustomization.yaml"
pass

name='reject invalid staging inputs'
reject_stage() {
  returns_one release_stage "$@"
  returns_one release_has candidate
}
for rev in ABC0123 abc123 'abc0123;'; do
  reject_stage "$rev" "$tag1" "$scratch/app1" "$kust"
done
for tag in v1.1.0 dry-run 'v1.0.5;x'; do
  reject_stage "$rev1" "$tag" "$scratch/app1" "$kust"
done
reject_stage "$rev1" "$tag1" "$scratch/missing" "$kust"
reject_stage "$rev1" "$tag1" "$scratch/app1" "$scratch/empty"
if ln -s -- "$scratch/app1" "$scratch/link" 2>/dev/null && [[ -L "$scratch/link" ]]; then
  reject_stage "$rev1" "$tag1" "$scratch/link" "$kust"
  reject_stage "$rev1" "$tag1" "$scratch/app1" "$scratch/link"
else
  printf 'NOTE skipping symlink checks (real symlinks unavailable).\n'
fi
pass

name='discard a partially written candidate'
(
  cp() {
    [[ "$2" != "$kust" ]] && command cp "$@"
  }
  returns_one release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
)
[[ ! -e "$store/candidate" ]]
pass

name='first promotion'
release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
release_promote
[[ "$(release_info current)" == "$rev1 $tag1" ]]
[[ ! -e "$store/candidate" && ! -e "$store/previous" ]]
pass

name='second promotion preserves the last release byte for byte'
release_stage "$rev2" "$tag2" "$scratch/app2" "$kust"
release_promote
[[ "$(release_info current)" == "$rev2 $tag2" ]]
[[ "$(release_info previous)" == "$rev1 $tag1" ]]
[[ ! -e "$store/candidate" ]]
cmp -- "$scratch/app2" "$store/current/app.json"
cmp -- "$scratch/app1" "$store/previous/app.json"
pass

name='third promotion drops the oldest release'
release_stage "$rev3" "$tag3" "$scratch/app3" "$kust"
release_promote
[[ "$(release_info current)" == "$rev3 $tag3" ]]
[[ "$(release_info previous)" == "$rev2 $tag2" ]]
shopt -s dotglob nullglob
slots=("$store"/*)
[[ "${#slots[@]}" == 2 && ! -e "$store/candidate" ]]
pass

name='missing candidate preserves current and previous'
returns_one release_promote
[[ "$(release_info current)" == "$rev3 $tag3" ]]
[[ "$(release_info previous)" == "$rev2 $tag2" ]]
cmp -- "$scratch/app3" "$store/current/app.json"
cmp -- "$scratch/app2" "$store/previous/app.json"
pass

name='release file lookup'
path="$(release_file current app.json)"
[[ "$path" == "$store/current/app.json" && -f "$path" ]]
[[ "$(release_file current kustomization.yaml)" == "$store/current/kustomization.yaml" ]]
returns_one release_file current revision
returns_one release_file bogus app.json
pass

name='invalid store paths'
for path in relative/dir / /tmp/../etc /tmp/x/; do
  (export SEATLY_RELEASES_DIR="$path"; returns_one release_store_init)
done
pass

name='unknown slot files survive discard'
release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
printf 'keep\n' > "$store/candidate/.unexpected"
returns_one release_has candidate
returns_one release_discard candidate
[[ -f "$store/candidate/.unexpected" ]]
rm -f -- "$store/candidate/.unexpected"
release_discard candidate
pass

name='incomplete and malformed slot metadata'
release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
printf '%s\n\n' "$tag1" > "$store/candidate/tag"
returns_one release_has candidate
printf '%s\0\n' "$tag1" > "$store/candidate/tag"
returns_one release_has candidate
printf '%s\n' "$tag1" > "$store/candidate/tag"
rm -f -- "$store/candidate/revision"
returns_one release_has candidate
pass

if [[ -L "$scratch/link" ]]; then
  name='refuse symlinked store and slot directories'
  ln -s -- "$store" "$scratch/store-link"
  (export SEATLY_RELEASES_DIR="$scratch/store-link"; returns_one release_store_init; returns_one release_has current)
  release_discard candidate
  ln -s -- "$store/current" "$store/candidate"
  returns_one release_has candidate
  returns_one release_discard candidate
  returns_one release_promote
  rm -f -- "$store/candidate"
  pass

  name='refuse symlinks inside a slot'
  release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
  rm -f -- "$store/candidate/tag"
  ln -s -- "$store/current/tag" "$store/candidate/tag"
  returns_one release_has candidate
  returns_one release_discard candidate
  returns_one release_promote
  [[ "$(release_info current)" == "$rev3 $tag3" ]]
  rm -f -- "$store/candidate/tag"
  pass
fi

name='restore the previous release byte for byte'
release_discard candidate
release_discard current
release_discard previous
release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
release_promote
release_stage "$rev2" "$tag2" "$scratch/app2" "$kust"
release_promote
release_restore_previous
[[ "$(release_info current)" == "$rev1 $tag1" ]]
cmp -s -- "$scratch/app1" "$(release_file current app.json)" || fail
[[ ! -e "$store/previous" && ! -e "$store/candidate" ]] || fail
pass

name='restore refuses without a previous release'
returns_one release_restore_previous
[[ "$(release_info current)" == "$rev1 $tag1" ]]
release_discard current
returns_one release_restore_previous
[[ ! -e "$store/current" && ! -e "$store/previous" ]] || fail
pass

name='restore refuses an incomplete previous release and changes nothing'
release_stage "$rev1" "$tag1" "$scratch/app1" "$kust"
release_promote
release_stage "$rev3" "$tag3" "$scratch/app3" "$kust"
release_promote
rm -f -- "$store/previous/tag"
returns_one release_restore_previous
[[ "$(release_info current)" == "$rev3 $tag3" ]]
[[ -f "$store/previous/revision" && ! -e "$store/previous/tag" ]] || fail
printf '%s\n' "$tag1" > "$store/previous/tag"
[[ "$(release_info previous)" == "$rev1 $tag1" ]]
pass

printf 'All prod-releases tests passed.\n'
