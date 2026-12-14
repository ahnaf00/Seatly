#!/usr/bin/env bash
set -euo pipefail
set -E

command -v jq >/dev/null || { echo 'FAIL dev-build-push tests require jq' >&2; exit 1; }
# Native Windows jq writes CRLF to pipes. Use Unix line endings under Git Bash.
if [[ $(jq -nr '1') == $'1\r' ]]; then
  jq() { command jq "$@" | tr -d '\r'; }
  export -f jq
fi
script=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/dev-build-push.sh
scratch=$(mktemp -d)
trap 'cd / && rm -rf -- "$scratch"' EXIT
export scratch SEATLY_SOURCE="$scratch/src" SEATLY_RELEASE_LOCK="$scratch/lock"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$scratch"/{bin,registry,local,src}
export PATH="$scratch/bin:$PATH"
export registry=192.168.56.10:5000 prefix=trainee-30248-seatly-
names=(event-service booking-service payment-service ticket-worker seatly-web)
release="$SEATLY_SOURCE/deploy/kubernetes/overlays/dev/release"
record="$release/digest-record.json"
name='test setup'
fail() {
  printf 'FAIL %s (line %s)\n' "$name" "$1" >&2
  if [[ -f $scratch/output ]]; then cat "$scratch/output" >&2; fi
  exit 1
}
pass() { printf 'PASS %s\n' "$name"; }
trap 'fail "$LINENO"' ERR

