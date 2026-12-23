FROM alpine:3.25 AS builder

ARG NGINX_VERSION=1.30.9
ARG NGINX_SHA256=ac9d2bdee6da1f98e12eedf25775048dab2ca2253a4979f54f0402eaaf414039
# UPX: smaller image, about 0.5 MB more memory. Disable with --build-arg USE_UPX=0
ARG USE_UPX=1

RUN apk add --no-cache build-base linux-headers upx

WORKDIR /src
RUN wget -q "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" \
    && echo "${NGINX_SHA256}  nginx-${NGINX_VERSION}.tar.gz" | sha256sum -c - \
    && tar -xzf "nginx-${NGINX_VERSION}.tar.gz" --strip-components=1

RUN ./configure \
        --prefix=/etc/nginx \
        --sbin-path=/nginx \
        --conf-path=/etc/nginx/nginx.conf \
        --error-log-path=/dev/stderr \
        --http-log-path=/dev/stdout \
        --pid-path=/tmp/nginx.pid \
        --http-client-body-temp-path=/tmp/client_body \
        --with-cc-opt="-Os -flto=auto -ffunction-sections -fdata-sections -fno-asynchronous-unwind-tables -fno-unwind-tables" \
        --with-ld-opt="-static -Os -flto=auto -Wl,--gc-sections -Wl,--build-id=none" \
        --without-select_module \
        --without-poll_module \
        --without-http-cache \
        --without-http_charset_module \
        --without-http_gzip_module \
        --without-http_ssi_module \
        --without-http_userid_module \
        --without-http_access_module \
        --without-http_auth_basic_module \
        --without-http_mirror_module \
        --without-http_autoindex_module \
        --without-http_geo_module \
        --without-http_map_module \
        --without-http_split_clients_module \
        --without-http_referer_module \
        --without-http_rewrite_module \
        --without-http_proxy_module \
        --without-http_fastcgi_module \
        --without-http_uwsgi_module \
        --without-http_scgi_module \
        --without-http_grpc_module \
        --without-http_memcached_module \
        --without-http_limit_conn_module \
        --without-http_limit_req_module \
        --without-http_empty_gif_module \
        --without-http_browser_module \
        --without-http_upstream_hash_module \
        --without-http_upstream_ip_hash_module \
        --without-http_upstream_least_conn_module \
        --without-http_upstream_random_module \
        --without-http_upstream_keepalive_module \
        --without-http_upstream_zone_module \
    && make -j"$(nproc)" \
    && strip -s -R .comment -R .note.gnu.property objs/nginx \
    && if [ "$USE_UPX" = 1 ]; then upx --best --lzma objs/nginx; fi \
    && mkdir -p /rootfs/etc/nginx /rootfs/tmp \
    && cp objs/nginx /rootfs/nginx \
    && cp conf/mime.types /rootfs/etc/nginx/

FROM scratch
COPY --from=builder --chown=65534:65534 /rootfs /
COPY nginx.conf /etc/nginx/nginx.conf
COPY html /html

USER 65534:65534
EXPOSE 8080
STOPSIGNAL SIGQUIT
ENTRYPOINT ["/nginx", "-g", "daemon off;"]
