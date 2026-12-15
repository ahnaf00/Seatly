#!/usr/bin/env bash
# PROD tunnel for monitoring (#660615). Run it in Git Bash on the workstation,
# with your own AWS login, and keep it open 09:00-18:00 on service days (AS-08).
#   1. Finds the running PROD node by its Name tag (prod-instance.sh).
#   2. Writes its address for prod.seatly.internal into the Blackbox hosts file
#      in the DEV VM. The file is rewritten in place, because the Blackbox
#      container mounts that exact file.
#   3. Opens one Session Manager port-forward from local port 16443 to the K3s
#      API (6443) and one SSH reverse forward, so 127.0.0.1:16443 inside the VM
#      reaches the PROD API.
# It reconnects after a drop and waits quietly while the node or the VM is
# stopped. Ctrl+C closes both forwards. The instance ID and the public IP are
# never printed.
set +x
set -euo pipefail
umask 077

fail() { printf '%s\n' "$*" >&2; exit 1; }
say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*"; }

[[ $# == 0 ]] || fail 'This script takes no arguments.'
repo=$(git -C "$(dirname -- "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
export AWS_REGION=ap-southeast-1 AWS_DEFAULT_REGION=ap-southeast-1 AWS_PAGER=''
for tool in aws session-manager-plugin vagrant ssh taskkill timeout; do
  command -v "$tool" > /dev/null || fail "$tool is required."
done
source "$repo/deploy/kubernetes/scripts/prod-instance.sh"

port=16443
tmp=$(mktemp -d)
ssm_pid=
ssh_pid=
state=

# Close a forward and everything it started: aws.exe starts
# session-manager-plugin.exe, which would otherwise keep the port open.
stop_forwards() {
  local pid winpid
  for pid in $ssh_pid $ssm_pid; do
    if kill -0 "$pid" 2> /dev/null; then
      winpid=$(cat "/proc/$pid/winpid" 2> /dev/null || true)
      if [[ -n $winpid ]]; then
        taskkill //F //T //PID "$winpid" > /dev/null 2>&1 || true
      fi
      kill "$pid" 2> /dev/null || true
    fi
    wait "$pid" 2> /dev/null || true
  done
  ssm_pid=
  ssh_pid=
}

cleanup() {
  trap - EXIT INT TERM
  stop_forwards
  rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'say "Closing the PROD tunnel."; exit 0' INT TERM

# Print a waiting message once, not on every retry.
note() {
  if [[ $state != "$1" ]]; then
    state=$1
    say "$2"
  fi
}

# The VM's own SSH settings, read again on every round (the port can change).
vm_config() {
  (cd "$repo/infra/vagrant" && timeout 120 vagrant ssh-config) > "$tmp/ssh_config" 2> /dev/null &&
    grep -q '^Host default' "$tmp/ssh_config"
}
vm() { ssh -F "$tmp/ssh_config" -o BatchMode=yes -o ConnectTimeout=15 default "$@"; }

node_address() {
  local ip
  ip=$(timeout 60 aws ec2 describe-instances --instance-ids "$1" \
    --query 'Reservations[0].Instances[0].PublicIpAddress' --output text 2> /dev/null) || return 1
  [[ $ip =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
  printf '%s\n' "$ip"
}

# Runs in the VM. Reads the new file on stdin and writes it over the old one
# only if it differs, with ">" so the inode stays the same.
read -r -d '' write_hosts << 'EOF' || true
sudo sh -c 'new=$(cat); [ -f "$0" ] || exit 3
[ "$new" = "$(cat "$0")" ] && exit 0
printf "%s\n" "$new" > "$0" && echo updated' /etc/seatly-monitoring/blackbox/hosts
EOF

update_hosts() {
  local result
  printf '%s\n' '127.0.0.1 localhost' '::1 localhost ip6-localhost ip6-loopback' \
    '# prod.seatly.internal is added by ops/monitoring/prod-tunnel.sh' \
    "$1 prod.seatly.internal" > "$tmp/hosts"
  result=$(vm "$write_hosts" < "$tmp/hosts" 2> /dev/null) || return 1
  if [[ $result == updated ]]; then
    say 'Blackbox hosts file in the VM updated for prod.seatly.internal.'
  fi
}

say "Starting the PROD tunnel on local port $port. Ctrl+C closes it."
while :; do
  if ! vm_config || ! vm true < /dev/null > /dev/null 2>&1; then
    note vm 'Waiting for the DEV VM (run vagrant up in infra/vagrant). Checking every 60 s.'
    sleep 60
    continue
  fi

  if ! instance=$(resolve_prod_instance 2> "$tmp/lookup.err"); then
    if grep -q 'not running' "$tmp/lookup.err"; then
      note stopped 'The PROD node is not running. Waiting quietly, checking every 60 s.'
    else
      note lookup "Cannot find the PROD node: $(head -n 1 "$tmp/lookup.err") Check your AWS login. Retrying every 60 s."
    fi
    sleep 60
    continue
  fi

  if ! address=$(node_address "$instance"); then
    note address 'The PROD node has no public address yet. Retrying in 30 s.'
    sleep 30
    continue
  fi
  if ! update_hosts "$address"; then
    note hosts 'Cannot update the Blackbox hosts file in the VM. Run vagrant provision --provision-with 50-monitoring once. Retrying in 60 s.'
    sleep 60
    continue
  fi
  address=

  # The plugin's own output names the session and the AWS user, so it stays in $tmp.
  aws ssm start-session --target "$instance" --document-name AWS-StartPortForwardingSession \
    --parameters "portNumber=6443,localPortNumber=$port" < /dev/null > "$tmp/ssm.log" 2>&1 &
  ssm_pid=$!
  for _ in {1..30}; do
    if grep -q 'Waiting for connections' "$tmp/ssm.log" || ! kill -0 "$ssm_pid" 2> /dev/null; then
      break
    fi
    sleep 2
  done
  if ! grep -q 'Waiting for connections' "$tmp/ssm.log" || ! kill -0 "$ssm_pid" 2> /dev/null; then
    stop_forwards
    note ssm "The Session Manager port-forward did not open (is local port $port free?). Retrying in 30 s."
    sleep 30
    continue
  fi

  ssh -F "$tmp/ssh_config" -o BatchMode=yes -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
    -N -R "$port:127.0.0.1:$port" default < /dev/null > "$tmp/ssh.log" 2>&1 &
  ssh_pid=$!
  sleep 5
  if ! kill -0 "$ssh_pid" 2> /dev/null; then
    stop_forwards
    note ssh "The reverse forward into the VM did not open (port $port may still be held there). Retrying in 30 s."
    sleep 30
    continue
  fi

  state=up
  say "PROD tunnel open: 127.0.0.1:$port in the VM reaches the PROD K3s API."
  while kill -0 "$ssm_pid" 2> /dev/null && kill -0 "$ssh_pid" 2> /dev/null; do
    sleep 10
  done
  stop_forwards
  say 'The PROD tunnel dropped. Reconnecting in 10 s.'
  sleep 10
done
