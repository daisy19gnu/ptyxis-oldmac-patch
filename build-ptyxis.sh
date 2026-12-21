#!/bin/sh
# build-ptyxis.sh - run on the Linux host.  Copies this tree to the 10.11 Mac
#   and builds Ptyxis there (oldmac-port/build-on-mac.sh) into
#   ~/OldMac-Ptyxis/stage.  The version is read from oldmac-port/VERSION; its
#   source must be listed in sources.tsv.
#   OLDMAC_HOST  ssh destination of the Mac (required)
set -eu
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
R=$(cd "$(dirname "$0")" && pwd)
V=$(cat "$R/oldmac-port/VERSION")
"$R/tools/sync-to-mac.sh"
OLDMAC_SOURCES=$R/sources.tsv OLDMAC_REMOTE_DIR=OldMac-Ptyxis/oldmac "$R/oldmac/scripts/fetch.sh" "ptyxis-$V"
ssh -o BatchMode=yes "$OLDMAC_HOST" 'cd ~/OldMac-Ptyxis && oldmac-port/build-on-mac.sh'
