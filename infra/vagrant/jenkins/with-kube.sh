#!/usr/bin/env bash
set -euo pipefail
umask 077
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
printf '%s' "${SEATLY_TOKEN:?missing deploy credential}" > "$dir/token"
unset SEATLY_TOKEN
export KUBECONFIG="$dir/config"
cat > "$KUBECONFIG" <<YAML
apiVersion: v1
kind: Config
clusters:
- name: dev
  cluster:
    server: https://192.168.56.10:6443
    certificate-authority: /etc/seatly-jenkins/k3s-ca.crt
users:
- name: jenkins
  user:
    tokenFile: $dir/token
contexts:
- name: dev
  context:
    cluster: dev
    user: jenkins
    namespace: seatly-dev
current-context: dev
YAML
"$@"
