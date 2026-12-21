#!/bin/sh
# check-icons.sh <.app> <Ptyxis source directory> - every symbolic icon
#   that Ptyxis names in its source (src/*.ui, src/*.c, the "...-symbolic"
#   names) is found by GTK with the app's Contents/Resources/share first in
#   XDG_DATA_DIRS, as the launcher sets it.  Icons built into GTK,
#   libadwaita and Ptyxis count.  Also the application icons the app has in
#   share/icons/hicolor/scalable/apps (the About window shows Ptyxis's).
#   A missing icon shows as a page with a warning sign in the window.
# Run on the 10.11 Mac in the GUI session.  Exit 0 / 1 / 3.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
APP=${1:?usage: check-icons.sh <.app> <Ptyxis source directory>}
SRC=${2:?usage: check-icons.sh <.app> <Ptyxis source directory>}
APP=$(cd "$APP" 2>/dev/null && pwd) || precond "no such app: $1"
[ -d "$SRC/src" ] || precond "no src/ in $SRC"
W=$(mktemp -d /tmp/check-icons.XXXXXX)
trap 'rm -rf "$W"' EXIT
# The names, and Ptyxis's own icons (compiled into the program as resources)
grep -rhoE '[a-z0-9-]+-symbolic' "$SRC/src" --include='*.ui' --include='*.c' --include='*.blp' | sort -u > "$W/names"
[ -s "$W/names" ] || precond "no icon names found in $SRC/src"
"$T/fixtures/make-harness-app.sh" "$T/icon-harness.c" "$W/IconHarness.app" libadwaita-1 > "$W/build.log" 2>&1 || { cat "$W/build.log"; precond "the harness does not build"; }
# Ptyxis's own icons are resources of the program, not files; count them
# as found when the source has them
find "$SRC" -name '*-symbolic.svg' | sed 's|.*/||; s|\.svg$||' | sort -u > "$W/own"
comm -23 "$W/names" "$W/own" > "$W/ask"
ls "$APP/Contents/Resources/share/icons/hicolor/scalable/apps/" 2>/dev/null | sed -n 's/\.svg$//p' >> "$W/ask"
open -W -n "$W/IconHarness.app" --args "$W/result" "$W/ask" "$APP/Contents/Resources/share" || precond "open failed"
r=$(cat "$W/result" 2>/dev/null)
case "$r" in
rc=0*) pass "the $(wc -l < "$W/names" | tr -d ' ') symbolic icon names of Ptyxis and the app icons are found (${r#rc=0 } asked; $(wc -l < "$W/own" | tr -d ' ') are built into Ptyxis)" ;;
"") fail "the harness wrote no result" ;;
*) fail "${r#rc=1 }" ;;
esac
finish