cat > "$scratch/bin/stub" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
tool=${0##*/}
echo "$tool $*" >> "$scratch/calls"
unexpected() { echo "Unexpected $tool call: $*" >&2; exit 2; }
service_re='(event-service|booking-service|payment-service|ticket-worker|seatly-web)'
image_key() {
  [[ $1 == "$registry/$prefix"* && ${1#"$registry/$prefix"} =~ ^$service_re:([0-9a-f]{4,40})$ ]] || unexpected "$1"
  printf '%s.%s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
}
case "$tool" in
  flock) [[ $# == 2 && $* == '-x 9' ]] || unexpected "$@" ;;
  docker)
    case "$1" in
      build)
        [[ $# == 11 && ${*:2:8} == '--pull --no-cache --platform linux/amd64 --provenance=false --output type=docker,oci-mediatypes=true -t' ]] || unexpected "$@"
        key=$(image_key "${10}")
        service=${key%.*}
        context=services/$service
        [[ $service != seatly-web ]] || context=apps/$service
        [[ ${11} == */src/"$context" && -f ${11}/Dockerfile ]] || unexpected "$@"
        number=$(<"$scratch/sequence")
        echo "$((number + 1))" > "$scratch/sequence"
        printf 'sha256:%064x\n' "$number" > "$scratch/local/$key"
        ;;
      push|pull)
        [[ $# == 4 && $2 == --platform && $3 == linux/amd64 ]] || unexpected "$@"
        key=$(image_key "$4")
        file="$scratch/registry/$key"
        if [[ $1 == pull ]]; then
          jq -er '.config.digest' "$file" > "$scratch/local/$key"
        else
          id=$(<"$scratch/local/$key")
          type=application/vnd.oci.image.manifest.v1+json
          [[ $key != booking-service.* ]] || type=application/vnd.docker.distribution.manifest.v2+json
          printf '{ "schemaVersion": 2, "mediaType": "%s",\n  "config": {"digest":"%s"}, "layers":[] }\n\n' "$type" "$id" > "$file"
        fi
        ;;
      tag)
        [[ $# == 3 ]] || unexpected "$@"
        src=$(image_key "$2")
        dst=$(image_key "$3")
        [[ ${src%.*} == "${dst%.*}" ]] || unexpected "$@"
        cp "$scratch/local/$src" "$scratch/local/$dst"
        ;;
      image)
        if [[ $* == 'image prune --force' ]]; then exit 0; fi
        [[ $# == 5 && $2 == inspect && $3 == --format ]] || unexpected "$@"
        key=$(image_key "$5")
        case "$4" in
          '{{.Id}}') cat "$scratch/local/$key" ;;
          '{{.Created}}') [[ -f $scratch/local/$key ]]; echo '2026-01-01T00:00:00Z' ;;
          *) unexpected "$@" ;;
        esac
        ;;
      builder) [[ $* == 'builder prune --all --force' ]] || unexpected "$@" ;;
      buildx)
        [[ $# == 5 && ${*:2:3} == 'imagetools inspect --raw' ]] || unexpected "$@"
        case "$5" in
          docker.io/library/postgres:16.11-alpine|docker.io/library/redis:7.4.7-alpine|docker.io/nginx/nginx-prometheus-exporter:1.5.1) ;;
          *) unexpected "$@" ;;
        esac
        printf '{"manifests":[{"platform":{"os":"linux","architecture":"amd64"},"digest":"sha256:%064x"}]}\n' 123
        ;;
      *) unexpected "$@" ;;
    esac
    ;;
  curl)
    out= headers= write= method=GET data= header= url= flags=
    while (($#)); do
      case "$1" in
        -sS|-fsS) flags=$1 ;;
        -o) out=$2; shift ;;
        -w) write=$2; shift ;;
        -D) headers=$2; shift ;;
        -H) header=$2; shift ;;
        -X) method=$2; shift ;;
        --data-binary) data=$2; shift ;;
        "http://$registry/v2/$prefix"*) url=$1 ;;
        *) unexpected "$@" ;;
      esac
      shift
    done
    ref=${url#"http://$registry/v2/$prefix"}
    [[ $ref =~ ^$service_re/manifests/([0-9a-f]{4,40})$ && -n $out ]] || unexpected "$url"
    key="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"
    file="$scratch/registry/$key"
    case "$method" in
      GET)
        [[ -z $data && $header == 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' ]] || unexpected "$url"
        if [[ $flags == -sS && $write == '%{http_code}' && -z $headers ]]; then
          if [[ $key == "${error_key:-}" ]]; then
            [[ ${error_code:-500} != transport ]] || exit 7
            printf '%s' "${error_code:-500}"
          elif [[ -f $file ]]; then cat "$file" > "$out"; printf 200
          else : > "$out"; printf 404
          fi
        elif [[ $flags == -fsS && -n $headers && -z $write ]]; then
          cat "$file" > "$out"
          hash=$(sha256sum "$file")
          printf 'Docker-Content-Digest: sha256:%s\r\n' "${hash%% *}" > "$headers"
        else unexpected "$url"
        fi
        ;;
      PUT)
        [[ $flags == -fsS && -z $headers && -z $write && $out == /dev/null && $data == @* && ! -e $file ]] || unexpected "$url"
        type=$(jq -er '.mediaType' "${data#@}")
        [[ $header == "Content-Type: $type" ]] || unexpected "$header"
        cp "${data#@}" "$file"
        ;;
      *) unexpected "$method" ;;
    esac
    ;;
  *) unexpected "$tool" ;;
esac
STUB
for tool in docker curl flock; do
  cp "$scratch/bin/stub" "$scratch/bin/$tool"
  chmod +x "$scratch/bin/$tool"
done
echo 1 > "$scratch/sequence"
cd "$SEATLY_SOURCE"
git init -q -b main
git config user.name 'Release Test'
git config user.email 'test@example.invalid'
git config core.autocrlf false
for dir in services/{event-service,booking-service,payment-service,ticket-worker} apps/seatly-web; do
  mkdir -p "$dir"
  echo 'FROM scratch' > "$dir/Dockerfile"
