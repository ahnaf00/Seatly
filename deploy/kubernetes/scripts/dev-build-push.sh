#!/usr/bin/env bash
set -euo pipefail
cd /seatly
registry=192.168.56.10:5000
# The mounted checkout can have a different uid from the VM user.
git_cmd=(git -c safe.directory=/seatly)
commit=$("${git_cmd[@]}" rev-parse HEAD)
revision=$("${git_cmd[@]}" rev-parse --short "$commit")
if [[ -n $("${git_cmd[@]}" status --porcelain -- services apps/seatly-web) ]]; then
  echo "Commit application changes before tagging a release" >&2
  exit 1
fi
release=deploy/kubernetes/overlays/dev/release
mkdir -p "$release"
tmp=$(mktemp -d "$release/.build.XXXXXX")
context_root=$(mktemp -d)
trap 'rm -rf "$tmp" "$context_root"' EXIT
"${git_cmd[@]}" archive "$commit" -- services/event-service services/booking-service \
  services/payment-service services/ticket-worker apps/seatly-web | tar -x -C "$context_root"
cat > "$tmp/kustomization.yaml" <<'YAML'
apiVersion: kustomize.config.k8s.io/v1alpha1
kind: Component
images:
YAML
for name in event-service booking-service payment-service ticket-worker seatly-web; do
  context=services/$name
  [[ $name != seatly-web ]] || context=apps/$name
  repo="$registry/trainee-30248-seatly-$name"
  image="$repo:$revision"
  docker build --platform linux/amd64 --provenance=false -t "$image" "$context_root/$context"
  docker push --platform linux/amd64 "$image"
  digest=$(curl -fsSI -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
    "http://$registry/v2/${repo#*/}/manifests/$revision" | tr -d '\r' | awk 'tolower($1)=="docker-content-digest:" {print $2}')
  [[ $digest =~ ^sha256:[[:xdigit:]]{64}$ ]]
  printf '  - name: %s\n    newName: %s\n    digest: %s\n' "$name" "$repo" "$digest" >> "$tmp/kustomization.yaml"
  printf '%s %s\n' "$name" "$digest"
done
for item in postgres:16.11-alpine redis:7.4.7-alpine nginx/nginx-prometheus-exporter:1.5.1; do
  name=${item%:*}
  repo="docker.io/library/$name"
  if [[ $name == nginx/nginx-prometheus-exporter ]]; then
    repo="docker.io/$name"
    name=nginx-exporter
  fi
  digest=$(docker buildx imagetools inspect --raw "$repo:${item#*:}" | jq -er \
    '.manifests[] | select(.platform.os=="linux" and .platform.architecture=="amd64") | .digest')
  [[ $digest =~ ^sha256:[[:xdigit:]]{64}$ ]]
  printf '  - name: %s\n    newName: %s\n    newTag: %s\n    digest: %s\n' \
    "$name" "$repo" "${item#*:}" "$digest" >> "$tmp/kustomization.yaml"
done
# Roll application pods when only runtime configuration or the revision changes.
cat >> "$tmp/kustomization.yaml" <<YAML
patches:
  - target:
      kind: Deployment
    patch: |-
      - op: add
        path: /spec/template/metadata/labels/seatly~1revision
        value: "$revision"
YAML
printf 'APP_REVISION=%s\n' "$revision" > "$tmp/revision.env"
mv "$tmp/revision.env" "$release/revision.env"
mv "$tmp/kustomization.yaml" "$release/kustomization.yaml"
