#!/usr/bin/env bash
set -euo pipefail
umask 077

if [[ $# != 1 ]]; then
  echo 'Usage: bash prod-release.sh /path/to/promotion.json' >&2
  exit 1
fi
record=$1
overlays=$(dirname "$0")/../overlays
dev=$overlays/dev/release
prod=$overlays/prod
release=$prod/release

remove_release() {
  rm -f -- "$1/kustomization.yaml" "$1/revision.env" "$1/promotion.json" &&
    rmdir -- "$1"
}

cleanup() {
  if [[ -d $tmp/previous && ! -e $release ]]; then
    mv -T -- "$tmp/previous" "$release"
  fi
  if [[ -d $tmp/release ]]; then
    remove_release "$tmp/release"
  fi
  rm -f -- "$tmp/images"
  rmdir -- "$tmp"
}

# Stage on the target filesystem so both directory moves are renames.
tmp=$(mktemp -d "$prod/.release.XXXXXXXX")
trap cleanup EXIT
mkdir "$tmp/release"

export AWS_REGION=ap-southeast-1
export AWS_DEFAULT_REGION=$AWS_REGION
arn=$(aws sts get-caller-identity --query Arn --output text)
# The CI user is the Jenkins identity limited by the trainee boundary (#660605).
if [[ ! $arn =~ ^arn:aws:sts::([0-9]{12}):assumed-role/trainee-30248-seatly-role-pipeline/[^/]+$ &&
      ! $arn =~ ^arn:aws:iam::([0-9]{12}):user/trainee-30248-seatly-user-ci$ ]]; then
  echo 'Use the MFA pipeline role or the Jenkins CI user before writing a PROD release.' >&2
  exit 1
fi
registry="${BASH_REMATCH[1]}.dkr.ecr.$AWS_REGION.amazonaws.com"
revision=$(sed -n 's/^APP_REVISION=//p' "$dev/revision.env")
if [[ ! $revision =~ ^[a-f0-9]{7,40}$ ]]; then
  echo 'Invalid APP_REVISION in the DEV release.' >&2
  exit 1
fi

# Validate the same copy of the promotion record that will accompany the release.
cp -- "$record" "$tmp/release/promotion.json"
python3 - "$dev/kustomization.yaml" "$tmp/release" "$registry" "$revision" > "$tmp/images" <<'PY'
import json
import re
import sys
from pathlib import Path

import yaml

dev_file, output_dir, registry, revision = sys.argv[1:]
output = Path(output_dir)
services = ["event-service", "booking-service", "payment-service", "ticket-worker", "seatly-web"]
with open(dev_file, encoding="utf-8") as manifest:
    images = yaml.safe_load(manifest)["images"]
with (output / "promotion.json").open(encoding="utf-8") as record:
    promotions = json.load(record)
if not isinstance(images, list) or not all(isinstance(image, dict) for image in images):
    sys.exit("Expected a DEV release images list")
if (not isinstance(promotions, list) or len(promotions) != len(services)
        or not all(isinstance(entry, dict) for entry in promotions)):
    sys.exit("Expected a promotion array with exactly five service records")


def dev_image(name):
    matches = [image for image in images if image.get("name") == name]
    if len(matches) != 1:
        sys.exit(f"Expected one DEV image for {name}")
    image = matches[0]
    digest = image.get("digest")
    if not isinstance(digest, str) or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        sys.exit(f"Invalid DEV digest for {name}")
    return image


with (output / "kustomization.yaml").open("w", encoding="ascii", newline="\n") as component:
    component.write("apiVersion: kustomize.config.k8s.io/v1alpha1\nkind: Component\nimages:\n")
    for service in services:
        image = dev_image(service)
        digest = image["digest"]
        if image.get("newName") != f"192.168.56.10:5000/trainee-30248-seatly-{service}":
            sys.exit(f"Invalid DEV repository for {service}")
        matches = [entry for entry in promotions if entry.get("service") == service]
        if len(matches) != 1:
            sys.exit(f"Expected one promotion record for {service}")
        if not (matches[0].get("dev_digest") == matches[0].get("ecr_digest") == digest):
            sys.exit(f"Promotion digests do not match DEV for {service}")
        component.write(f"  - name: {service}\n"
                        f"    newName: {registry}/trainee-30248-seatly-ecr-{service}\n"
                        f"    digest: {digest}\n")
        print(service, digest, sep="\t")

    for name in ["postgres", "redis", "nginx-exporter"]:
        image = dev_image(name)
        component.write(f"  - name: {name}\n")
        for field in ["newName", "newTag"]:
            value = image.get(field)
            if not isinstance(value, str) or not value.strip():
                sys.exit(f"Missing or invalid DEV {field} for {name}")
            component.write(f"    {field}: {json.dumps(value)}\n")
        component.write(f"    digest: {image['digest']}\n")

    component.write("patches:\n"
                    "  - target:\n"
                    "      kind: Deployment\n"
                    "    patch: |-\n"
                    "      - op: add\n"
                    "        path: /spec/template/metadata/labels/seatly~1revision\n"
                    f'        value: "{revision}"\n')
PY

while IFS=$'\t' read -r service digest; do
  repo="trainee-30248-seatly-ecr-$service"
  if ! actual=$(aws ecr describe-images --repository-name "$repo" --image-ids "imageDigest=$digest" \
    --query 'imageDetails[0].imageDigest' --output text); then
    echo "Could not verify $digest in ECR repository $repo." >&2
    exit 1
  fi
  if [[ $actual != "$digest" ]]; then
    echo "Digest mismatch for $service: DEV $digest, ECR $actual" >&2
    exit 1
  fi
done < "$tmp/images"
printf 'APP_REVISION=%s\n' "$revision" > "$tmp/release/revision.env"

if [[ -e $release || -L $release ]]; then
  if [[ ! -d $release || -L $release ]]; then
    echo "Expected a PROD release directory at $release." >&2
    exit 1
  fi
  mv -T -- "$release" "$tmp/previous"
fi
mv -T -- "$tmp/release" "$release"
if [[ -d $tmp/previous ]]; then
  remove_release "$tmp/previous"
fi
printf 'PROD release %s written with five ECR digests matching DEV.\n' "$revision"
