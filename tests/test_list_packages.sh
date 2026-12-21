#!/bin/sh
# test_list_packages.sh - run on the Linux host or the Mac.  Checks that
#   oldmac-port/list-packages.sh names the package of every library in an
#   app, and fails (instead of writing a short list) when it cannot tell
#   the package of one.  Exit 0 when every expectation holds.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
L=$T/../oldmac-port/list-packages.sh
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

# make_tree <dir>: pkgs/a-1 (liba, a loader), pkgs/adwaita-icon-theme-51.0,
# pkgs/intl-shim-1.0, a prefix of links into them, and Resources with liba,
# the loader and libintl.8.dylib
make_tree () {
	d=$1
	mkdir -p "$d/pkgs/a-1/lib/gdk-pixbuf-2.0/2.10.0/loaders" "$d/pkgs/adwaita-icon-theme-51.0/share/icons/Adwaita" \
		"$d/pkgs/intl-shim-1.0/lib" "$d/prefix/lib/gdk-pixbuf-2.0/2.10.0/loaders" "$d/prefix/share/icons/Adwaita" \
		"$d/Res/lib/gdk-pixbuf-2.0/2.10.0/loaders"
	: > "$d/pkgs/a-1/lib/liba.1.dylib"
	: > "$d/pkgs/a-1/lib/gdk-pixbuf-2.0/2.10.0/loaders/libpixbufloader-x.so"
	: > "$d/pkgs/adwaita-icon-theme-51.0/share/icons/Adwaita/index.theme"
	: > "$d/pkgs/intl-shim-1.0/lib/libintl.8.dylib"
	ln -s "$d/pkgs/a-1/lib/liba.1.dylib" "$d/prefix/lib/liba.1.dylib"
	ln -s "$d/pkgs/a-1/lib/gdk-pixbuf-2.0/2.10.0/loaders/libpixbufloader-x.so" "$d/prefix/lib/gdk-pixbuf-2.0/2.10.0/loaders/libpixbufloader-x.so"
	ln -s "$d/pkgs/adwaita-icon-theme-51.0/share/icons/Adwaita/index.theme" "$d/prefix/share/icons/Adwaita/index.theme"
	: > "$d/Res/lib/liba.1.dylib"
	: > "$d/Res/lib/gdk-pixbuf-2.0/2.10.0/loaders/libpixbufloader-x.so"
	: > "$d/Res/lib/libintl.8.dylib"
}
run () { "$L" "$1/Res" "$1/pkgs/intl-shim-1.0/lib/libintl.8.dylib" 50.1 "$1/prefix" > "$1/out" 2> "$1/err"; }

make_tree "$W/good"
run "$W/good"; rc=$?
want=$(printf '%s\n' a-1 adwaita-icon-theme-51.0 intl-shim-1.0 ptyxis-50.1)
[ $rc = 0 ] && [ "$(cat "$W/good/out")" = "$want" ] && pass "every library's package is named" \
	|| fail "good tree: rc=$rc, got [$(tr '\n' ' ' < "$W/good/out")] $(cat "$W/good/err")"

make_tree "$W/unknown"
: > "$W/unknown/Res/lib/libz.1.dylib"
run "$W/unknown"; rc=$?
[ $rc = 1 ] && pass "a library in no prefix fails (rc=1)" || fail "a library in no prefix: rc=$rc, not 1"

make_tree "$W/nolink"
: > "$W/nolink/prefix/lib/libb.1.dylib"
: > "$W/nolink/Res/lib/libb.1.dylib"
run "$W/nolink"; rc=$?
[ $rc = 1 ] && pass "a prefix file that is not a link into pkgs/ fails (rc=1)" || fail "a prefix file not in pkgs/: rc=$rc, not 1"
finish
