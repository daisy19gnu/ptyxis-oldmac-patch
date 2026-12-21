#!/bin/sh
# test_runtime_checks.sh - run on the 10.11 Mac with a logged-in, unlocked
# GUI session.  Checks that check-window, check-session and check-vte-cross
# tell broken samples apart.  Exit 0 when every expectation holds, 3 when
# the GUI session cannot be used.
T=$(cd "$(dirname "$0")" && pwd)
G=$T/../oldmac/tests/gate-window
W=$(mktemp -d /tmp/runtime-checks.XXXXXX)
trap 'rm -rf "$W"' EXIT
fails=0
expect () {  # expect <rc> <description> <command...>
	want=$1; what=$2; shift 2
	"$@" > "$W/out" 2>&1
	rc=$?
	[ "$rc" -eq 3 ] && [ "$want" -ne 3 ] && { cat "$W/out"; echo "PRECONDITION $what"; exit 3; }
	if [ "$rc" -eq "$want" ]; then echo "PASS $what"; else echo "FAIL $what (rc=$rc, want $want)"; sed 's/^/    /' "$W/out"; fails=1; fi
}
make -s -C "$G" all > /dev/null || { echo "could not build the gate-window samples"; exit 3; }
expect 0 "check-window: a window with text" "$T/check-window.sh" "$G/fixtures/text-window.app"
expect 1 "check-window: an app with no window" "$T/check-window.sh" "$G/fixtures/nowindow.app"
expect 1 "check-window: an app that exits at once" "$T/check-window.sh" "$G/fixtures/quick-exit.app"
"$T/fixtures/make-quit-app.sh" "$W/Quit.app" || { echo "could not build the quitting app"; exit 3; }
expect 1 "check-session: an app that exits at once" "$T/check-session.sh" "$W/Quit.app"
mkdir "$W/novte"
expect 3 "check-vte-cross: no VTE" "$T/check-vte-cross.sh" "$W/novte"
exit $fails
