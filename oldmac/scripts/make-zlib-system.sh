#!/bin/bash
# make-zlib-system.sh: OS 付属の zlib (/usr/lib/libz) を指す zlib.pc だけのパッケージを作って link する
# なぜ: libpng.pc は Requires: zlib だが OS の zlib には .pc が無い (2026-12-12 cairo の setup で
# "Package 'zlib', required by 'libpng', not found")。版は OS のヘッダから取る (書き写さない)
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
V=$(sed -n 's/^#define ZLIB_VERSION "\(.*\)"/\1/p' "$R/sysroot/usr/include/zlib.h")
[ -n "$V" ] || { echo "ZLIB_VERSION が取れない" >&2; exit 1; }
NV=zlib-system-$V; P=$R/pkgs/$NV
[ ! -e "$P" ] || { echo "既にある: $P" >&2; exit 1; }
mkdir -p "$P/lib/pkgconfig"
cat > "$P/lib/pkgconfig/zlib.pc" <<PC
# OS 付属の zlib (scripts/make-zlib-system.sh が生成)。ヘッダは sysroot/usr/include、ライブラリは /usr/lib
Name: zlib
Description: zlib compression library (OS X system copy)
Version: $V
Libs: -lz
Cflags:
PC
"$R/prefix/bin/python3" "$R/scripts/pkg.py" link "$NV"
PKG_CONFIG_LIBDIR=$R/prefix/lib/pkgconfig "$R/prefix/bin/pkg-config" --modversion zlib
