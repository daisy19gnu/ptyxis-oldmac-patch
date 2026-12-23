# lib.sh - shared helpers for the checks.  Source it, then call
#   pass <what>      record a passing item
#   fail <what>      record a failing item
#   precond <what>   cannot measure: print and exit 3 (never a PASS)
#   finish           exit 1 if any item failed, else 0
# Exit codes of every check: 0 = PASS, 1 = FAIL, 3 = precondition error.
_fails=0
pass () { printf 'PASS %s\n' "$*"; }
fail () { printf 'FAIL %s\n' "$*"; _fails=$((_fails + 1)); }
precond () { printf 'PRECONDITION %s\n' "$*"; exit 3; }
finish () { [ "$_fails" -eq 0 ] && exit 0; printf '%s item(s) failed\n' "$_fails"; exit 1; }
# need_gatehelper: set HELPER to gatehelper.app (oldmac/tests/gate-window),
# which judges the picture of a window; built when missing or out of date
need_gatehelper () {
	_g=$T/../oldmac/tests/gate-window
	HELPER=$_g/gatehelper.app
	[ "$HELPER/Contents/MacOS/gatehelper" -nt "$_g/gatehelper.c" ] || make -s -C "$_g" -B gatehelper.app > /dev/null \
		|| precond "cannot build gatehelper"
}
