#!/usr/bin/env bash
set -euo pipefail
cd "${SEATLY_SOURCE:-/seatly}"
root=$(pwd -P)
git_cmd=(git -c "safe.directory=$root")
commit=$("${git_cmd[@]}" rev-parse HEAD)
revision=$("${git_cmd[@]}" rev-parse --short "$commit")
registry=192.168.56.10:5000
release=deploy/kubernetes/overlays/dev/release
mode=${1:-all}
case "$mode" in all|build|publish) ;; *) echo 'Expected all, build or publish' >&2; exit 2;; esac
if [[ -n $("${git_cmd[@]}" status --porcelain -- services apps/seatly-web) ]]; then
  echo 'Commit application changes before tagging a release' >&2
  exit 1
fi
# Serialise local builds and registry tag checks across the operator and Jenkins.
lock=/run/lock/seatly-dev-release
if [[ ! -d $lock ]]; then mkdir -m 0755 "$lock" 2>/dev/null || [[ -d $lock ]]; fi
exec 9<"$lock"
flock -x 9
names=(event-service booking-service payment-service ticket-worker seatly-web)
mkdir -p "$release"
tmp=$(mktemp -d "$release/.build.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
accept='Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json'
if [[ $mode != publish ]]; then
  mkdir "$tmp/src"
  # Extract with normal modes whatever the caller's umask (Jenkins uses 0077): the
  # images run as a non-root user and must be able to read the copied source.
  "${git_cmd[@]}" archive "$commit" -- services apps/seatly-web | (umask 022; tar -x -C "$tmp/src")
  for name in "${names[@]}"; do
    context=services/$name
    [[ $name != seatly-web ]] || context=apps/$name
    repo="$registry/trainee-30248-seatly-$name"
    uri="http://$registry/v2/${repo#*/}/manifests/$revision"
    status=$(curl -sS -o /dev/null -w '%{http_code}' -H "$accept" "$uri")
    # Pull the image an earlier run published for this commit so Trivy scans it.
    # A --no-cache rebuild would give new image IDs and publish would refuse
    # to overwrite the tested tag.
    case "$status" in
      200)
        echo "Reusing published image $repo:$revision" >&2
        docker pull --platform linux/amd64 "$repo:$revision"
        ;;
      404)
        docker build --pull --no-cache --platform linux/amd64 --provenance=false --output type=docker,oci-mediatypes=true \
          -t "$repo:$revision" "$tmp/src/$context"
        ;;
      *) echo "Registry returned HTTP $status for $name" >&2; exit 1 ;;
    esac
    docker image inspect --format '{{.Id}}' "$repo:$revision" > "$tmp/$name.id"
  done
  # Builds use --no-cache, so the build cache is never reused: drop it and any untagged images
  # to keep the Jenkins VM disk from filling up.
  docker builder prune --all --force >/dev/null
  docker image prune --force >/dev/null
  mv "$tmp"/*.id "$release/"
  printf '%s\n' "$commit" > "$release/build.commit"
fi
[[ $mode != build ]] || exit 0
[[ $(cat "$release/build.commit") == "$commit" ]]
mkdir "$tmp/manifests"
printf 'apiVersion: kustomize.config.k8s.io/v1alpha1\nkind: Component\nimages:\n' > "$tmp/kustomization.yaml"
# Docker reports the config digest as the image ID with the classic store and the
# manifest digest with the containerd image store; accept either for the same image.
matches_image() { [[ $2 == "$1" ]] || jq -e --arg id "$1" '.config.digest == $id' "$3" >/dev/null; }
for name in "${names[@]}"; do
  repo="$registry/trainee-30248-seatly-$name"
  image="$repo:$revision"
  id=$(docker image inspect --format '{{.Id}}' "$image")
  [[ $(cat "$release/$name.id") == "$id" ]]
  uri="http://$registry/v2/${repo#*/}/manifests/$revision"
  manifest="$tmp/manifests/$name.json"
  status=$(curl -sS -w '%{http_code}' -H "$accept" -o "$manifest" "$uri")
  case "$status" in
    404) docker push --platform linux/amd64 "$image" ;;
    200) matches_image "$id" "sha256:$(sha256sum "$manifest" | cut -d' ' -f1)" "$manifest" || {
           echo "Refusing to overwrite tested tag $image" >&2; exit 1; } ;;
    *) echo "Registry returned HTTP $status for $name" >&2; exit 1 ;;
  esac
  curl -fsS -D "$tmp/headers" -H "$accept" "$uri" -o "$manifest"
  digest=$(tr -d '\r' < "$tmp/headers" | awk 'tolower($1)=="docker-content-digest:" {print $2}')
  [[ $digest == "sha256:$(sha256sum "$manifest" | cut -d' ' -f1)" ]]
  jq -e '.schemaVersion == 2' "$manifest" >/dev/null && matches_image "$id" "$digest" "$manifest" || {
    echo "Registry manifest for $image does not match the built image" >&2; exit 1; }
  jq -n --arg commit "$commit" --arg build "${BUILD_NUMBER:-manual}" --arg service "$name" \
    --arg repo "$repo" --arg digest "$digest" --arg time "$(docker image inspect --format '{{.Created}}' "$image")" \
    '{commit:$commit,build:$build,service:$service,repository:$repo,digest:$digest,buildTime:$time}' >> "$tmp/records"
  printf '  - name: %s\n    newName: %s\n    digest: %s\n' "$name" "$repo" "$digest" >> "$tmp/kustomization.yaml"
done
for item in postgres:16.11-alpine redis:7.4.7-alpine nginx/nginx-prometheus-exporter:1.5.1; do
  name=${item%:*}
  repo="docker.io/library/$name"
  if [[ $name == nginx/nginx-prometheus-exporter ]]; then repo="docker.io/$name"; name=nginx-exporter; fi
  digest=$(docker buildx imagetools inspect --raw "$repo:${item#*:}" | jq -er \
    '.manifests[] | select(.platform.os=="linux" and .platform.architecture=="amd64") | .digest')
  [[ $digest =~ ^sha256:[[:xdigit:]]{64}$ ]]
  printf '  - name: %s\n    newName: %s\n    newTag: %s\n    digest: %s\n' \
    "$name" "$repo" "${item#*:}" "$digest" >> "$tmp/kustomization.yaml"
done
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
jq -s '.' "$tmp/records" > "$tmp/digest-record.json"
mkdir -p "$release/manifests"
mv "$tmp/manifests/"*.json "$release/manifests/"
mv "$tmp/"{digest-record.json,revision.env,kustomization.yaml} "$release/"
