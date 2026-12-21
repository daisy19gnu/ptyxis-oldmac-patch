#!/bin/sh
# test_make_licenses.sh - run on the Linux host after release/collect-sources.sh.
#   Checks that oldmac-port/make-licenses.sh copies the license files that
#   sit deeper in a tarball or have a lower-case name: those of code built
#   into a bundled library (found by the final review, 2026-12-22).
#   Exit 0 when every expectation holds, 3 when the sources are not there.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
R=$T/..
[ -f "$R/release/sources-manifest.txt" ] || precond "no release/sources-manifest.txt (release/collect-sources.sh)"
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
"$R/oldmac-port/make-licenses.sh" "$W/Licenses" > "$W/log" 2>&1 || { cat "$W/log"; fail "make-licenses.sh failed"; }
for f in \
	gettext-1.0/gettext-runtime/intl/COPYING.LIB \
	gnutls-3.8.14/lib/inih/LICENSE.txt \
	gnutls-3.8.14/lib/crau/LICENSE \
	gnutls-3.8.14/lib/accelerated/x86/license.txt \
	gtk-4.24.2/gtk/roaring/COPYING \
	gtk-4.24.2/gtk/timsort/COPYING \
	harfbuzz-14.4.0/src/ms-use/COPYING
do
	[ -f "$W/Licenses/$f" ] && pass "Licenses/$f" || fail "no Licenses/$f"
done
finish
