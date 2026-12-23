#!/usr/bin/env bash
# Prints a CycloneDX list of what is compiled into the binary. Scanners find nothing in the image
# by themselves: it has no package database, and the binary is packed.
set -euo pipefail
cd "$(dirname "$0")"

nginx=${NGINX_VERSION:-$(sed -n 's/^ARG NGINX_VERSION=//p' Dockerfile)}
builder=$(sed -n 's/^FROM \(.*\) AS builder$/\1/p' Dockerfile)
# musl is linked statically, so its version is that of the build image.
musl=${MUSL_VERSION:-$(docker run --rm "$builder" apk list --installed musl 2>/dev/null | sed -n 's/^musl-\([0-9][^ ]*\) .*/\1/p')}
[[ $nginx && $musl ]] || { echo "cannot find the versions" >&2; exit 1; }

# nginx has two CPE names: the vulnerability database files some CVEs under one, some under the other.
# The Alpine package URL lets scanners see fixes that Alpine applied to musl.
cat <<EOF
{
  "bomFormat": "CycloneDX",
  "specVersion": "1.6",
  "serialNumber": "urn:uuid:$(uuidgen | tr '[:upper:]' '[:lower:]')",
  "version": 1,
  "metadata": {"component": {"type": "container", "name": "nginx-min", "version": "$nginx"}},
  "components": [
    {
      "type": "application",
      "name": "nginx",
      "version": "$nginx",
      "licenses": [{"license": {"id": "BSD-2-Clause"}}],
      "purl": "pkg:generic/nginx@$nginx",
      "cpe": "cpe:2.3:a:f5:nginx_open_source:$nginx:*:*:*:*:*:*:*",
      "properties": [{"name": "syft:cpe23", "value": "cpe:2.3:a:f5:nginx:$nginx:*:*:*:*:*:*:*"}]
    },
    {
      "type": "library",
      "name": "musl",
      "version": "$musl",
      "licenses": [{"license": {"id": "MIT"}}],
      "purl": "pkg:apk/alpine/musl@$musl?distro=${builder/:/-}"
    }
  ]
}
EOF
