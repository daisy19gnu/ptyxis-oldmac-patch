#!/bin/sh
# check-preedit.sh - Japanese input in progress (the preedit) in VTE on
#   OS X 10.11: block cursor, preedit-start/end, the candidate window's
#   position and the selected clause.  tests/preedit-harness.c is copied
#   from the macOS port (macOS-Ptyxis 1fec9a4, 2026-12-16) with one change
#   for x86_64 (first_rect: objc_msgSend_stret, marked "OldMac"); see it
#   for the steps and the checks.  It is built twice against the GTK,
#   libadwaita and VTE of this build:
#     control  GTK and VTE only.  Expected to FAIL: shows that the checks
#              detect the problem.  If it passes, GTK or VTE has changed.
#     ptyxis   with src/ptyxis-macos-preedit.c, made by applying
#              oldmac-port/patches/patch-src_ptyxis-macos-preedit_c to an
#              empty folder (the code shipped).  Must PASS.
#   Each runs as an .app started with open (tests/run-and-record.c keeps
#   its output and exit code).  The PNGs of each step are kept in
#   tests/out/preedit-<run>/.
#   OLDMAC_PREFIXES  pkg-config directories (default: ~/OldMac-Ptyxis/oldmac/prefix
#                    and ~/oldmac-build/prefix)
# Run on the 10.11 Mac in the GUI session.  Exit 0 / 1 / 3 (cannot build or run).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
PATCH=$T/../oldmac-port/patches/patch-src_ptyxis-macos-preedit_c
[ -f "$PATCH" ] || precond "no $PATCH"
PREFIXES=${OLDMAC_PREFIXES:-$HOME/OldMac-Ptyxis/oldmac/prefix $HOME/oldmac-build/prefix}
PKG_CONFIG_PATH=""
for p in $PREFIXES; do PKG_CONFIG_PATH=$PKG_CONFIG_PATH${PKG_CONFIG_PATH:+:}$p/lib/pkgconfig; done
export PKG_CONFIG_PATH
PC=$(command -v pkg-config || echo "$HOME/oldmac-build/prefix/bin/pkg-config")
pgrep -x preedit-harness > /dev/null && precond "a preedit-harness is already running"
W=$(mktemp -d /tmp/check-preedit.XXXXXX)
trap 'rm -rf "$W"' EXIT
FLAGS=$("$PC" --cflags --libs gtk4 libadwaita-1 vte-2.91-gtk4 2> "$W/pc.err") || { cat "$W/pc.err"; precond "pkg-config cannot find gtk4, libadwaita-1 and vte-2.91-gtk4"; }
echo "  GTK $("$PC" --modversion gtk4), libadwaita $("$PC" --modversion libadwaita-1), VTE $("$PC" --modversion vte-2.91-gtk4)"
mkdir "$W/fix"
(cd "$W/fix" && patch -s -p0 < "$PATCH") && [ -f "$W/fix/src/ptyxis-macos-preedit.c" ] || precond "the patch does not make src/ptyxis-macos-preedit.c"
rc_control=""; rc_ptyxis=""
for run in control ptyxis; do
	A=$W/Preedit-$run.app
	mkdir -p "$A/Contents/MacOS"
	printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>run-and-record</string><key>CFBundleIdentifier</key><string>local.oldmac.preedit-%s</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' "$run" > "$A/Contents/Info.plist"
	cc -Wall -o "$A/Contents/MacOS/run-and-record" "$T/run-and-record.c" 2> "$W/cc.err" || { cat "$W/cc.err"; precond "run-and-record does not build"; }
	case $run in
	control) extra="" ;;
	ptyxis) extra="-DWITH_PTYXIS_PREEDIT -I$W/fix/src $W/fix/src/ptyxis-macos-preedit.c" ;;
	esac
	cc -Wall -o "$W/preedit-harness" "$T/preedit-harness.c" $extra $FLAGS -lobjc 2> "$W/cc.err" || { cat "$W/cc.err"; precond "the harness does not build ($run)"; }
	O=$T/out/preedit-$run
	rm -rf "$O"; mkdir -p "$O"
	open -W -n "$A" --args "$W/$run.log" "$W/preedit-harness" "$O" || precond "open failed ($run)"
	rm -f "$W/preedit-harness"
	echo "  === $run ==="; sed 's/^/    /' "$W/$run.log" 2>/dev/null
	r=$(sed -n 's/^rc=//p' "$W/$run.log" 2>/dev/null)
	eval "rc_$run=\$r"
done
case "$rc_control" in
1) pass "control (GTK and VTE only) fails as expected: the checks detect the problem" ;;
0) pass "control passes: GTK or VTE now does this without the Ptyxis patch (NOTE)" ;;
*) precond "control could not run (rc=$rc_control)" ;;
esac
case "$rc_ptyxis" in
0) pass "with the Ptyxis patch" ;;
1) fail "with the Ptyxis patch" ;;
*) precond "the patched run could not run (rc=$rc_ptyxis)" ;;
esac
finish
