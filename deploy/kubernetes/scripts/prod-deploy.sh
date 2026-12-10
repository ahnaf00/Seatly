#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

fail() { printf '%s\n' "$*" >&2; exit 1; }
repo=$(git -C "$(dirname -- "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
cd "$repo"
source "$repo/deploy/kubernetes/scripts/prod-gate.sh"
prod_gate
[[ $# == 0 ]] || fail 'Configure this script through environment variables only.'
server=${SEATLY_PROD_SERVER:-https://127.0.0.1:16443}
[[ -n ${SEATLY_PROD_TOKEN:-} && -n ${SEATLY_PROD_CA_B64:-} ]] ||
  fail 'SEATLY_PROD_TOKEN and SEATLY_PROD_CA_B64 are required.'
[[ $server == https://* ]] || fail 'SEATLY_PROD_SERVER must use HTTPS.'
case "$server$SEATLY_PROD_TOKEN$SEATLY_PROD_CA_B64" in
  *$'\r'*|*$'\n'*) fail 'Kubeconfig inputs must each be a single line.' ;;
esac

tmp=$(mktemp -d)
cleanup() {
  rm -f -- "$tmp/kubeconfig"
  rmdir -- "$tmp"
}
trap cleanup EXIT
cat > "$tmp/kubeconfig" <<EOF
apiVersion: v1
kind: Config
clusters:
- name: seatly-prod
  cluster:
    server: '${server//\'/\'\'}'
    certificate-authority-data: '${SEATLY_PROD_CA_B64//\'/\'\'}'
users:
- name: seatly-deployer
  user:
    token: '${SEATLY_PROD_TOKEN//\'/\'\'}'
contexts:
- name: seatly-prod
  context:
    cluster: seatly-prod
    user: seatly-deployer
    namespace: seatly-prod
current-context: seatly-prod
EOF
unset SEATLY_PROD_TOKEN SEATLY_PROD_CA_B64
SEATLY_KUBECONFIG="$tmp/kubeconfig" bash "$repo/deploy/kubernetes/scripts/prod-apply.sh"
