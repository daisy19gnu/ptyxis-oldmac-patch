#!/bin/sh
# pkg-config.sh - pkg-config for the cross build: reads only the .pc files
#   copied from the 10.11 Mac by setup.sh (OldMac-Ptyxis first, then
#   oldmac-build), and maps their absolute paths into cross/sysroot.
C=$(cd "$(dirname "$0")" && pwd)
S=$C/sysroot
[ -f "$C/sysroot.home" ] || { echo "precondition: run cross/setup.sh first" >&2; exit 3; }
MH=$(cat "$C/sysroot.home")
unset PKG_CONFIG_PATH
PKG_CONFIG_LIBDIR=$S$MH/OldMac-Ptyxis/oldmac/prefix/lib/pkgconfig:$S$MH/oldmac-build/prefix/lib/pkgconfig
PKG_CONFIG_SYSROOT_DIR=$S
export PKG_CONFIG_LIBDIR PKG_CONFIG_SYSROOT_DIR
exec pkg-config "$@"
