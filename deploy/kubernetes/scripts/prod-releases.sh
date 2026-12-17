#!/usr/bin/env bash
# Sourced by prod-node-run.sh to keep the last good PROD release for automatic rollback (#660611) and the manual rollback job (#660613).

_release_error() {
  printf '%s\n' "$1" >&2
  return 1
}

_release_store_ok() {
  local path="$1"
  [[ "$path" == /* && "$path" != */ && "/$path/" != */../* ]] || return 1
  # A final /. can otherwise hide a link to the store or alias the root.
  while [[ "$path" == */. || "$path" == */ ]]; do
    path="${path%/*}"
  done
  [[ -n "$path" && ! -L "$path" && ! "$path" -ef / ]] &&
    [[ ! -e "$path" || -d "$path" ]]
}

_release_slot_ok() {
  case "$1" in
    candidate|current|previous) return 0 ;;
    *) return 1 ;;
  esac
}

_release_slot_safe() {
  local dir="$1" name
  [[ ! -L "$dir" ]] && [[ ! -e "$dir" || -d "$dir" ]] || return 1
  for name in app.json kustomization.yaml revision tag; do
    [[ ! -L "$dir/$name" && ! -L "$dir/$name.tmp" ]] || return 1
  done
}

_release_input_ok() {
  [[ -f "$1" && ! -L "$1" && -s "$1" && -r "$1" ]]
}

_release_version_ok() {
  local LC_ALL=C
  [[ "$1" =~ ^[a-f0-9]{7,40}$ && "$2" =~ ^v1\.0\.[0-9]+$ ]]
}

release_store_init() {
  local store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}"
  if ! _release_store_ok "$store"; then
    _release_error 'Invalid release store.'
  elif ! mkdir -p -- "$store" 2>/dev/null || ! chmod 700 -- "$store" 2>/dev/null; then
    _release_error 'Could not initialize the release store.'
  fi
}

release_discard() {
  local store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}" dir name
  if ! _release_store_ok "$store" || ! _release_slot_ok "${1:-}"; then
    _release_error 'Invalid release store or slot.'
    return 1
  fi
  dir="$store/$1"
  if ! _release_slot_safe "$dir"; then
    _release_error 'Unsafe release slot.'
    return 1
  fi
  [[ -d "$dir" ]] || return 0
  for name in app.json kustomization.yaml revision tag; do
    if ! rm -f -- "$dir/$name" "$dir/$name.tmp" 2>/dev/null; then
      _release_error 'Could not remove a release file.'
      return 1
    fi
  done
  rmdir -- "$dir" 2>/dev/null || _release_error 'Could not remove the release slot directory.'
}

release_stage() {
  local dir="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}/candidate"
  release_discard candidate || return 1
  if [[ "$#" != 4 ]] || ! _release_version_ok "$1" "$2"; then
    _release_error 'Invalid release revision or tag.'
  elif ! _release_input_ok "$3" || ! _release_input_ok "$4"; then
    _release_error 'Release manifests must be readable, non-empty regular files.'
  elif ! (umask 077 && mkdir -- "$dir") 2>/dev/null; then
    _release_error 'Could not create the candidate slot.'
  elif ! {
    cp -- "$3" "$dir/app.json.tmp" && mv -- "$dir/app.json.tmp" "$dir/app.json" &&
    cp -- "$4" "$dir/kustomization.yaml.tmp" && mv -- "$dir/kustomization.yaml.tmp" "$dir/kustomization.yaml" &&
    printf '%s\n' "$1" > "$dir/revision.tmp" && mv -- "$dir/revision.tmp" "$dir/revision" &&
    printf '%s\n' "$2" > "$dir/tag.tmp" && mv -- "$dir/tag.tmp" "$dir/tag"
  } 2>/dev/null; then
    release_discard candidate || return 1
    _release_error 'Could not write the candidate release.'
  fi
}

_release_info() (
  local store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}" dir name revision tag
  _release_store_ok "$store" && _release_slot_ok "${1:-}" || return 1
  dir="$store/$1"
  [[ -d "$dir" && ! -L "$dir" && -r "$dir" && -x "$dir" ]] || return 1
  shopt -s dotglob nullglob
  local -a entries=("$dir"/*)
  [[ "${#entries[@]}" == 4 ]] || return 1
  for name in app.json kustomization.yaml revision tag; do
    _release_input_ok "$dir/$name" || return 1
  done
  # Reading to EOF preserves extra newlines. A successful read found an embedded NUL.
  IFS= read -r -d '' revision < "$dir/revision" && return 1
  IFS= read -r -d '' tag < "$dir/tag" && return 1
  [[ "$revision" == *$'\n' && "$tag" == *$'\n' ]] || return 1
  revision="${revision%$'\n'}"
  tag="${tag%$'\n'}"
  _release_version_ok "$revision" "$tag" || return 1
  printf '%s %s\n' "$revision" "$tag"
)

release_has() {
  _release_info "$@" >/dev/null 2>&1
}

release_info() {
  _release_info "$@" 2>/dev/null || _release_error 'Incomplete or invalid release slot.'
}

release_file() {
  local store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}"
  if ! release_has "${1:-}"; then
    _release_error 'Incomplete or invalid release slot.'
  else
    case "${2:-}" in
      app.json|kustomization.yaml) printf '%s\n' "$store/$1/$2" ;;
      *) _release_error 'Invalid release file name.' ;;
    esac
  fi
}

release_promote() {
  local store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}" moved=0
  if ! release_has candidate; then
    _release_error 'Cannot promote an incomplete candidate.'
    return 1
  fi
  if ! _release_slot_safe "$store/current"; then
    _release_error 'Unsafe current release slot.'
    return 1
  fi
  release_discard previous || return 1
  if [[ -d "$store/current" ]]; then
    mv -T -- "$store/current" "$store/previous" 2>/dev/null ||
      { _release_error 'Could not move current to previous.'; return 1; }
    moved=1
  fi
  if ! mv -T -- "$store/candidate" "$store/current" 2>/dev/null; then
    if [[ "$moved" == 1 ]] && ! mv -T -- "$store/previous" "$store/current" 2>/dev/null; then
      _release_error 'Promotion failed and the last good release remains in previous.'
    else
      _release_error 'Could not promote the candidate release.'
    fi
  fi
}

# Manual rollback (#660613): previous becomes current; the release rolled back from is discarded.
release_restore_previous() {
  local store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}"
  if ! release_has current; then
    _release_error 'No current release is saved.'
    return 1
  fi
  if ! release_has previous; then
    _release_error 'No previous release to restore.'
    return 1
  fi
  if ! _release_slot_safe "$store/current" || ! _release_slot_safe "$store/previous" ||
    ! _release_slot_safe "$store/candidate"; then
    _release_error 'Unsafe release slot.'
    return 1
  fi
  release_discard candidate || return 1
  mv -T -- "$store/current" "$store/candidate" 2>/dev/null ||
    { _release_error 'Could not set aside the current release.'; return 1; }
  if ! mv -T -- "$store/previous" "$store/current" 2>/dev/null; then
    if mv -T -- "$store/candidate" "$store/current" 2>/dev/null; then
      _release_error 'Could not restore the previous release.'
    else
      _release_error 'Restore failed and the current release remains in candidate.'
    fi
    return 1
  fi
  release_discard candidate || true
  return 0
}
