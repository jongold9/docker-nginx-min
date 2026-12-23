#!/usr/bin/env bash
# Compares speed and memory with an official image. Both get the same config, page and limits.
# The access log is off and the files are built in: otherwise the test measures how fast Docker
# stores logs and, on a Mac, how fast it shares folders.
# Images take turns, so that other load on the machine hits both.
set -euo pipefail
cd "$(dirname "$0")"
mine=${1:-nginx-min}
official=${2:-nginx:stable-alpine-slim}
rounds=${ROUNDS:-5} seconds=${SECONDS_PER_RUN:-4}
prefix=nginx-min-bench

cleanup() {
  docker rm -f "$prefix-0" "$prefix-1" "$prefix-client" >/dev/null 2>&1 || true
  docker network rm "$prefix" >/dev/null 2>&1 || true
  docker image rm "$prefix:0" "$prefix:1" >/dev/null 2>&1 || true
}
trap cleanup EXIT
cleanup

results=$(mktemp -d)
trap 'cleanup; rm -rf "$results"' EXIT
docker network create "$prefix" >/dev/null
images=("$mine" "$official")
for i in 0 1; do
  docker build -q -t "$prefix:$i" -f - . >/dev/null <<EOF
FROM alpine:3.25 AS config
COPY nginx.conf /
RUN sed -i 's/access_log .*/access_log off;/' /nginx.conf
FROM ${images[i]}
COPY --from=config /nginx.conf /etc/nginx/nginx.conf
COPY html /html
EOF
  docker run -d --name "$prefix-$i" --network "$prefix" --cpus 1 --user 65534:65534 --read-only \
    --tmpfs /tmp:uid=65534,gid=65534 --tmpfs /var/cache/nginx:uid=65534,gid=65534 --cap-drop ALL \
    "$prefix:$i" >/dev/null
done
docker run -d --name "$prefix-client" --network "$prefix" alpine:3.25 sleep 600 >/dev/null
docker exec "$prefix-client" apk add -q --no-cache wrk

# Memory of all nginx processes (PSS: shared pages are counted once), read from a container that
# shares their process namespace.
memory() {
  docker run --rm --pid "container:$prefix-$1" --user 65534:65534 alpine:3.25 sh -c \
    'cat $(grep -l nginx /proc/[0-9]*/comm | sed "s/comm/smaps_rollup/") | awk "/^Pss:/ { sum += \$2 } END { print sum }"'
}
median() { sort -n | awk '{ v[NR] = $1 } END { print v[int((NR + 1) / 2)] }'; }

for i in 0 1; do memory "$i" >"$results/idle$i"; done
for ((round = 1; round <= rounds; round++)); do
  for i in 0 1; do
    out=$(docker exec "$prefix-client" wrk -t2 -c64 -d"${seconds}s" --latency "http://$prefix-$i:8080/")
    ! grep -E 'Non-2xx|Socket errors' <<<"$out" || { echo "errors during the run of ${images[i]}" >&2; exit 1; }
    awk '/^Requests\/sec/ { print int($2) }' <<<"$out" >>"$results/rps$i"
  done
done
for i in 0 1; do memory "$i" >"$results/loaded$i"; done

printf '%-28s %14s %14s %12s %12s\n' image "median req/s" "min-max" "idle KB" "after KB"
for i in 0 1; do
  printf '%-28s %14s %14s %12s %12s\n' "${images[i]}" "$(median <"$results/rps$i")" \
    "$(sort -n "$results/rps$i" | sed -n '1p;$p' | paste -sd- -)" "$(<"$results/idle$i")" "$(<"$results/loaded$i")"
done
