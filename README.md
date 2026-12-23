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

Put your site in `html/` and rebuild.

## How it got this small

| Step | Download size |
|---|---|
| Static nginx with OpenSSL, PCRE, zlib and proxy, stripped, UPX | 1,449 KB |
| Drop those libraries and every module a static site does not use; `-Os`, LTO, `--gc-sections`; no UPX | 291 KB |
| Compress the binary with UPX | 225 KB |

UPX trades memory for size: about 1.8 MB instead of 1.3 MB at idle.
Some security tools also flag UPX binaries. To turn it off:

```bash
docker build --build-arg USE_UPX=0 -t nginx-min .
```

## Security

- Runs as UID 65534 on an unprivileged port.
- Works with a read-only filesystem, no capabilities and `no-new-privileges`. Compose and the tests use these settings.
- No shell or package manager in the image.
- The nginx source is verified by SHA-256.

## What it cannot do

- No TLS, gzip, proxying, redirects or `rewrite`. Run it behind a load balancer or CDN that handles TLS and compression.
- Image scanners cannot see the nginx version in a `scratch` image. Watch the [nginx security advisories](https://nginx.org/en/security_advisories.html) and update `NGINX_VERSION` and `NGINX_SHA256` together.
