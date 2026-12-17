#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

# Runs on the PROD node through SSM Run Command (#660605); prod-deploy-ssm.sh sends it.
# Deploy saves the last good release and rolls back to it automatically on failure.
# SEATLY_ROLLBACK=1 is the manual rollback job (#660613): it re-applies the previous release.
apply_ok_limit=4000
apply_fail_limit=6000
rollback_limit=4000
smoke_limit=2000
evidence_limit=9000
stdout_limit=21999

fail() { printf '%s\n' "$*"; exit 1; }
[[ "$(id -u)" == 0 ]] || fail 'Run as root through SSM.'
[[ "$#" == 0 ]] || fail 'Configure this script through environment variables only.'
root="$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$root"
mode="${SEATLY_DRY_RUN:-0}"
tag="${SEATLY_RELEASE_TAG:-}"
[[ "$mode" == 0 || "$mode" == 1 ]] || fail 'SEATLY_DRY_RUN must be 0 or 1.'
rollback="${SEATLY_ROLLBACK:-0}"
[[ "$rollback" == 0 || "$rollback" == 1 ]] || fail 'SEATLY_ROLLBACK must be 0 or 1.'
if [[ "$rollback" == 1 ]]; then
  [[ -z "$tag" ]] || fail 'The manual rollback takes no SEATLY_RELEASE_TAG.'
  target="${SEATLY_ROLLBACK_REVISION:-}"
  [[ "$target" =~ ^[a-f0-9]{7,40}$ ]] || fail 'Invalid SEATLY_ROLLBACK_REVISION.'
else
  [[ "$tag" =~ ^(v1\.0\.[0-9]+|dry-run)$ ]] || fail 'Invalid SEATLY_RELEASE_TAG.'
  [[ "$tag" != dry-run || "$mode" == 1 ]] || fail 'The dry-run tag requires SEATLY_DRY_RUN=1.'
fi
source "$root/deploy/kubernetes/scripts/prod-releases.sh"

store="${SEATLY_RELEASES_DIR:-/var/lib/seatly/releases}"
parent="$(dirname -- "$store")"
lock="$parent/deploy.lock"
store_error='Release store unavailable; refusing to deploy without rollback support.'
command -v flock >/dev/null || fail 'The flock executable is required.'
mkdir -p -- "$parent" || fail "$store_error"
exec 9>>"$lock" || fail 'Could not open the PROD deploy lock.'
flock -n 9 || fail 'Another PROD run is in progress on this node.'

if [[ "$mode" == 0 && "$rollback" == 0 ]]; then
  release_store_init || fail "$store_error"
  revision="$(sed -n 's/\r$//;s/^APP_REVISION=//p' "$root/deploy/kubernetes/overlays/prod/release/revision.env")" &&
    [[ "$revision" =~ ^[a-f0-9]{7,40}$ ]] || fail 'Invalid APP_REVISION in the PROD release.'
fi

k3s=/usr/local/bin/k3s
[[ -x "$k3s" ]] || fail 'The k3s executable is required.'
ca=/var/lib/rancher/k3s/server/tls/server-ca.crt
[[ -r "$ca" ]] || fail 'The k3s server CA must be readable.'
run="$root/.run"
mkdir -p "$run/bin"
printf '%s\n' '#!/bin/sh' 'exec /usr/local/bin/k3s kubectl "$@"' > "$run/bin/kubectl"
chmod 700 "$run/bin/kubectl"
export PATH="$run/bin:$PATH"

write_kubeconfig() {
  local token ca_b64
  token="$("$k3s" kubectl -n seatly-prod create token seatly-deployer --duration=1h 9>&-)" || return 1
  ca_b64="$(base64 -w0 < "$ca")" || return 1
  cat > "$run/kubeconfig" <<EOF || return 1
apiVersion: v1
kind: Config
clusters:
- name: seatly-prod
  cluster:
    server: 'https://127.0.0.1:6443'
    certificate-authority-data: '$ca_b64'
users:
- name: seatly-deployer
  user:
    token: '$token'
contexts:
- name: seatly-prod
  context:
    cluster: seatly-prod
    user: seatly-deployer
    namespace: seatly-prod
current-context: seatly-prod
EOF
  unset token ca_b64
}

