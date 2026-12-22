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

lookup() {
  getent "$1" "$2" || [[ $? == 2 ]]  # getent returns 2 for a missing key.
}

for key in seatly-export 10001; do
  group=$(lookup group "$key")
  if [[ -n $group ]]; then
    IFS=: read -r name _ gid _ <<< "$group"
    if [[ $name != seatly-export || $gid != 10001 ]]; then
      echo "seatly-export group name or GID conflicts" >&2
      exit 1
    fi
  fi
  user=$(lookup passwd "$key")
  if [[ -n $user ]]; then
    IFS=: read -r name _ uid gid _ home shell <<< "$user"
    if [[ $name != seatly-export || $uid != 10001 || $gid != 10001 ]]; then
      echo "seatly-export user name, UID or primary GID conflicts" >&2
      exit 1
    fi
  fi
done

if [[ -z $group ]]; then
  groupadd --system --gid 10001 seatly-export
fi
if [[ -z $user ]]; then
  useradd --system --uid 10001 --gid 10001 --no-create-home \
    --home-dir /nonexistent --shell /usr/sbin/nologin seatly-export
elif [[ $home != /nonexistent || $shell != /usr/sbin/nologin ]]; then
  usermod --home /nonexistent --shell /usr/sbin/nologin seatly-export
fi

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
