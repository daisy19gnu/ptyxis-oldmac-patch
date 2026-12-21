#!/bin/sh
# sync-to-mac.sh - copy this working tree to the 10.11 Mac (~/OldMac-Ptyxis).
# Build results on the Mac (pkgs/, prefix/, build/, stage/, dist/, src/) are
# excluded, so they are neither sent nor deleted.  Hidden entries at the top
# (git's data, local work notes) are not sent.
#   OLDMAC_HOST  ssh destination of the Mac (required)
set -eu
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
R=$(cd "$(dirname "$0")/.." && pwd)
rsync -a --delete \
	--exclude '/.*' --exclude /pkgs --exclude /prefix \
	--exclude /build --exclude /stage --exclude /dist --exclude /src --exclude /cross/out --exclude /cross/sysroot \
	--exclude /tests/out --exclude /oldmac/.cache --exclude /oldmac/src --exclude /oldmac/build \
	--exclude /oldmac/pkgs --exclude /oldmac/prefix --exclude /oldmac/sysroot --exclude /oldmac/toolbin \
	--exclude /oldmac/logs --exclude /oldmac/tests/out --exclude '/oldmac/tests/gate-window/*.app' \
	--exclude '/oldmac/tests/gate-window/fixtures/*.app' \
	"$R/" "$OLDMAC_HOST:OldMac-Ptyxis/"