apply_release() {
  SEATLY_KUBECONFIG="$run/kubeconfig" SEATLY_RELEASE_TAG="$tag" SEATLY_DRY_RUN="$mode" \
    bash "$root/deploy/kubernetes/scripts/prod-apply.sh" 9>&-
}

show_apply_log() {
  printf 'prod-apply.sh output (last %s bytes):\n' "$2"
  tail -c "$2" -- "$1"
  printf '\n'
}

smoke() {
  local ip rc=0
  ip="$("$k3s" kubectl -n kube-system get service traefik -o jsonpath='{.spec.clusterIP}' 9>&-)" ||
    { printf 'Could not read the Traefik service IP.\n'; return 1; }
  [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] ||
    { printf 'Invalid Traefik service IP.\n'; return 1; }
  mkdir -p "$root/ci-results/prod" || return 1
  python3 "$root/deploy/kubernetes/scripts/prod-smoke.py" "https://$ip" \
    --evidence "$root/ci-results/prod" 9>&- > "$1" 2>&1 || rc="$?"
  tail -c "$smoke_limit" -- "$1"
  printf '\n'
  return "$rc"
}

run_release() {
  local saved_rev saved_tag info applied=0
  if release_has current; then
    info="$(release_info current)"
    read -r saved_rev saved_tag <<< "$info"
    printf 'Saved release for automatic rollback: %s (%s).\n' "$saved_rev" "$saved_tag"
  else
    printf 'No saved release yet: automatic rollback is not available.\n'
  fi
  if ! write_kubeconfig; then
    failure='Could not write the seatly-deployer kubeconfig.'
    return
  fi
  if [[ "$mode" == 0 ]]; then
    SEATLY_RENDER_DIR="$run/render" apply_release > "$run/apply.log" 2>&1 && applied=1
  else
    apply_release > "$run/apply.log" 2>&1 && applied=1
  fi
  if [[ "$applied" == 1 ]]; then
    show_apply_log "$run/apply.log" "$apply_ok_limit"
    if smoke "$run/smoke.out"; then
      if [[ "$mode" == 0 ]]; then
        if release_stage "$revision" "$tag" "$run/render/app.json" "$run/render/kustomization.yaml" && release_promote; then
          printf 'Saved %s (%s) as the release for automatic rollback.\n' "$revision" "$tag"
        else
          printf 'WARNING: the deploy passed but could not be saved for automatic rollback.\n'
        fi
      fi
      return
    fi
    failure='PROD synthetic booking failed on the node.'
  else
    show_apply_log "$run/apply.log" "$apply_fail_limit"
    failure='prod-apply.sh failed on the node.'
  fi
  [[ "$mode" == 0 ]] || return 0
  failure='PROD deploy failed on the node.'
  if ! release_has current; then
    printf 'SEATLY-ROLLBACK-UNAVAILABLE no saved release\n'
    return
  fi
  printf 'Deploy of %s (%s) failed; rolling back automatically to %s (%s).\n' \
    "$revision" "$tag" "$saved_rev" "$saved_tag"
  if write_kubeconfig; then
    local rolled_back=0
    SEATLY_ROLLBACK_DIR="$store/current" apply_release > "$run/rollback.log" 2>&1 && rolled_back=1
    show_apply_log "$run/rollback.log" "$rollback_limit"
    if [[ "$rolled_back" == 1 ]] && smoke "$run/smoke-rollback.out"; then
      printf 'SEATLY-ROLLED-BACK %s %s\n' "$saved_rev" "$saved_tag"
      return
    fi
  fi
  printf 'SEATLY-ROLLBACK-FAILED\n'
}

