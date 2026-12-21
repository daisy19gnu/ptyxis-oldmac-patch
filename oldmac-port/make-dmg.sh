#!/bin/sh
# make-dmg.sh <Ptyxis.app> <Licenses folder> <out .dmg> - run on the Mac.
#   Packs the app (oldmac-port/make-app.sh) into a compressed image with a
#   link to /Applications, "Read Me.txt" (oldmac-port/dmg-readme.txt) and
#   the Licenses folder (oldmac-port/make-licenses.sh).
#   Not signed: on OS X 10.11, Gatekeeper's "Open" (Control-click) is
#   enough, and no Developer ID is decided yet (docs/design 2 章).
# Exit 0, 1 (failure), 64 (usage).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
APP=${1:-}; LIC=${2:-}; DMG=${3:-}
[ -n "$DMG" ] && [ -d "$APP" ] && [ -f "$LIC/packages.tsv" ] || {
	echo "usage: make-dmg.sh <Ptyxis.app> <Licenses folder> <out .dmg>" >&2; exit 64; }
V=$(cat "$R/oldmac-port/VERSION")
W=$(mktemp -d /tmp/make-dmg.XXXXXX)
trap 'rm -rf "$W"' EXIT
ditto "$APP" "$W/root/Ptyxis.app"
ditto "$LIC" "$W/root/Licenses"
cp "$R/oldmac-port/dmg-readme.txt" "$W/root/Read Me.txt"
ln -s /Applications "$W/root/Applications"
mkdir -p "$(dirname "$DMG")"
rm -f "$DMG"
hdiutil create -quiet -volname "Ptyxis $V" -srcfolder "$W/root" -format UDZO "$DMG"
echo "dmg: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
