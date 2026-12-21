#!/bin/sh
# make-harness-app.sh <source.c> <out.app> <pkg-config module>... - build a
#   small GTK program into an .app (C executable: open on 10.11 refuses an
#   app whose executable is a shell script).  Libraries are found through
#   ~/OldMac-Ptyxis/oldmac/prefix and ~/oldmac-build/prefix (OLDMAC_PREFIXES).
# Exit 0, or 3 when a module is missing or the program does not build.
SRC=${1:?usage: make-harness-app.sh <source.c> <out.app> <module>...}
A=${2:?usage}; shift 2
PREFIXES=${OLDMAC_PREFIXES:-$HOME/OldMac-Ptyxis/oldmac/prefix $HOME/oldmac-build/prefix}
PKG_CONFIG_PATH=
for p in $PREFIXES; do PKG_CONFIG_PATH=$PKG_CONFIG_PATH${PKG_CONFIG_PATH:+:}$p/lib/pkgconfig; done
export PKG_CONFIG_PATH
PC=$(command -v pkg-config || echo "$HOME/oldmac-build/prefix/bin/pkg-config")
N=$(basename "$A" .app | tr 'A-Z' 'a-z')
flags=$("$PC" --cflags --libs "$@") || { echo "pkg-config cannot find: $*" >&2; exit 3; }
mkdir -p "$A/Contents/MacOS"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>%s</string><key>CFBundleIdentifier</key><string>local.oldmac.%s</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' "$N" "$N" > "$A/Contents/Info.plist"
cc -O1 -Wall -o "$A/Contents/MacOS/$N" "$SRC" $flags || { echo "the program does not build" >&2; exit 3; }
