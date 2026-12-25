#!/bin/sh
# test_window_judge.sh - run on the 10.11 Mac (no GUI session needed).
# Gives pictures of windows to gatehelper's judgment, at 1 and 2 pixels per
# point: the window's own buttons and the line under the header bar are not
# content, anything else is.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
need_gatehelper
W=$(mktemp -d /tmp/window-judge.XXXXXX)
trap 'rm -rf "$W"' EXIT
cc -Wall -o "$W/window-png" "$T/../oldmac/tests/gate-window/fixtures/window-png.c" \
	-framework ApplicationServices -framework ImageIO || precond "window-png does not build"
for s in 1 2; do
	for k in empty:12 buttons:12 grey:12 line:12 low:0 thick:0 mark:0 two:0; do
		kind=${k%:*}; want=${k#*:}
		"$W/window-png" "$W/w.png" $s $kind || precond "no picture ($kind)"
		"$HELPER/Contents/MacOS/gatehelper" --judge "$W/w.png" $s > "$W/out" 2>&1; rc=$?
		[ $rc = $want ] && pass "$kind at ${s}x (rc=$rc)" || fail "$kind at ${s}x: rc=$rc, want $want"
	done
done
finish
