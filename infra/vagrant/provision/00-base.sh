#!/usr/bin/env bash
set -euo pipefail

packages=(curl ca-certificates jq git htop)
apt-get -o APT::Update::Error-Mode=any update
for pkg in "${packages[@]}"; do
  if [[ $(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null) != "install ok installed" ]]; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y "${packages[@]}"
    break
  fi
done
if [[ $(timedatectl show -p Timezone --value) != Asia/Dhaka ]]; then
  timedatectl set-timezone Asia/Dhaka
fi
if swapon --show=NAME --noheadings | grep . >/dev/null; then
  swapoff -a
fi
if awk '!/^ *#/ && $3 == "swap" {found=1} END {exit !found}' /etc/fstab; then
  sed -Ei '/^[[:space:]]*[^#[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+swap[[:space:]]/s/^/# /' /etc/fstab
  systemctl daemon-reload
fi

nat=$(ip -4 route show default | awk '{print $5; exit}')
if [[ -z $nat ]]; then
  echo 'Cannot find the NAT interface from the IPv4 default route' >&2
  exit 1
fi

tmp=$(mktemp -d /etc/.seatly-nat.XXXXXX)
trap 'rm -f "$tmp/netplan" "$tmp/sysctl"; rmdir "$tmp"' EXIT
cat > "$tmp/netplan" <<YAML
network:
  version: 2
  ethernets:
    $nat:
      dhcp4: true
      dhcp4-overrides:
        use-dns: false
      dhcp6: false
      accept-ra: false
      link-local: []
      nameservers:
        addresses: [8.8.8.8, 1.1.1.1]
YAML
printf 'net.ipv6.conf.%s.disable_ipv6 = 1\n' "$nat" > "$tmp/sysctl"

netplan_file=/etc/netplan/60-seatly-nat.yaml
sysctl_file=/etc/sysctl.d/60-seatly-nat-ipv6.conf
changed=false
if ! cmp -s "$tmp/netplan" "$netplan_file"; then
  chown root:root "$tmp/netplan"
  chmod 0600 "$tmp/netplan"
  mv "$tmp/netplan" "$netplan_file"
  changed=true
fi
if ! cmp -s "$tmp/sysctl" "$sysctl_file"; then
  chmod 0644 "$tmp/sysctl"
  mv "$tmp/sysctl" "$sysctl_file"
  changed=true
fi

# Update the running guest without bouncing the SSH link. Also re-apply when a DHCP
# renewal has put the old DNS servers back before the next boot.
if [[ $changed == true ]] || ip -6 addr show dev "$nat" | grep -q . ||
  ! resolvectl dns "$nat" | grep -Eq '(^|[[:space:]])8\.8\.8\.8([[:space:]]|$)'; then
  sysctl -q -p "$sysctl_file"
  netplan generate
  resolvectl dns "$nat" 8.8.8.8 1.1.1.1
  resolvectl flush-caches
fi

if ! ipv6=$(ip -6 addr show dev "$nat") || [[ -n $ipv6 ]]; then
  echo "Cannot verify that $nat is free of IPv6 addresses" >&2
  exit 1
fi
if ! resolvectl dns "$nat" | grep -Eq '(^|[[:space:]])8\.8\.8\.8([[:space:]]|$)'; then
  echo "Cannot verify DNS server 8.8.8.8 on $nat" >&2
  exit 1
fi