done
commit() { git add -- "$1"; git commit -qm "$2"; }
run_release() {
  : > "$scratch/calls"
  bash "$script" build > "$scratch/output" 2>&1
  bash "$script" publish >> "$scratch/output" 2>&1
  jq -e --arg head "$(git rev-parse HEAD)" 'length == 5 and all(.[]; .commit == $head and has("reusedFrom"))' "$record" >/dev/null
}
counts() {
  [[ $(awk '$1=="docker" && $2=="build" {n++} END {print n+0}' "$scratch/calls") == "$1" ]]
  [[ $(awk '$1=="docker" && $2=="push" {n++} END {print n+0}' "$scratch/calls") == "$2" ]]
}
snapshot() {
  local head
  head=$(git rev-parse HEAD)
  cp "$record" "$scratch/$head.json"
}
check_service() {
  local service=$1 previous=$2 source=$3 digest old tag old_tag
  digest=$(jq -er --arg s "$service" --arg src "$source" '
    .[] | select(.service == $s and .reusedFrom == (if $src == "" then null else $src end)) | .digest' "$record")
  old=$(jq -er --arg s "$service" '.[] | select(.service == $s) | .digest' "$scratch/$previous.json")
  tag=$(git rev-parse --short HEAD)
  old_tag=$(git rev-parse --short "$previous")
  if [[ -n $source ]]; then
    [[ $digest == "$old" ]]
    cmp "$scratch/registry/$service.$old_tag" "$scratch/registry/$service.$tag"
  else
    [[ $digest != "$old" ]]
  fi
  [[ $(awk -v s="$service" '$1=="-" && $2=="name:" {name=$3} name==s && $1=="digest:" {print $2}' "$release/kustomization.yaml") == "$digest" ]]
}

name='first release builds and pushes all five services'
git add -- services apps/seatly-web
git commit -qm first
a=$(git rev-parse HEAD)
run_release
counts 5 5
jq -e 'all(.[]; .reusedFrom == null)' "$record" >/dev/null
snapshot
pass

name='web-only change preserves the other four manifests byte for byte'
echo web > apps/seatly-web/index.html
commit apps/seatly-web web
run_release
counts 1 1
grep -Eq '^docker build .*/src/apps/seatly-web$' "$scratch/calls"
grep -Fqx "docker push --platform linux/amd64 $registry/${prefix}seatly-web:$(git rev-parse --short HEAD)" "$scratch/calls"
for service in "${names[@]:0:4}"; do check_service "$service" "$a" "$a"; done
check_service seatly-web "$a" ''
snapshot
b=$(git rev-parse HEAD)
pass

name='rerunning the same release preserves digests and provenance'
run_release
counts 0 0
cmp "$scratch/$b.json" "$record"
pass

name='change outside the build contexts reuses every image'
echo docs > README
commit README docs
run_release
counts 0 0
for service in "${names[@]}"; do check_service "$service" "$b" "$b"; done
snapshot
d=$(git rev-parse HEAD)
pass

name='unchanged services cross an unpublished intermediate commit'
echo more >> README
commit README intermediate
echo final >> README
commit README release
run_release
counts 0 0
for service in "${names[@]}"; do check_service "$service" "$d" "$d"; done
snapshot
e=$(git rev-parse HEAD)
pass

name='a reverted service change ends the reuse walk'
echo different >> services/event-service/Dockerfile
commit services/event-service modified
echo 'FROM scratch' > services/event-service/Dockerfile
commit services/event-service reverted
run_release
counts 1 1
check_service event-service "$e" ''
snapshot
f=$(git rev-parse HEAD)
pass

name='registry errors during ancestor lookup abort the build'
echo pending >> README
commit README pending
export error_key="event-service.$(git rev-parse --short "$f")"
for error_code in 500 transport; do
  export error_code
  : > "$scratch/calls"
  if bash "$script" build > "$scratch/output" 2>&1; then fail "$LINENO"; fi
  counts 0 0
  grep -Fq "event-service at $f" "$scratch/output"
done
unset error_key error_code
pass

name='no-ff releases follow the first parent and can be reused in turn'
git checkout -qb feature
echo feature > feature.txt
commit feature.txt feature
run_release
git checkout -q main
git merge -q --no-ff feature -m merged
run_release
counts 0 0
for service in "${names[@]}"; do check_service "$service" "$f" "$f"; done
snapshot
merge=$(git rev-parse HEAD)
echo after >> README
commit README after
run_release
counts 0 0
for service in "${names[@]}"; do check_service "$service" "$merge" "$merge"; done
pass
