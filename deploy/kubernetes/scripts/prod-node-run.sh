#!/usr/bin/env bash
set +x
set -euo pipefail
umask 077

# Runs on the PROD node through SSM Run Command (#660605); prod-deploy-ssm.sh sends it.
fail() { printf '%s\n' "$*"; exit 1; }
[[ $(id -u) == 0 ]] || fail 'Run as root through SSM.'
[[ $# == 0 ]] || fail 'Configure this script through environment variables only.'
root=$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)
cd "$root"
mode=${SEATLY_DRY_RUN:-0}
tag=${SEATLY_RELEASE_TAG:-}
[[ $mode == 0 || $mode == 1 ]] || fail 'SEATLY_DRY_RUN must be 0 or 1.'
[[ $tag =~ ^(v1\.0\.[0-9]+|dry-run)$ ]] || fail 'Invalid SEATLY_RELEASE_TAG.'
[[ $tag != dry-run || $mode == 1 ]] || fail 'The dry-run tag requires SEATLY_DRY_RUN=1.'

k3s=/usr/local/bin/k3s
[[ -x $k3s ]] || fail 'The k3s executable is required.'
ca=/var/lib/rancher/k3s/server/tls/server-ca.crt
[[ -r $ca ]] || fail 'The k3s server CA must be readable.'
run=$root/.run
mkdir -p "$run/bin"
printf '%s\n' '#!/bin/sh' 'exec /usr/local/bin/k3s kubectl "$@"' > "$run/bin/kubectl"
chmod 700 "$run/bin/kubectl"
export PATH="$run/bin:$PATH"

token=$("$k3s" kubectl -n seatly-prod create token seatly-deployer --duration=1h) ||
  fail 'Could not mint the seatly-deployer token.'
ca_b64=$(base64 -w0 < "$ca")
cat > "$run/kubeconfig" <<EOF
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

if SEATLY_KUBECONFIG="$run/kubeconfig" SEATLY_RELEASE_TAG="$tag" SEATLY_DRY_RUN="$mode" \
    bash "$root/deploy/kubernetes/scripts/prod-apply.sh" > "$run/apply.log" 2>&1; then
  printf 'prod-apply.sh output (last 8000 bytes):\n'
  tail -c 8000 "$run/apply.log"
else
  printf 'prod-apply.sh output (last 8000 bytes):\n'
  tail -c 12000 "$run/apply.log"
  fail 'prod-apply.sh failed on the node.'
fi

smoke_failed=0
ip=$("$k3s" kubectl -n kube-system get service traefik -o jsonpath='{.spec.clusterIP}') ||
  fail 'Could not read the Traefik service IP.'
[[ $ip =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || fail 'Invalid Traefik service IP.'
mkdir -p "$root/ci-results/prod"
if python3 "$root/deploy/kubernetes/scripts/prod-smoke.py" "https://$ip" \
    --evidence "$root/ci-results/prod" > "$run/smoke.out" 2>&1; then
  cat "$run/smoke.out"
else
  cat "$run/smoke.out"
  smoke_failed=1
fi

shopt -s nullglob dotglob
for f in "$root"/ci-results/prod/*; do
  [[ -f $f && ! -L $f ]] || continue
  name=${f##*/}
  [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || fail 'Invalid evidence filename.'
  printf 'SEATLY-FILE-BEGIN %s\n' "$name"
  base64 -w0 < "$f"
  printf '\nSEATLY-FILE-END\n'
done
[[ $smoke_failed == 0 ]] || fail 'PROD synthetic booking failed on the node.'
printf 'SEATLY-NODE-RUN-OK\n'
