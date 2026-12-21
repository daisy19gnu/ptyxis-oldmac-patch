#!/bin/bash
# build-on-mac.sh - run on the 10.11 Mac (build-ptyxis.sh calls it).
#   Extracts oldmac/src/ptyxis-<VERSION>.tar.xz into build/ptyxis-<VERSION>,
#   applies oldmac-port/patches/patch-* in name order (patch -p0, as the
#   macOS and OpenBSD ports do), builds with meson and installs into stage/.
#   The environment is that of oldmac/scripts/build.sh: the OS's own 10.11
#   headers and libraries (sysroot/), tools without xcrun (toolbin/), and
#   pkg-config reading oldmac/prefix first, then OLDMAC_BASE_PREFIX.
#   OLDMAC_BASE_PREFIX  default: ~/oldmac-build/prefix
#   JOBS                default: 2 (the Mac has 4 GB of memory)
# Exit 0, 1 (failed; the log is in build/ptyxis-<VERSION>.log).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
V=$(cat "$R/oldmac-port/VERSION")
BASEP=${OLDMAC_BASE_PREFIX:-$HOME/oldmac-build/prefix}
TC=$(dirname "$BASEP")
[ -d "$TC/sysroot" ] && [ -d "$TC/toolbin" ] || { echo "precondition: no sysroot/toolbin next to $BASEP" >&2; exit 3; }
SRC=$R/oldmac/src/ptyxis-$V.tar.xz
[ -f "$SRC" ] || { echo "precondition: no $SRC (oldmac/scripts/fetch.sh)" >&2; exit 3; }
P=$R/oldmac/prefix
# msgfmt: gettext is built as a tool only, not linked into prefix/ (recipes/gettext.sh)
GT=$(ls -d "$R"/oldmac/pkgs/gettext-*/bin 2>/dev/null | sort | tail -1)
[ -n "$GT" ] || { echo "precondition: no gettext in oldmac/pkgs (NO_LINK=1 oldmac/scripts/build.sh gettext-<version>)" >&2; exit 3; }
# update-desktop-database: meson's install step (gnome.post_install) runs it to
# refresh the Linux desktop-file cache, which macOS does not have.  A stub that
# does nothing stands in for it.
STUBS=$R/build/stubs
mkdir -p "$STUBS"
printf '#!/bin/sh\n# stub: macOS has no desktop-file cache (oldmac-port/build-on-mac.sh)\nexit 0\n' > "$STUBS/update-desktop-database"
chmod +x "$STUBS/update-desktop-database"
export PATH=$P/bin:$BASEP/bin:$GT:$TC/toolbin:/usr/bin:/bin:/usr/sbin:/sbin:$STUBS
export SDKROOT=$TC/sysroot
export MACOSX_DEPLOYMENT_TARGET=10.11
export PKG_CONFIG_PATH=$P/lib/pkgconfig:$P/share/pkgconfig:$BASEP/lib/pkgconfig:$BASEP/share/pkgconfig
export PKG_CONFIG_LIBDIR=$PKG_CONFIG_PATH
# The same additions as oldmac/scripts/build.sh (see the comments there)
CPP="-DTARGET_OS_OSX=1 -DTARGET_OS_BRIDGE=0 -include $R/oldmac/compat/oldmac-appkit-compat.h -Werror=objc-method-access"
INC="-I$P/include -I$BASEP/include $CPP"
LNK="-L$P/lib -Wl,-rpath,$P/lib -L$BASEP/lib -Wl,-rpath,$BASEP/lib"
B=$R/build/ptyxis-$V
LOG=$R/build/ptyxis-$V.log
STAGE=$R/stage
mkdir -p "$R/build"
rm -rf "$B" "$STAGE"
tar -xf "$SRC" -C "$R/build"
cd "$B"
for p in "$R"/oldmac-port/patches/patch-*; do
	patch -p0 -s --forward < "$p" > /dev/null || { echo "patch does not apply: $(basename "$p")" >&2; exit 1; }
done
{
	meson setup _build --prefix="$STAGE" --buildtype=release -Ddevelopment=false \
		-Dc_args="$INC" -Dobjc_args="$INC" -Dc_link_args="$LNK" -Dobjc_link_args="$LNK" &&
	ninja -C _build -j"${JOBS:-2}" &&
	ninja -C _build install
} > "$LOG" 2>&1 || { grep -E 'error:|ERROR|FAILED' "$LOG" | head -30; echo "build failed, see $LOG" >&2; exit 1; }
# 10.11 に無い ObjC メソッドの呼び出し (oldmac/scripts/check-objc-warnings.sh) は、ビルドを止める
"$R/oldmac/scripts/check-objc-warnings.sh" "$LOG" || exit 1
echo "ptyxis $V: installed in $STAGE"
