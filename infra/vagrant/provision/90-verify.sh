#!/usr/bin/env bash
set -euo pipefail

k3s --version
kubectl wait --for=condition=Ready "node/$(hostname -s)" --timeout=60s
kubectl get nodes
docker version --format 'Docker Engine {{.Server.Version}}'
registry="$PRIVATE_IP:5000"
health=$(curl --retry 5 --retry-connrefused --max-time 5 -fsS "http://$registry/v2/")
[[ $health == '{}' ]]
echo "Registry /v2/ returned $health"

if ! docker image inspect "$SMOKE_IMAGE" >/dev/null 2>&1; then
  docker pull "$SMOKE_IMAGE"
fi
image="$registry/smoke/busybox:1"
docker tag "$SMOKE_IMAGE" "$image"
docker push "$image"

kubectl delete pod -n default -l app=seatly-registry-smoke --timeout=60s
kubectl run smoke -n default --labels=app=seatly-registry-smoke --image="$image" \
  --image-pull-policy=Always --restart=Never --command -- true
trap 'kubectl delete pod smoke -n default --ignore-not-found --timeout=60s' EXIT
kubectl wait -n default --for=jsonpath='{.status.phase}'=Succeeded pod/smoke --timeout=180s
kubectl get pod smoke -n default
kubectl delete pod smoke -n default --timeout=60s
trap - EXIT
echo "Registry push and K3s pull/run passed"

# Traefik's Helm job creates its Deployment asynchronously on a fresh node.
# Finish cold image pulls before taking an idle DR-1 sample.
timeout 360 bash -euc '
  until kubectl -n kube-system get deployment traefik --request-timeout=5s >/dev/null 2>&1; do
    sleep 3
  done
  kubectl -n kube-system rollout status deployment/coredns deployment/local-path-provisioner \
    deployment/metrics-server deployment/traefik --timeout=5m
'
