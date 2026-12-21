#!/bin/sh
# on-mac.sh <command...> - sync the tree to the 10.11 Mac, then run the
# command there in ~/OldMac-Ptyxis.  The exit code is the command's.
#   OLDMAC_HOST  ssh destination of the Mac (required)
R=$(cd "$(dirname "$0")/.." && pwd)
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
"$R/tools/sync-to-mac.sh" || exit 3
q=''
for a in "$@"; do q="$q '$(printf '%s' "$a" | sed "s/'/'\\\\''/g")'"; done
ssh -o BatchMode=yes "$OLDMAC_HOST" "cd ~/OldMac-Ptyxis &&$q"
