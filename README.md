# nginx-min

[![CI](https://github.com/jongold9/docker-nginx-min/actions/workflows/ci.yml/badge.svg)](https://github.com/jongold9/docker-nginx-min/actions/workflows/ci.yml)

A 224 KB nginx image for static sites: one static binary on an empty (`scratch`) base.

| Image (arm64) | Download size | On disk |
|---|---|---|
| `nginx:stable` | 62.0 MB | 261 MB |
| `nginx:stable-alpine` | 28.7 MB | 102 MB |
| `nginx:stable-alpine-slim` | 8.9 MB | 30.5 MB |
| **nginx-min** | **224 KB** | **500 KB** |

**Download size** is the compressed image pulled from a registry.
**On disk** is `DISK USAGE` in `docker images`: Docker (containerd image store) keeps both the compressed image and its unpacked files. For nginx-min that is 225 KB + 275 KB.

Measured in December 2026.

## Run

```bash
docker compose up -d --build   # http://localhost:8080
./test.sh docker-nginx-min-nginx
```

Put your site in `html/` and rebuild. Or mount it into the published image (amd64 and arm64):

```bash
docker run -d -p 8080:8080 --read-only --tmpfs /tmp:uid=65534,gid=65534 --cap-drop ALL \
  -v "$PWD/html:/html:ro" ghcr.io/jongold9/nginx-min
```

## Speed and memory

Small does not mean slower. `./bench.sh nginx-min` compares the image with the smallest official one: same config, one CPU, 64 connections, access log off, five runs in turns.

| Image (arm64) | Requests per second, median | Range | Memory after the test |
|---|---|---|---|
| `nginx:stable-alpine-slim` | 60,014 | 55,376 to 64,939 | 6.7 MB |
| **nginx-min** | 61,345 | 54,017 to 65,232 | **1.3 MB** |

The ranges overlap, so there is no measurable difference in speed. The absolute numbers come from Docker on a busy laptop and say nothing about a server.

## How it got this small

| Step | Download size |
|---|---|
| Static nginx with OpenSSL, PCRE, zlib and proxy, stripped, UPX | 1,449 KB |
| Drop those libraries and every module a static site does not use; `-Os`, LTO, `--gc-sections`; no UPX | 291 KB |
| Compress the binary with UPX | 225 KB |

UPX trades memory for size: about 0.5 MB more at idle.
Some security tools also flag UPX binaries. To turn it off:

```bash
docker build --build-arg USE_UPX=0 -t nginx-min .
```

## Security

- Runs as UID 65534 on an unprivileged port.
- Works with a read-only filesystem, no capabilities and `no-new-privileges`. Compose and the tests use these settings.
- No shell or package manager in the image.
- The nginx source is verified by SHA-256.
- The published image is signed. This shows which commit and workflow built it:

  ```bash
  gh attestation verify oci://ghcr.io/jongold9/nginx-min:latest --repo jongold9/docker-nginx-min
  ```

- Scanners find nothing in a `scratch` image, and an empty report looks like good news. So `sbom.sh` lists what is compiled in (nginx and musl), the list is signed too, and CI scans it on every push and every Monday. The same job scans an old nginx and must find its known holes, which proves that the scan works.

## What it cannot do

- No TLS, gzip, proxying, redirects or `rewrite`. Run it behind a load balancer or CDN that handles TLS and compression.
- Updates are manual: when the weekly scan fails, change `NGINX_VERSION` and `NGINX_SHA256` together. A new vulnerability can appear in the [nginx advisories](https://nginx.org/en/security_advisories.html) before it reaches the scanner.
