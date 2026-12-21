#!/bin/sh
# check-vte-cross.sh <VTE install directory> - build tests/vte-harness.c
#   against the VTE in that directory (lib/pkgconfig/vte-2.91-gtk4.pc) and
#   the GTK of the 10.11 build, start it as an .app with open, and check that
#   the text of a command appears in the terminal.
#   OLDMAC_PREFIXES  pkg-config directories for GTK and the rest (default:
#                    ~/OldMac-Ptyxis/oldmac/prefix and ~/oldmac-build/prefix)
# Run on the 10.11 Mac in the GUI session.  Exit 0 / 1 / 3 (no VTE there,
# or it cannot be built against).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
V=${1:?usage: check-vte-cross.sh <VTE install directory>}
[ -f "$V/lib/pkgconfig/vte-2.91-gtk4.pc" ] || precond "no vte-2.91-gtk4.pc in $V/lib/pkgconfig"
PREFIXES=${OLDMAC_PREFIXES:-$HOME/OldMac-Ptyxis/oldmac/prefix $HOME/oldmac-build/prefix}
PKG_CONFIG_PATH=$V/lib/pkgconfig
for p in $PREFIXES; do PKG_CONFIG_PATH=$PKG_CONFIG_PATH:$p/lib/pkgconfig; done
export PKG_CONFIG_PATH
PC=$(command -v pkg-config || echo "$HOME/oldmac-build/prefix/bin/pkg-config")
W=$(mktemp -d /tmp/check-vte.XXXXXX)
trap 'rm -rf "$W"' EXIT
A=$W/VteHarness.app
mkdir -p "$A/Contents/MacOS"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>vte-harness</string><key>CFBundleIdentifier</key><string>local.oldmac.vte-harness</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' > "$A/Contents/Info.plist"
flags=$("$PC" --cflags --libs vte-2.91-gtk4 gtk4 2>"$W/pc.err") || { cat "$W/pc.err"; precond "pkg-config cannot find vte-2.91-gtk4 and gtk4"; }
cc -O1 -Wall -o "$A/Contents/MacOS/vte-harness" "$T/vte-harness.c" $flags 2> "$W/cc.err" || { cat "$W/cc.err"; precond "the harness does not build"; }
open -W -n "$A" --args "$W/result" || precond "open failed"
r=$(cat "$W/result" 2>/dev/null)
case "$r" in
rc=0) pass "VTE shows the output of a command" ;;
"") fail "the harness wrote no result (it ended early)" ;;
*) fail "${r#rc=1 }" ;;
esac
finish
