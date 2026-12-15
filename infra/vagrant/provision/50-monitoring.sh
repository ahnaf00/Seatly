#!/usr/bin/env bash
# Monitoring on the DEV VM (#660615): the DEV cluster side from
# ops/monitoring/kubernetes/overlays/dev, then Prometheus, Alertmanager,
# Blackbox Exporter and Grafana as Docker containers on the host network.
# A second run with no input changes leaves every container as it is.
set -euo pipefail
umask 077
src=/seatly/infra/vagrant
ops=/seatly/ops/monitoring
etc=/etc/seatly-monitoring
data=/var/lib/seatly-monitoring
nobody=65534
grafana_uid=472
exec 9>/run/lock/seatly-monitoring
flock 9
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# versions.env is parsed, never sourced. Each value must be name:tag@sha256:digest.
declare -A image=()
pattern='^[a-z0-9.-]+(/[a-z0-9._-]+)+:[A-Za-z0-9._-]+@sha256:[0-9a-f]{64}$'
while IFS= read -r line || [[ -n $line ]]; do
  line=${line%$'\r'}
  if [[ -z $line || $line == '#'* ]]; then continue; fi
  key=${line%%=*}
  value=${line#*=}
  case $key in
    PROMETHEUS_IMAGE|ALERTMANAGER_IMAGE|BLACKBOX_IMAGE|GRAFANA_IMAGE) ;;
    *) echo "Unexpected line in versions.env: $key" >&2; exit 1 ;;
  esac
  [[ $value =~ $pattern ]] || { echo "$key must be name:tag@sha256:<digest>" >&2; exit 1; }
  name=${value%@*}
  image[$key]="${name%:*}@${value##*@}"
done < "$ops/versions.env"
for key in PROMETHEUS_IMAGE ALERTMANAGER_IMAGE BLACKBOX_IMAGE GRAFANA_IMAGE; do
  [[ -n ${image[$key]-} ]] || { echo "versions.env has no $key" >&2; exit 1; }
  if ! docker image inspect "${image[$key]}" >/dev/null 2>&1; then
    docker pull --quiet "${image[$key]}"
  fi
done
prometheus=${image[PROMETHEUS_IMAGE]}
alertmanager=${image[ALERTMANAGER_IMAGE]}
blackbox=${image[BLACKBOX_IMAGE]}
grafana=${image[GRAFANA_IMAGE]}

install -d -m 0755 "$etc" "$etc/prometheus" "$etc/prometheus/rules" "$etc/prometheus/tests" "$etc/alertmanager" \
  "$etc/blackbox" "$etc/grafana" "$etc/grafana/provisioning" \
  "$etc/grafana/provisioning/datasources" "$etc/grafana/provisioning/dashboards" \
  "$etc/grafana/provisioning/plugins" "$etc/grafana/provisioning/alerting" \
  "$etc/grafana/dashboards" "$data"
install -d -m 0700 "$etc/secrets"
install -d -m 0500 -o "$nobody" -g "$nobody" "$etc/secrets/k8s" "$etc/secrets/k8s/dev" "$etc/secrets/k8s/prod"
install -d -m 0500 -o "$nobody" -g "$nobody" "$etc/secrets/alertmanager"
install -d -m 0700 -o "$nobody" -g "$nobody" "$data/prometheus" "$data/alertmanager"
install -d -m 0700 -o "$grafana_uid" -g 0 "$data/grafana"

