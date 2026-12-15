#!/bin/bash
# Builds PHP 8.3 + shared extensions (igbinary, redis w/ igbinary, ssh2) into /home/xc_vm/bin/php.
# No ionCube, no xcvm_core. Run on an Ubuntu 24.04 build host.
set -euo pipefail
V=8.3.37
SRC="${SRC:-/home/claude/build/src}"
P=/home/xc_vm/bin/php
mkdir -p "$SRC" && cd "$SRC"
[ -f php-$V.tar.gz ] || curl -fsSLO https://www.php.net/distributions/php-$V.tar.gz
echo "cdd2ed867cb104ececff7c0292142c807c68a6b6da1b114ead4d586fba628a4f  php-$V.tar.gz" | sha256sum -c -
for x in "igbinary/igbinary 3.2.16" "phpredis/phpredis 6.3.0" "php/pecl-networking-ssh2 1.6.1"; do
  set -- $x; [ -d "ext-$(basename $1)" ] || git clone -q --depth 1 --branch "$2" "https://github.com/$1.git" "ext-$(basename $1)"
done
rm -rf php-$V && tar xzf php-$V.tar.gz && cd php-$V

./configure \
  --prefix=$P \
  --with-config-file-path=$P/lib \
  --enable-fpm --with-fpm-user=xc_vm --with-fpm-group=xc_vm \
  --disable-cgi --disable-phpdbg \
  --with-libdir=lib/x86_64-linux-gnu \
  --with-openssl --with-zlib --with-curl \
  --enable-gd --with-jpeg --with-freetype --with-webp \
  --enable-mbstring --with-mysqli=mysqlnd --with-pdo-mysql=mysqlnd \
  --enable-sockets --enable-pcntl --enable-bcmath --enable-exif --enable-ftp \
  --enable-intl --with-gmp \
  --with-zip --with-sodium --with-readline --with-password-argon2 \
  --enable-opcache

make -j2
make install

for ext in ext-igbinary ext-phpredis ext-pecl-networking-ssh2; do
  cd "$SRC/$ext"
  make distclean >/dev/null 2>&1 || true
  $P/bin/phpize
  if [ "$ext" = "ext-phpredis" ]; then
    ./configure --with-php-config=$P/bin/php-config --enable-redis-igbinary
  else
    ./configure --with-php-config=$P/bin/php-config
  fi
  make -j2
  make install
done
echo BUILD_PHP83_DONE
