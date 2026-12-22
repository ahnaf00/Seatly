#!/usr/bin/env bash
set -euo pipefail

case ${1:-install} in
  disable)
    systemctl disable --now seatly-export.timer
    exit
    ;;
  install) ;;
  *) echo "Usage: bash install-export.sh [install|disable]" >&2; exit 2 ;;
esac

node=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
src="$node/../../data/export"
app=/opt/seatly-export
install -d -m 0755 "$app"
install -m 0644 "$src"/{batch,commit_watermark,dispatch,host_dispatch,upload}.py "$app/"
install -m 0755 "$node/seatly-export-run" /usr/local/sbin/
install -d -m 0700 /etc/seatly
if [[ ! -e /etc/seatly/export.env ]]; then
  install -m 0600 "$node/export.env.example" /etc/seatly/export.env
fi
install -m 0644 "$node"/seatly-export.{service,timer} /etc/systemd/system/
systemctl daemon-reload
