#!/usr/bin/env bash
# Runs the image locked down (read-only, no capabilities) and checks behaviour and size.
set -euo pipefail
image=${1:-nginx-min}
max_bytes=300000

id=$(docker run -d --read-only --tmpfs /tmp:uid=65534,gid=65534 --cap-drop ALL \
  --security-opt no-new-privileges -p 127.0.0.1::8080 "$image")
trap 'docker rm -f "$id" >/dev/null' EXIT
url=http://$(docker port "$id" 8080/tcp)

check() {
  if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1: expected '$3', got '$2'"; exit 1; fi
}
fetch() { curl -s -o /dev/null --path-as-is --retry 5 --retry-connrefused -w "$1" "${@:2}"; }

check "serves the page"        "$(fetch '%{http_code} %{content_type}' "$url/")" "200 text/html"
check "missing file"           "$(fetch '%{http_code}' "$url/missing")" "404"
check "range request"          "$(fetch '%{http_code} %{size_download}' -r 0-9 "$url/")" "206 10"
check "path traversal blocked" "$(fetch '%{http_code}' "$url/../etc/nginx/nginx.conf")" "400"
check "runs as non-root"       "$(docker inspect -f '{{.Config.User}}' "$id")" "65534:65534"

size=$(docker export "$id" | tar -xOf - | wc -c | tr -d " ")
check "files take $size bytes, limit $max_bytes" "$((size <= max_bytes))" "1"

docker stop "$id" >/dev/null
check "graceful stop" "$(docker inspect -f '{{.State.ExitCode}}' "$id")" "0"
