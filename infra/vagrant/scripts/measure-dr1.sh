#!/usr/bin/env bash
set -euo pipefail

date -u '+UTC %F %T'
TZ=Asia/Dhaka date '+Asia/Dhaka %F %T %z'
k3s --version
kubectl get nodes -o wide
kubectl get pods -A
free -m
df -h /
if ! timeout 60 bash -c 'until kubectl top node --request-timeout=5s; do sleep 3; done'; then
  echo "Node metrics unavailable after 60 seconds" >&2
  exit 1
fi
uptime
kubectl get pods -n kube-system -o json | jq -r '
  ["POD","RESTARTS"], (.items[] | [.metadata.name,
    ([.status.initContainerStatuses[]?.restartCount, .status.containerStatuses[]?.restartCount] | add // 0)])
  | @tsv'
