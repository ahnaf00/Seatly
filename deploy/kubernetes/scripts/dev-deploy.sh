#!/usr/bin/env bash
set -euo pipefail
cd "${SEATLY_SOURCE:-/seatly}/deploy/kubernetes/overlays/dev"
ns=seatly-dev
mode=${1:-operator}
case "$mode" in
  operator) export KUBECONFIG=/etc/rancher/k3s/k3s.yaml ;;
  pipeline) : "${KUBECONFIG:?Jenkins deploy credentials required}" ;;
  *) echo 'Expected operator or pipeline' >&2; exit 2 ;;
esac
[[ -s release/kustomization.yaml && -s release/revision.env ]] || { echo "Run dev-build-push.sh first" >&2; exit 1; }
revision=$(sed -n 's/^APP_REVISION=//p' release/revision.env)
[[ $revision =~ ^[a-f0-9]{7,40}$ ]]
if [[ $mode == operator ]]; then
  live=$(kubectl -n "$ns" get deployments -o json | jq -r \
    '[.items[].spec.template.metadata.labels["seatly/revision"] // empty] | unique | join(",")')
  echo "Manual deploy: live revision(s) ${live:-none}; requested $revision"
  if [[ -n $live && $live != "$revision" && ${SEATLY_CONFIRM_REVISION:-} != "$revision" ]]; then
    echo "To approve this revision change, set SEATLY_CONFIRM_REVISION=$revision" >&2
    exit 1
  fi
  bash create-secrets.sh
  kubectl apply -f traefik-config.yaml
  kubectl apply -k .
else
  kubectl create --dry-run=client -k . -o json | jq -es '
    [ .[] | if .kind=="List" then .items[] else . end | select(.kind!="Namespace") ]
    | if any(.[]; .kind=="Secret" or .metadata.namespace!="seatly-dev") then error("Unexpected operator resource")
      else {apiVersion:"v1", kind:"List", items:.} end' | kubectl -n "$ns" apply -f -
fi
for db in postgres redis; do kubectl -n "$ns" rollout status "statefulset/$db" --timeout=5m; done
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
if [[ $mode == operator ]]; then kubectl -n kube-system rollout status deployment/traefik --timeout=3m; fi
