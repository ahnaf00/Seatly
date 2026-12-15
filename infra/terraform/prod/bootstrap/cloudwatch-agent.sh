#!/usr/bin/env bash
# Ship the Seatly PROD application logs to CloudWatch Logs, one log stream per
# service. Logs only: the agent config has no metrics section, so it adds no
# paid custom metrics. Terraform owns the log group and its 7-day retention
# (iam.tf); the node role may only create streams and put events in it.
# Runs as root: from the bootstrap at first boot, or by hand on a running node.
set -euo pipefail
umask 022

version=1.300075.0b2061
# SHA-256 of amazon-cloudwatch-agent.deb at that version. Its .sig was checked
# against the AWS CloudWatch Agent key 9376 16F3 450B 7D80 6CBD 9725 D581 6730 3B78 9C72.
sha=7b22430a255ebdeae68398f83b1e36d10194c5dc8824526c0d4f26ce3b6ea696
url="https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/amd64/$version/amazon-cloudwatch-agent.deb"
log_group=/trainee-30248/seatly/prod/app
region=ap-southeast-1
services="event-service booking-service booking-relay payment-service ticket-worker seatly-web"
agent=/opt/aws/amazon-cloudwatch-agent
config="$agent/etc/seatly-logs.json"

if [ "$(cat "$agent/bin/CWAGENT_VERSION" 2>/dev/null || true)" != "$version" ]; then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL --retry 3 "$url" -o "$tmp/amazon-cloudwatch-agent.deb"
  printf '%s  %s\n' "$sha" "$tmp/amazon-cloudwatch-agent.deb" | sha256sum --check
  dpkg -i "$tmp/amazon-cloudwatch-agent.deb"
fi

# Kubelet writes each container's log to
# /var/log/pods/<namespace>_<pod>_<uid>/<container>/<restart>.log (root only).
collect=""
for service in $services; do
  collect="$collect${collect:+,}
          {
            \"file_path\": \"/var/log/pods/seatly-prod_$service-*/$service/*.log\",
            \"log_group_name\": \"$log_group\",
            \"log_stream_name\": \"$service\"
          }"
done
cat > "$config" <<JSON
{
  "agent": {
    "region": "$region",
    "run_as_user": "root"
  },
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [$collect
        ]
      }
    }
  }
}
JSON

install -d /etc/systemd/system/amazon-cloudwatch-agent.service.d
cat > /etc/systemd/system/amazon-cloudwatch-agent.service.d/seatly.conf <<'UNIT'
[Service]
MemoryMax=200M
UNIT
systemctl daemon-reload

"$agent/bin/amazon-cloudwatch-agent-ctl" -a fetch-config -m ec2 -c "file:$config" -s
systemctl enable amazon-cloudwatch-agent.service
systemctl is-active amazon-cloudwatch-agent.service
systemctl show -p MemoryMax amazon-cloudwatch-agent.service