run_manual_rollback() {
  local info cur_rev cur_tag prev_rev prev_tag applied=0 restored=0
  if ! release_has current || ! release_has previous; then
    printf 'SEATLY-ROLLBACK-UNAVAILABLE no previous release\n'
    failure='No previous release is saved on the node; nothing was changed.'
    return
  fi
  info="$(release_info current)"
  read -r cur_rev cur_tag <<< "$info"
  info="$(release_info previous)"
  read -r prev_rev prev_tag <<< "$info"
  printf 'Current release: %s (%s).\n' "$cur_rev" "$cur_tag"
  printf 'Previous release: %s (%s).\n' "$prev_rev" "$prev_tag"
  if [[ "$target" != "$prev_rev" ]]; then
    failure="The approved revision $target is not the previous release; nothing was changed."
    return
  fi
  if ! write_kubeconfig; then
    failure='Could not write the seatly-deployer kubeconfig.'
    return
  fi
  tag="$cur_tag"
  SEATLY_ROLLBACK_DIR="$store/previous" apply_release > "$run/apply.log" 2>&1 && applied=1
  if [[ "$applied" == 1 ]]; then
    show_apply_log "$run/apply.log" "$apply_ok_limit"
    if smoke "$run/smoke.out"; then
      if [[ "$mode" == 1 ]]; then
        printf 'PROD manual rollback dry run passed for %s (%s): nothing was changed.\n' "$prev_rev" "$prev_tag"
      elif release_restore_previous; then
        printf 'SEATLY-MANUAL-ROLLED-BACK %s %s\n' "$prev_rev" "$prev_tag"
      else
        failure='PROD was rolled back but the release store could not be updated; do not deploy until it is fixed.'
      fi
      return
    fi
    failure='PROD synthetic booking failed during the manual rollback.'
  else
    show_apply_log "$run/apply.log" "$apply_fail_limit"
    failure='The manual rollback apply failed on the node.'
  fi
  [[ "$mode" == 0 ]] || return 0
  printf 'Manual rollback to %s (%s) failed; restoring %s (%s).\n' \
    "$prev_rev" "$prev_tag" "$cur_rev" "$cur_tag"
  tag="$prev_tag"
  if write_kubeconfig; then
    SEATLY_ROLLBACK_DIR="$store/current" apply_release > "$run/rollback.log" 2>&1 && restored=1
    show_apply_log "$run/rollback.log" "$rollback_limit"
    if [[ "$restored" == 1 ]] && smoke "$run/smoke-rollback.out"; then
      printf 'SEATLY-ROLLBACK-RESTORED %s %s\n' "$cur_rev" "$cur_tag"
      return
    fi
  fi
  printf 'SEATLY-ROLLBACK-FAILED\n'
}

emit_evidence() {
  local LC_ALL=C f name bytes encoded remaining="$evidence_limit"
  shopt -s nullglob dotglob
  for f in "$root"/ci-results/prod/*; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    name="${f##*/}"
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || return 1
    bytes="$(wc -c < "$f")"
    encoded=$(( (bytes + 2) / 3 * 4 ))
    if (( encoded > remaining )); then
      printf 'SEATLY-FILE-SKIPPED %s (output limit)\n' "$name"
      remaining=-1
      continue
    fi
    printf 'SEATLY-FILE-BEGIN %s\n' "$name"
    base64 -w0 < "$f" || return 1
    printf '\nSEATLY-FILE-END\n'
    remaining=$((remaining - encoded))
  done
  return 0
}

if [[ "$mode" == 0 && "$rollback" == 0 ]]; then mkdir -- "$run/render"; fi
failure=''
if [[ "$rollback" == 1 ]]; then
  run_manual_rollback > "$run/report"
else
  run_release > "$run/report"
fi
emit_evidence > "$run/evidence.out" || fail 'Invalid evidence filename.'
evidence_bytes="$(wc -c < "$run/evidence.out")"
final_line="${failure:-SEATLY-NODE-RUN-OK}"
report_limit=$((stdout_limit - evidence_bytes - ${#final_line} - 1))
(( report_limit > 0 )) || fail 'Evidence filenames exceed the node output limit.'
tail -c "$report_limit" -- "$run/report"
cat "$run/evidence.out"
[[ -z "$failure" ]] || fail "$failure"
printf 'SEATLY-NODE-RUN-OK\n'
