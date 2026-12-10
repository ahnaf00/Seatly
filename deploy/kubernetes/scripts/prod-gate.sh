#!/usr/bin/env bash
# Sourced by prod-deploy.sh and prod-deploy-ssm.sh: release files, tag and approval gate.

prod_gate() {
  overlay=deploy/kubernetes/overlays/prod
  release=$overlay/release
  [[ -s $release/kustomization.yaml && -s $release/revision.env ]] ||
    fail 'Run prod-release.sh on the DEV VM first.'
  revision=$(sed -n 's/\r$//;s/^APP_REVISION=//p' "$release/revision.env")
  [[ $revision =~ ^[a-f0-9]{7,40}$ ]] || fail 'Invalid APP_REVISION in the PROD release.'
  tag=${SEATLY_RELEASE_TAG:-}
  mode=${SEATLY_DRY_RUN:-0}
  [[ $mode == 0 || $mode == 1 ]] || fail 'SEATLY_DRY_RUN must be 0 or 1.'
  if [[ $mode == 1 && -z $tag ]]; then
    tag=dry-run
  else
    [[ $tag =~ ^v1\.0\.[0-9]+$ ]] || fail 'SEATLY_RELEASE_TAG must match v1.0.<digits>.'
    commit=$(git rev-parse --verify "refs/tags/$tag^{commit}" 2>/dev/null) ||
      fail 'The requested local release tag is missing or does not identify a commit.'
    [[ $commit == "$revision"* ]] || fail 'The tagged commit does not match the release revision.'
  fi
  [[ ${SEATLY_CONFIRM_REVISION:-} == "$revision" ]] ||
    fail 'Set SEATLY_CONFIRM_REVISION to the exact release revision to approve deployment.'
  export SEATLY_RELEASE_TAG=$tag
}
