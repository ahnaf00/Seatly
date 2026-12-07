#!/usr/bin/env bash
set -euo pipefail

install -d -m 0755 /etc/apt/keyrings /etc/docker
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
key=/etc/apt/keyrings/docker.asc
if [[ ! -s $key ]]; then
  curl -fsSL --retry 3 https://download.docker.com/linux/ubuntu/gpg -o "$tmp/key"
  install -m 0644 "$tmp/key" "$key"
fi

source /etc/os-release
repo=/etc/apt/sources.list.d/docker.list
echo "deb [arch=$(dpkg --print-architecture) signed-by=$key] https://download.docker.com/linux/ubuntu $VERSION_CODENAME stable" > "$tmp/repo"
if ! cmp -s "$tmp/repo" "$repo"; then
  install -m 0644 "$tmp/repo" "$repo"
fi
packages=(docker-ce docker-ce-cli containerd.io)
for pkg in "${packages[@]}"; do
  if [[ $(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null) != "install ok installed" ]]; then
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
    break
  fi
done

if ! id -nG vagrant | tr ' ' '\n' | grep -Fx docker >/dev/null; then
  usermod -aG docker vagrant
fi
cat > "$tmp/daemon.json" <<EOF
{
  "insecure-registries": ["$PRIVATE_IP:5000"],
  "log-driver": "json-file",
  "log-opts": {"max-size": "10m", "max-file": "3"}
}
EOF
if ! cmp -s "$tmp/daemon.json" /etc/docker/daemon.json; then
  dockerd --validate --config-file="$tmp/daemon.json"
  install -m 0644 "$tmp/daemon.json" /etc/docker/daemon.json
  systemctl restart docker
fi
systemctl enable --now docker
