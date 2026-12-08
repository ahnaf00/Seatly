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
