#!/bin/bash
# Builds nginx 1.24.0 (HTTP) and nginx_rtmp (nginx 1.24.0 + nginx-rtmp-module v1.2.2) for /home/xc_vm/bin.
# Ubuntu 24.04 build host. Output: ./out/nginx/sbin/nginx, ./out/nginx_rtmp/sbin/nginx_rtmp
set -euo pipefail
apt-get install -y build-essential libssl-dev zlib1g-dev libpcre2-dev
mkdir -p src out && cd src
[ -f nginx-1.24.0.tar.gz ] || curl -fsSLO https://nginx.org/download/nginx-1.24.0.tar.gz
echo "77a2541637b92a621e3ee76776c8b7b40cf6d707e69ba53a940283e30ff2f55d  nginx-1.24.0.tar.gz" | sha256sum -c -
[ -d nginx-rtmp-module ] || git clone --depth 1 --branch v1.2.2 https://github.com/arut/nginx-rtmp-module.git
rm -rf nginx-1.24.0 && tar xzf nginx-1.24.0.tar.gz && cd nginx-1.24.0
COMMON="--user=xc_vm --group=xc_vm --with-threads --with-file-aio --with-http_ssl_module --with-http_v2_module --with-http_realip_module --with-http_stub_status_module --with-http_secure_link_module --with-http_gzip_static_module --with-pcre --with-pcre-jit --with-cc-opt=-O2"
build() { # prefix sbin-name extra
  local P=$1 N=$2; shift 2
  ./configure --prefix=$P --sbin-path=$P/sbin/$N --conf-path=$P/conf/nginx.conf --pid-path=$P/nginx.pid \
    --error-log-path=$P/logs/error.log --http-log-path=$P/logs/access.log \
    --http-client-body-temp-path=$P/client_body_temp --http-proxy-temp-path=$P/proxy_temp \
    --http-fastcgi-temp-path=$P/fastcgi_temp --http-uwsgi-temp-path=$P/uwsgi_temp --http-scgi-temp-path=$P/scgi_temp \
    $COMMON "$@"
  make -j"$(nproc)"
}
build /home/xc_vm/bin/nginx nginx && mkdir -p ../../out/nginx/sbin && cp objs/nginx ../../out/nginx/sbin/nginx && make clean
build /home/xc_vm/bin/nginx_rtmp nginx_rtmp --add-module=../nginx-rtmp-module && mkdir -p ../../out/nginx_rtmp/sbin && cp objs/nginx ../../out/nginx_rtmp/sbin/nginx_rtmp
strip ../../out/nginx/sbin/nginx ../../out/nginx_rtmp/sbin/nginx_rtmp
../../out/nginx/sbin/nginx -V
