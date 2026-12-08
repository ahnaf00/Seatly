#!/usr/bin/env bash
set -euo pipefail

iface=$(ip -j -4 addr show | jq -er --arg ip "$PRIVATE_IP" \
  '[.[] | select(any(.addr_info[]; .local == $ip)) | .ifname] | select(length == 1) | first')
echo "Using $iface for $PRIVATE_IP"
dir=/etc/rancher/k3s
install -d "$dir"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/registries.yaml" <<EOF
mirrors:
  "$PRIVATE_IP:5000":
    endpoint:
      - "http://$PRIVATE_IP:5000"
EOF
cat > "$tmp/config.yaml" <<EOF
node-ip: "$PRIVATE_IP"
flannel-iface: "$iface"
tls-san:
  - "$PRIVATE_IP"
disable:
  - servicelb
write-kubeconfig-mode: "0644"
EOF
changed=false
for file in registries.yaml config.yaml; do
  if ! cmp -s "$tmp/$file" "$dir/$file"; then
    install -m 0644 "$tmp/$file" "$dir/$file"
    changed=true
  fi
done

version=$(k3s --version 2>/dev/null | awk 'NR==1 {print $3}' || true)
if [[ $version != "$INSTALL_K3S_VERSION" || ! -f /etc/systemd/system/k3s.service ]]; then
  curl -fsSL --retry 3 "https://raw.githubusercontent.com/k3s-io/k3s/$INSTALL_K3S_VERSION/install.sh" -o "$tmp/install.sh"
  for attempt in 1 2 3; do
    if INSTALL_K3S_EXEC=server sh "$tmp/install.sh"; then
      break
    fi
    if [[ $attempt == 3 ]]; then
      echo "K3s installer failed after three attempts" >&2
      exit 1
    fi
    echo "Retrying pinned K3s installer after attempt $attempt" >&2
    sleep 5
  done
elif [[ $changed == true ]]; then
  systemctl restart k3s
else
  systemctl start k3s
fi

node="node/$(hostname -s)"
timeout 180 bash -c '
  until k3s kubectl get "$1" --request-timeout=5s >/dev/null 2>&1; do sleep 2; done
  exec k3s kubectl wait --for=condition=Ready "$1" --timeout=180s
' _ "$node"
echo "Seatly node Ready"

dest=/seatly/infra/vagrant/.kube
mkdir -p "$dest"
sed "s|https://127.0.0.1:|https://$PRIVATE_IP:|" "$dir/k3s.yaml" > "$tmp/host.yaml"
if ! cmp -s "$tmp/host.yaml" "$dest/seatly-dev.yaml"; then
  umask 077
  cp "$tmp/host.yaml" "$dest/.seatly-dev.tmp"
  mv -f "$dest/.seatly-dev.tmp" "$dest/seatly-dev.yaml"
fi
