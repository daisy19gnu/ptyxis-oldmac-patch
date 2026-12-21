#!/bin/sh
# build-dmg.sh - run on the Linux host.  Builds the .dmg on the 10.11 Mac
#   and brings it back:
#     1. build-ptyxis.sh: copy this tree to the Mac, build Ptyxis into stage/
#     2. on the Mac, oldmac-port/make-app.sh: dist/app/Ptyxis.app and
#        dist/app/packages.txt (the packages whose files are in the app)
#     3. here, release/collect-sources.sh (the source tarballs for the
#        Release, release/sources-manifest.txt) and
#        oldmac-port/make-licenses.sh (dist/Licenses)
#     4. on the Mac, oldmac-port/make-dmg.sh with dist/Licenses
#     5. the image comes back to dist/Ptyxis-<version>-<rN>-x86_64-10.11.dmg
#   OLDMAC_HOST  ssh destination of the Mac (required)
#   SKIP_BUILD=1 skip step 1 (stage/ on the Mac is current)
set -eu
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
R=$(cd "$(dirname "$0")" && pwd)
V=$(cat "$R/oldmac-port/VERSION")
N=$(cat "$R/oldmac-port/REVISION")
NAME=Ptyxis-$V-$N-x86_64-10.11.dmg
mkdir -p "$R/dist"

if [ "${SKIP_BUILD:-0}" = 1 ]; then
	"$R/tools/sync-to-mac.sh"
else
	"$R/build-ptyxis.sh"
fi
ssh -o BatchMode=yes "$OLDMAC_HOST" 'cd ~/OldMac-Ptyxis && oldmac-port/make-app.sh dist/app'
scp -q "$OLDMAC_HOST:OldMac-Ptyxis/dist/app/packages.txt" "$R/dist/packages.txt"

"$R/release/collect-sources.sh" "$R/dist/packages.txt"
"$R/oldmac-port/make-licenses.sh" "$R/dist/Licenses"

ssh -o BatchMode=yes "$OLDMAC_HOST" 'rm -rf ~/OldMac-Ptyxis/dist/Licenses'
scp -q -r "$R/dist/Licenses" "$OLDMAC_HOST:OldMac-Ptyxis/dist/Licenses"
ssh -o BatchMode=yes "$OLDMAC_HOST" "cd ~/OldMac-Ptyxis && oldmac-port/make-dmg.sh dist/app/Ptyxis.app dist/Licenses dist/$NAME"
scp -q "$OLDMAC_HOST:OldMac-Ptyxis/dist/$NAME" "$R/dist/$NAME"
echo "done: dist/$NAME ($(du -h "$R/dist/$NAME" | cut -f1))"
