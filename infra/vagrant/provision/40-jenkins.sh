#!/usr/bin/env bash
set -euo pipefail
umask 077
src=/seatly/infra/vagrant
config=/etc/seatly-jenkins
home=/var/lib/jenkins
opt=/opt/seatly-jenkins
stage=/run/seatly-jenkins-bootstrap
war_sha=39f69dbd41d78b050183684f81e2eb581bf032ed1c529e5d8fa8884b5fd062e2
trivy_sha=c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6
jenkins_version=2.580.3
trivy_version=0.77.0
exec 9>/run/lock/seatly-jenkins
flock 9
work=$(mktemp -d)
trap 'rm -rf "$work" "$stage"' EXIT
fetch() {
  curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 --max-time 600 "$1" -o "$2"
}
matches() {
  [[ -f $1 && $(sha256sum "$1" | cut -d' ' -f1) == "$2" ]]
}
packages=(openjdk-21-jre-headless fontconfig fonts-dejavu-core libharfbuzz0b)
for package in "${packages[@]}"; do
  if [[ $(dpkg-query -W -f='${Status}' "$package" 2>/dev/null || true) != 'install ok installed' ]]; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
    break
  fi
done
id jenkins >/dev/null 2>&1 || useradd --system --user-group --create-home --home-dir "$home" --shell /usr/sbin/nologin jenkins
install -d -m 0755 "$opt" "$config"
install -d -m 0700 -o jenkins -g jenkins "$home" "$home/plugins" "$home/init.groovy.d" /var/cache/seatly-trivy
changed=false
if ! matches "$opt/jenkins.war" "$war_sha"; then
  fetch "https://get.jenkins.io/war-stable/$jenkins_version/jenkins.war" "$work/jenkins.war"
  matches "$work/jenkins.war" "$war_sha" || { echo 'Jenkins checksum mismatch' >&2; exit 1; }
  install -m 0644 "$work/jenkins.war" "$opt/jenkins.war"
  changed=true
fi
if ! [[ -x /usr/local/bin/trivy ]] || [[ $(/usr/local/bin/trivy --version | awk '/^Version:/ {print $2; exit}') != "$trivy_version" ]]; then
  fetch "https://github.com/aquasecurity/trivy/releases/download/v$trivy_version/trivy_${trivy_version}_Linux-64bit.tar.gz" "$work/trivy.tgz"
  matches "$work/trivy.tgz" "$trivy_sha" || { echo 'Trivy checksum mismatch' >&2; exit 1; }
  tar -xzf "$work/trivy.tgz" -C "$work" trivy
  install -m 0755 "$work/trivy" /usr/local/bin/trivy
fi
while read -r name version digest; do
  path="$home/plugins/$name.jpi"
  sha=$(printf '%s' "$digest" | base64 -d | od -An -v -tx1 | tr -d ' \n')
  if ! matches "$path" "$sha"; then
    fetch "https://updates.jenkins.io/download/plugins/$name/$version/$name.hpi" "$work/plugin"
    matches "$work/plugin" "$sha" || { echo "Plugin checksum mismatch: $name" >&2; exit 1; }
    install -m 0644 "$work/plugin" "$path"
    changed=true
  fi
done < "$src/jenkins/plugins.lock"
copy_config() {
  if ! cmp -s "$1" "$2"; then install -m 0644 "$1" "$2"; changed=true; fi
}
copy_config "$src/jenkins/jenkins.yaml" "$config/jenkins.yaml"
copy_config "$src/jenkins/bootstrap.groovy" "$home/init.groovy.d/40-seatly.groovy"
copy_config "$src/jenkins/jenkins.service" /etc/systemd/system/seatly-jenkins.service
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
kubectl apply -f /seatly/deploy/kubernetes/overlays/dev/namespace.yaml
kubectl apply -f "$src/jenkins/identity.yaml"
copy_config /var/lib/rancher/k3s/server/tls/server-ca.crt "$config/k3s-ca.crt"
install -d -m 0700 "$src/.kube" "$stage"
admin="$src/.kube/jenkins-admin"
if [[ ! -s $admin ]]; then
  openssl rand -hex 32 > "$work/admin"
  cp "$work/admin" "$admin"
fi
install -m 0400 -o jenkins "$admin" "$stage/admin"
if [[ -s $src/.env.jenkins-github ]]; then
  tr -d '\r\n' < "$src/.env.jenkins-github" > "$stage/github"
else
  echo 'GitHub bootstrap file absent. Jobs will be disabled until it is supplied and provisioning reruns.'
fi
for attempt in {1..30}; do
  kubectl -n seatly-dev get secret jenkins-deploy-token -o jsonpath='{.data.token}' | base64 -d > "$stage/deploy"
  [[ ! -s $stage/deploy ]] || break
  sleep 2
done
[[ -s $stage/deploy ]]
fingerprint=$(cd "$stage" && sha256sum admin deploy && if [[ -f github ]]; then sha256sum github; fi)
if [[ ! -f "$config/bootstrap.sha256" || $(cat "$config/bootstrap.sha256") != "$fingerprint" || ! -s "$home/credentials.xml" ]]; then changed=true; fi
systemctl daemon-reload
systemctl enable seatly-jenkins.service
if [[ $changed == true ]]; then
  touch "$stage/pending"
  chown -R jenkins:jenkins "$stage"
  systemctl restart seatly-jenkins
  for attempt in {1..120}; do
    [[ ! -s $stage/configured ]] || break
    sleep 2
  done
  if [[ ! -s $stage/configured ]]; then
    systemctl stop seatly-jenkins
    echo 'Jenkins bootstrap did not finish' >&2
    exit 1
  fi
  printf '%s\n' "$fingerprint" > "$config/bootstrap.sha256"
else
  systemctl start seatly-jenkins
fi
curl --retry 12 --retry-connrefused -fsS "http://$PRIVATE_IP:8081/login" -o /dev/null
echo "Jenkins $jenkins_version ready, one executor, 640 MiB maximum heap, Trivy $trivy_version."