sync_file() {
  if ! cmp -s "$1" "$2"; then
    install -m 0644 "$1" "$2"
    echo "Updated $2"
  fi
}
# Copies the matching files of a repository folder and removes stale copies.
sync_dir() {
  local from=$1 match=$2 to=$3 file
  if [[ -d $from ]]; then
    for file in "$from"/$match; do
      if [[ -f $file ]]; then sync_file "$file" "$to/${file##*/}"; fi
    done
  fi
  for file in "$to"/$match; do
    if [[ -f $file && ! -f $from/${file##*/} ]]; then
      rm -f -- "$file"
      echo "Removed $file"
    fi
  done
}
sync_file "$ops/prometheus/prometheus.yml" "$etc/prometheus/prometheus.yml"
sync_dir "$ops/prometheus/rules" '*.yml' "$etc/prometheus/rules"
sync_dir "$ops/prometheus/tests" '*.yml' "$etc/prometheus/tests"
sync_file "$ops/blackbox/blackbox.yml" "$etc/blackbox/blackbox.yml"
sync_dir "$ops/grafana/provisioning/datasources" '*.yml' "$etc/grafana/provisioning/datasources"
sync_dir "$ops/grafana/provisioning/dashboards" '*.yml' "$etc/grafana/provisioning/dashboards"
sync_dir "$ops/grafana/dashboards" '*.json' "$etc/grafana/dashboards"

# Blackbox resolves prod.seatly.internal only through this file.
# ops/monitoring/prod-tunnel.sh adds that line and must rewrite the file in place,
# because the container mounts this exact file. There is no 127.0.0.1 entry for
# it, so a PROD probe can never pass against the VM's own Traefik.
hosts=$etc/blackbox/hosts
if [[ ! -f $hosts ]]; then
  printf '%s\n' '127.0.0.1 localhost' '::1 localhost ip6-localhost ip6-loopback' \
    '# prod.seatly.internal is added by ops/monitoring/prod-tunnel.sh' > "$work/hosts"
  install -m 0644 "$work/hosts" "$hosts"
  echo "Created $hosts"
fi

# DEV cluster side: namespace, exporters, read-only scrape identity.
# The DEV overlay also holds Roles and NetworkPolicies in seatly-dev. On a clean
# machine that namespace comes from the same file the DEV deploy applies.
if ! kubectl get namespace seatly-dev >/dev/null 2>&1; then
  kubectl apply -f /seatly/deploy/kubernetes/overlays/dev/namespace.yaml
fi
kubectl apply -k "$ops/kubernetes/overlays/dev"
for attempt in {1..30}; do
  kubectl -n monitoring get secret prometheus-reader-token -o jsonpath='{.data.token}' > "$work/token.b64" || true
  kubectl -n monitoring get secret prometheus-reader-token -o jsonpath='{.data.ca\.crt}' > "$work/ca.b64" || true
  if [[ -s $work/token.b64 && -s $work/ca.b64 ]]; then break; fi
  sleep 2
done
[[ -s $work/token.b64 && -s $work/ca.b64 ]] || { echo 'DEV prometheus-reader token was not issued' >&2; exit 1; }
base64 -d "$work/token.b64" > "$work/dev-token"
base64 -d "$work/ca.b64" > "$work/dev-ca"
if ! kubectl -n monitoring get secret postgres-exporter-auth >/dev/null 2>&1; then
  echo 'Secret monitoring/postgres-exporter-auth is missing: run ops/monitoring/kubernetes/create-db-monitor.sh seatly-dev once Postgres is Ready.'
fi

jwt='^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$'
install_access() {
  local env=$1 token=$2 ca=$3
  [[ $(cat "$token") =~ $jwt ]] || { echo "$env token is not a service account token (save it as plain ASCII: no BOM, not UTF-16)" >&2; exit 1; }
  grep -q -- '-----BEGIN CERTIFICATE-----' "$ca" || { echo "$env ca.crt is not a PEM certificate" >&2; exit 1; }
  if ! cmp -s "$token" "$etc/secrets/k8s/$env/token"; then
    install -m 0400 -o "$nobody" -g "$nobody" "$token" "$etc/secrets/k8s/$env/token"
    echo "Installed the $env scrape token"
  fi
  if ! cmp -s "$ca" "$etc/secrets/k8s/$env/ca.crt"; then
    install -m 0444 -o "$nobody" -g "$nobody" "$ca" "$etc/secrets/k8s/$env/ca.crt"
    echo "Installed the $env cluster CA"
  fi
}
install_access dev "$work/dev-token" "$work/dev-ca"

# PROD access is copied by hand into the ignored infra/vagrant/.monitoring/prod/ (step A6).
prod=$src/.monitoring/prod
if [[ -s $prod/token && -s $prod/ca.crt ]]; then
  tr -d '\r\n' < "$prod/token" > "$work/prod-token"
  tr -d '\r' < "$prod/ca.crt" > "$work/prod-ca"
  install_access prod "$work/prod-token" "$work/prod-ca"
elif [[ -e $prod/token || -e $prod/ca.crt ]]; then
  echo "PROD access is incomplete: $prod needs both token and ca.crt" >&2
  exit 1
else
  echo "No PROD token yet in $prod. PROD targets stay down until token and ca.crt are there and this script runs again."
fi

# SNS access for Alertmanager is created by hand into the ignored
# infra/vagrant/.monitoring/alerts/ (step B4): topic-arn holds the topic ARN and
# credentials holds the access key of trainee-30248-seatly-user-alerts as an AWS
# shared credentials file. The ARN is put into alertmanager.yml here, so the
# account ID stays out of the repository.
alerts=$src/.monitoring/alerts
arn='^arn:aws:sns:ap-southeast-1:[0-9]{12}:trainee-30248-seatly-sns-alerts$'
if [[ -s $alerts/topic-arn && -s $alerts/credentials ]]; then
  topic=$(tr -d '\r\n' < "$alerts/topic-arn")
  [[ $topic =~ $arn ]] || { echo "$alerts/topic-arn is not the ARN of trainee-30248-seatly-sns-alerts in ap-southeast-1" >&2; exit 1; }
  tr -d '\r' < "$alerts/credentials" > "$work/aws-credentials"
  if ! grep -qx '\[default\]' "$work/aws-credentials" ||
    ! grep -Eqx 'aws_access_key_id ?= ?AKIA[A-Z0-9]{16}' "$work/aws-credentials" ||
    ! grep -Eqx 'aws_secret_access_key ?= ?[A-Za-z0-9/+]{40}' "$work/aws-credentials"; then
    echo "$alerts/credentials needs [default], aws_access_key_id and aws_secret_access_key (plain ASCII: no BOM, not UTF-16)" >&2
    exit 1
  fi
  if ! cmp -s "$work/aws-credentials" "$etc/secrets/alertmanager/credentials"; then
    install -m 0400 -o "$nobody" -g "$nobody" "$work/aws-credentials" "$etc/secrets/alertmanager/credentials"
    echo "Installed the SNS access key for Alertmanager"
  fi
elif [[ -e $alerts/topic-arn || -e $alerts/credentials ]]; then
  echo "SNS access is incomplete: $alerts needs both topic-arn and credentials" >&2
  exit 1
else
  topic=arn:aws:sns:ap-southeast-1:000000000000:trainee-30248-seatly-sns-alerts
  rm -f -- "$etc/secrets/alertmanager/credentials"
  echo "No SNS access yet in $alerts. Alerts show in Alertmanager, but no email is sent until topic-arn and credentials are there and this script runs again."
fi
[[ $(grep -c SEATLY_SNS_TOPIC_ARN "$ops/alertmanager/alertmanager.yml") == 1 ]] ||
  { echo 'alertmanager.yml must hold the SEATLY_SNS_TOPIC_ARN placeholder exactly once' >&2; exit 1; }
sed "s|SEATLY_SNS_TOPIC_ARN|$topic|" "$ops/alertmanager/alertmanager.yml" > "$work/alertmanager.yml"
sync_file "$work/alertmanager.yml" "$etc/alertmanager/alertmanager.yml"

# Grafana admin password: made once, root-only on the host, read by Grafana as a file.
admin=$etc/secrets/grafana-admin
if [[ ! -s $admin ]]; then
  openssl rand -hex 24 | tr -d '\n' > "$work/admin"
  install -m 0400 -o "$grafana_uid" -g 0 "$work/admin" "$admin"
  echo "Created the Grafana admin password in $admin"
fi

# Check the configuration with the same images before any container changes.
check=(check config)
[[ -s $etc/secrets/k8s/prod/token ]] || check+=(--syntax-only)
docker run --rm --network none --user "$nobody:$nobody" --entrypoint /bin/promtool \
  -v "$etc/prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro" \
  -v "$etc/prometheus/rules:/etc/prometheus/rules:ro" \
  -v "$etc/secrets/k8s:/etc/prometheus/k8s:ro" \
  "$prometheus" "${check[@]}" /etc/prometheus/prometheus.yml
rules=()
for file in "$etc"/prometheus/rules/*.yml; do
  if [[ -f $file ]]; then rules+=("/etc/prometheus/rules/${file##*/}"); fi
done
if ((${#rules[@]})); then
  docker run --rm --network none --user "$nobody:$nobody" --entrypoint /bin/promtool \
    -v "$etc/prometheus/rules:/etc/prometheus/rules:ro" "$prometheus" check rules "${rules[@]}"
fi
tests=()
for file in "$etc"/prometheus/tests/*.yml; do
  if [[ -f $file ]]; then tests+=("/etc/prometheus/tests/${file##*/}"); fi
done
if ((${#tests[@]})); then
  docker run --rm --network none --user "$nobody:$nobody" --entrypoint /bin/promtool \
    -v "$etc/prometheus/rules:/etc/prometheus/rules:ro" \
    -v "$etc/prometheus/tests:/etc/prometheus/tests:ro" \
    "$prometheus" test rules "${tests[@]}"
fi
docker run --rm --network none --user "$nobody:$nobody" --entrypoint /bin/amtool \
  -v "$etc/alertmanager/alertmanager.yml:/etc/alertmanager/alertmanager.yml:ro" \
  "$alertmanager" check-config /etc/alertmanager/alertmanager.yml
docker run --rm --network none --user "$nobody:$nobody" \
  -v "$etc/blackbox/blackbox.yml:/etc/blackbox_exporter/config.yml:ro" \
  "$blackbox" --config.file=/etc/blackbox_exporter/config.yml --config.check

# Hash of the files a container reads at start. Tokens are left out: Prometheus
# reads them on every request. CA files are in: Prometheus reads them at start.
# The SNS access key is in: the AWS SDK in Alertmanager keeps it after the first read.
digest() {
  find "$@" -type f -print0 | sort -z | xargs -0 -r sha256sum | sha256sum | cut -d' ' -f1
}
# Recreates a container only when its image, settings or input files changed.
ensure() {
  local name=$1 inputs=$2 spec current
  shift 2
  spec=$(printf '%s\n' "$inputs" "$@" | sha256sum | cut -d' ' -f1)
  current=$(docker inspect --format '{{index .Config.Labels "seatly.spec"}}' "$name" 2>/dev/null || true)
  if [[ $current == "$spec" ]]; then
    if [[ $(docker inspect --format '{{.State.Running}}' "$name") != true ]]; then
      docker start "$name" >/dev/null
      echo "$name started, settings unchanged"
    else
      echo "$name unchanged"
    fi
    return 0
  fi
  docker rm -f "$name" >/dev/null 2>&1 || true
  docker run --detach --name "$name" --label "seatly.spec=$spec" "$@" >/dev/null
  echo "$name created with current settings"
}
hardening=(--restart always --network host --cap-drop ALL --security-opt no-new-privileges)

ensure seatly-prometheus "$(digest "$etc/prometheus" "$etc/secrets/k8s" \( -name '*.yml' -o -name ca.crt \))" \
  "${hardening[@]}" --memory 400m --memory-swap 400m --user "$nobody:$nobody" --read-only \
  -v "$etc/prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro" \
  -v "$etc/prometheus/rules:/etc/prometheus/rules:ro" \
  -v "$etc/secrets/k8s:/etc/prometheus/k8s:ro" \
  -v "$data/prometheus:/prometheus" \
  "$prometheus" \
  --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/prometheus \
  --web.listen-address=127.0.0.1:9090 \
  --web.listen-address="$PRIVATE_IP:9090" \
  --web.external-url="http://$PRIVATE_IP:9090/"

ensure seatly-alertmanager "$(digest "$etc/alertmanager" "$etc/secrets/alertmanager")" \
  "${hardening[@]}" --memory 64m --memory-swap 64m --user "$nobody:$nobody" --read-only \
  -e AWS_SHARED_CREDENTIALS_FILE=/etc/alertmanager/aws/credentials \
  -e AWS_EC2_METADATA_DISABLED=true \
  -v "$etc/alertmanager/alertmanager.yml:/etc/alertmanager/alertmanager.yml:ro" \
  -v "$etc/secrets/alertmanager:/etc/alertmanager/aws:ro" \
  -v "$data/alertmanager:/alertmanager" \
  "$alertmanager" \
  --config.file=/etc/alertmanager/alertmanager.yml \
  --storage.path=/alertmanager \
  --web.listen-address=127.0.0.1:9093 \
  --web.listen-address="$PRIVATE_IP:9093" \
  --web.external-url="http://$PRIVATE_IP:9093/" \
  --cluster.listen-address=

ensure seatly-blackbox "$(digest "$etc/blackbox/blackbox.yml")" \
  "${hardening[@]}" --memory 48m --memory-swap 48m --user "$nobody:$nobody" --read-only \
  -v "$etc/blackbox/blackbox.yml:/etc/blackbox_exporter/config.yml:ro" \
  -v "$hosts:/etc/hosts:ro" \
  "$blackbox" \
  --config.file=/etc/blackbox_exporter/config.yml \
  --web.listen-address=127.0.0.1:9115

ensure seatly-grafana "$(digest "$etc/grafana/provisioning")" \
  "${hardening[@]}" --memory 512m --memory-swap 512m --user "$grafana_uid:0" \
  -e GF_SERVER_HTTP_ADDR="$PRIVATE_IP" \
  -e GF_SERVER_HTTP_PORT=3000 \
  -e GF_SERVER_ROOT_URL="http://$PRIVATE_IP:3000/" \
  -e GF_SECURITY_ADMIN_USER=admin \
  -e GF_SECURITY_ADMIN_PASSWORD__FILE=/run/secrets/grafana-admin \
  -e GF_AUTH_ANONYMOUS_ENABLED=false \
  -e GF_USERS_ALLOW_SIGN_UP=false \
  -e GF_ANALYTICS_REPORTING_ENABLED=false \
  -e GF_ANALYTICS_CHECK_FOR_UPDATES=false \
  -e GF_ANALYTICS_CHECK_FOR_PLUGIN_UPDATES=false \
  -e GF_PLUGINS_PREINSTALL_DISABLED=true \
  -v "$admin:/run/secrets/grafana-admin:ro" \
  -v "$etc/grafana/provisioning:/etc/grafana/provisioning:ro" \
  -v "$etc/grafana/dashboards:/etc/grafana/dashboards:ro" \
  -v "$data/grafana:/var/lib/grafana" \
  "$grafana"

ready() {
  curl --fail --silent --show-error --retry 30 --retry-all-errors --retry-delay 2 --max-time 5 "$1" -o /dev/null
}
ready http://127.0.0.1:9090/-/ready
ready "http://$PRIVATE_IP:9090/-/ready"
ready http://127.0.0.1:9093/-/ready
ready "http://$PRIVATE_IP:9093/-/ready"
ready http://127.0.0.1:9115/-/healthy
ready "http://$PRIVATE_IP:3000/api/health"
echo "Monitoring ready: Grafana http://$PRIVATE_IP:3000, Prometheus http://$PRIVATE_IP:9090, Alertmanager http://$PRIVATE_IP:9093."
echo "Grafana user admin; password: sudo cat $admin"
