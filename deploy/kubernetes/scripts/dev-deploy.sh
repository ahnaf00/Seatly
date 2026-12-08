#!/usr/bin/env bash
set -euo pipefail
cd /seatly/deploy/kubernetes/overlays/dev
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
ns=seatly-dev
[[ -s release/kustomization.yaml && -s release/revision.env ]] || { echo "Run dev-build-push.sh first" >&2; exit 1; }
bash create-secrets.sh
kubectl apply -f traefik-config.yaml
kubectl apply -k .
for db in postgres redis; do
  kubectl -n "$ns" rollout status "statefulset/$db" --timeout=5m
done

# Jobs have immutable pod templates. Run one at a time to bound release memory.
jobs=$(kubectl create -k jobs --dry-run=client -o json)
for name in migrate-event migrate-booking migrate-payment seed-events; do
  manifest=$(jq -es --arg name "$name" 'map(if .kind=="List" then .items[] else . end)
    | map(select(.kind=="Job" and .metadata.name==$name)) | select(length==1) | first' <<< "$jobs")
  kubectl -n "$ns" delete job "$name" --ignore-not-found --wait=true
  kubectl create -f - <<< "$manifest"
  kubectl -n "$ns" wait --for=condition=complete "job/$name" --timeout=4m
done
kubectl -n "$ns" patch cronjob expire-holds --type=merge -p '{"spec":{"suspend":false}}'
for name in event-service booking-service booking-relay payment-service ticket-worker seatly-web; do
  kubectl -n "$ns" rollout status "deployment/$name" --timeout=5m
done
kubectl -n kube-system rollout status deployment/traefik --timeout=3m
