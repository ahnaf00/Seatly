#!/usr/bin/env bash
set -euo pipefail
umask 077

record=${1:?Usage: bash promote-to-ecr.sh /path/to/promotion.json}
release=$(dirname "$0")/../overlays/dev/release/kustomization.yaml
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Validate the entire DEV release before publishing any image.
python3 - "$release" > "$tmp/images" <<'PY'
import re
import sys

import yaml

services = ["event-service", "booking-service", "payment-service", "ticket-worker", "seatly-web"]
with open(sys.argv[1], encoding="utf-8") as release:
    images = yaml.safe_load(release)["images"]
for service in services:
    matches = [image for image in images if image["name"] == service]
    if len(matches) != 1:
        sys.exit(f"Expected one DEV image for {service}")
    source = f"192.168.56.10:5000/trainee-30248-seatly-{service}"
    digest = matches[0].get("digest", "")
    if matches[0].get("newName") != source or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        sys.exit(f"Invalid DEV repository or digest for {service}")
    print(service, source, digest, sep="\t")
PY

export AWS_REGION=ap-southeast-1
export AWS_DEFAULT_REGION=$AWS_REGION
arn=$(aws sts get-caller-identity --query Arn --output text)
# The CI user is the Jenkins identity limited by the trainee boundary (#660605).
if [[ ! $arn =~ ^arn:aws:sts::([0-9]{12}):assumed-role/trainee-30248-seatly-role-pipeline/[^/]+$ &&
      ! $arn =~ ^arn:aws:iam::([0-9]{12}):user/trainee-30248-seatly-user-ci$ ]]; then
  echo 'Use the MFA pipeline role or the Jenkins CI user before promotion.' >&2
  exit 1
fi
registry="${BASH_REMATCH[1]}.dkr.ecr.$AWS_REGION.amazonaws.com"

# Verify the Linux amd64 archive against the upstream release's checksums.txt.
version=v0.22.1
archive=go-containerregistry_Linux_x86_64.tar.gz
sha=0ab7a1d6932a213aed964ce97666c3077fe691c8606413674a8b3e0b9ec4cda0
curl -fsSL --retry 3 "https://github.com/google/go-containerregistry/releases/download/$version/$archive" -o "$tmp/$archive"
printf '%s  %s\n' "$sha" "$tmp/$archive" | sha256sum --check
tar -xzf "$tmp/$archive" -C "$tmp" crane
export DOCKER_CONFIG="$tmp/auth"
mkdir "$DOCKER_CONFIG"
aws ecr get-login-password | "$tmp/crane" auth login "$registry" --username AWS --password-stdin

# Rename the completed record on the same filesystem only after all five digests match.
pending=$(mktemp "$record.XXXXXX")
trap 'rm -rf "$tmp"; rm -f "$pending"' EXIT
while IFS=$'\t' read -r service source digest; do
  repo="trainee-30248-seatly-ecr-$service"
  tag=${digest/:/-}
  "$tmp/crane" copy "$source@$digest" "$registry/$repo:$tag"
  actual=$(aws ecr describe-images --repository-name "$repo" --image-ids "imageTag=$tag" \
    --query 'imageDetails[0].imageDigest' --output text)
  if [[ $actual != "$digest" ]]; then
    echo "Digest mismatch for $service: DEV $digest, ECR $actual" >&2
    exit 1
  fi
  jq -n --arg service "$service" --arg dev "$digest" --arg ecr "$actual" \
    '{service: $service, dev_digest: $dev, ecr_digest: $ecr}' >> "$tmp/records"
done < "$tmp/images"
jq -s '.' "$tmp/records" > "$pending"
mv -T "$pending" "$record"
printf 'Verified all five images. Promotion record: %s\n' "$record"
