#!/usr/bin/env bash
set -euo pipefail

name=seatly-registry
if docker container inspect "$name" >/dev/null 2>&1; then
  if [[ $(docker inspect -f '{{.Config.Image}}' "$name") == "$REGISTRY_IMAGE" ]]; then
    if [[ $(docker inspect -f '{{.State.Running}}' "$name") != true ]]; then
      docker start "$name"
    fi
    exit 0
  fi
  docker pull "$REGISTRY_IMAGE"
  docker rm -f "$name"
fi

install -d /var/lib/seatly-registry
docker run -d --name "$name" --restart always -p 5000:5000 \
  -v /var/lib/seatly-registry:/var/lib/registry "$REGISTRY_IMAGE"
