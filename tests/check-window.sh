#!/bin/sh
# check-window.sh <.app> [seconds] - the app opens a window that is not a
#   single colour (oldmac/tests/gate-window.sh, run in the GUI session).
#   The screenshot is kept in oldmac/tests/out/<app>.png.
# Exit 0 / 1 / 3 (the GUI session cannot be used, e.g. the screen is locked).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
APP=${1:?usage: check-window.sh <.app> [seconds]}
[ -d "$APP" ] || precond "no such app: $APP"
G=$T/../oldmac/tests
[ -d "$G/gate-window/gatehelper.app" ] || make -s -C "$G/gate-window" gatehelper.app > /dev/null || precond "cannot build gatehelper"
"$G/gate-window.sh" "$APP" "${2:-5}"
rc=$?
case $rc in
0) pass "a window with content: $(basename "$APP")" ;;
3) precond "the GUI session cannot be used" ;;
10) fail "the app was not running when checked (rc=10)" ;;
11) fail "the app has no window (rc=11)" ;;
12) fail "the window is a single colour (rc=12)" ;;
*) fail "gate-window returned $rc" ;;
esac
finish
