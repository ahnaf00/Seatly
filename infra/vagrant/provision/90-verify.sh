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

# Monitoring (#660615): the containers made by 50-monitoring.sh.
etc=/etc/seatly-monitoring
declare -A memory=([seatly-prometheus]=419430400 [seatly-grafana]=536870912
  [seatly-alertmanager]=67108864 [seatly-blackbox]=50331648)
for name in seatly-prometheus seatly-grafana seatly-alertmanager seatly-blackbox; do
  state=$(docker inspect --format \
    '{{.State.Running}} {{.HostConfig.RestartPolicy.Name}} {{.HostConfig.NetworkMode}} {{.HostConfig.Memory}}' "$name")
  [[ $state == "true always host ${memory[$name]}" ]] || { echo "$name: $state" >&2; exit 1; }
  # Docker clears OOMKilled when it restarts a container, so count restarts instead.
  restarts=$(docker inspect --format '{{.RestartCount}}' "$name")
  [[ $restarts == 0 ]] || {
    echo "$name restarted $restarts times; look for an out-of-memory kill: journalctl -k | grep -i 'out of memory'" >&2
    exit 1
  }
  echo "$name: running, restart always, host network, memory limit ${memory[$name]} bytes, no restarts"
done
for url in http://127.0.0.1:9090/-/ready "http://$PRIVATE_IP:9090/-/ready" \
  http://127.0.0.1:9093/-/ready "http://$PRIVATE_IP:9093/-/ready" \
  http://127.0.0.1:9115/-/healthy "http://$PRIVATE_IP:3000/api/health"; do
  curl --fail --silent --show-error --retry 10 --retry-all-errors --retry-delay 2 --max-time 5 \
    -o /dev/null "$url"
  echo "OK $url"
done
code=$(curl --silent --max-time 5 -o /dev/null -w '%{http_code}' "http://$PRIVATE_IP:3000/api/search")
[[ $code == 401 ]] || { echo "Grafana answered $code without sign-in" >&2; exit 1; }
echo "Grafana without sign-in: 401"
code=$(curl --silent --max-time 5 -o /dev/null -w '%{http_code}' -u admin:admin "http://$PRIVATE_IP:3000/api/user")
[[ $code == 401 ]] || { echo "Grafana answered $code to the default password" >&2; exit 1; }
echo "Grafana with the default password admin:admin: 401"
if curl --silent --max-time 3 -o /dev/null "http://$PRIVATE_IP:9115/"; then
  echo "Blackbox answers on $PRIVATE_IP:9115; it must listen on 127.0.0.1 only" >&2
  exit 1
fi
[[ -z $(ss -Hltn 'sport = :9094') ]] || { echo 'Alertmanager cluster port 9094 is open' >&2; exit 1; }
echo "Blackbox listens on 127.0.0.1 only; Alertmanager cluster port 9094 is closed"
docker exec seatly-blackbox cat /etc/hosts | cmp -s - "$etc/blackbox/hosts" ||
  { echo "Blackbox does not use $etc/blackbox/hosts" >&2; exit 1; }
echo "Blackbox resolves names from $etc/blackbox/hosts"
check=(check config)
[[ -s $etc/secrets/k8s/prod/token ]] || check+=(--syntax-only)
docker exec seatly-prometheus promtool "${check[@]}" /etc/prometheus/prometheus.yml
docker exec seatly-alertmanager amtool check-config /etc/alertmanager/alertmanager.yml
free -m
docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}\t{{.CPUPerc}}' \
  seatly-prometheus seatly-grafana seatly-alertmanager seatly-blackbox
echo "Monitoring checks passed"
