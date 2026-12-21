#!/bin/sh
# check-weak.sh <.app or directory> - every weak reference of every Mach-O
#   must resolve on this OS (run it on the 10.11 Mac).  A function that is
#   newer than 10.11 becomes a weak reference when built with SDK 10.12;
#   calling it on 10.11 calls NULL.  Uses oldmac/scripts/weakcheck.py.
# Exception: oldmac_compat refers to the real 10.12 functions weakly on
# purpose and tests them for NULL.  Those functions are accepted only in a
# Mach-O that contains oldmac_compat (it defines _oldmac_* symbols).
#   OLDMAC_PYTHON  python3 to run weakcheck.py (default: the one built by
#                  oldmac-build, ~/oldmac-build/prefix/bin/python3)
# Exit 0 / 1 / 3 (cannot check).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
P=${1:?usage: check-weak.sh <.app or directory>}
PY=${OLDMAC_PYTHON:-$HOME/oldmac-build/prefix/bin/python3}
[ -x "$PY" ] || precond "no python3 at $PY"
[ -e "$P" ] || precond "no such path: $P"
GUARDED='_clock_gettime_nsec_np _mach_continuous_time _getentropy _os_unfair_lock_lock _os_unfair_lock_trylock _os_unfair_lock_unlock _os_unfair_lock_lock_with_options'
out=$("$PY" "$T/../oldmac/scripts/weakcheck.py" "$P" 2>&1)
rc=$?
[ $rc -eq 2 ] && { printf '%s\n' "$out"; precond "weakcheck could not check $P"; }
printf '%s\n' "$out" | grep -q 'weakcheck: Mach-O 0 ' && precond "no Mach-O file in $P"
bad=0
printf '%s\n' "$out" | grep '^MISSING: ' > /tmp/check-weak.$$ || true
while IFS= read -r line; do
	sym=$(printf '%s\n' "$line" | sed 's/^MISSING: \([^ ]*\) .*/\1/')
	case "$line" in
	*": この OS に無い")
		f=$(printf '%s\n' "$line" | sed 's/^MISSING: [^ ]* (from [^)]*) in //; s/: この OS に無い$//')
		case " $GUARDED " in
		*" $sym "*)
			if nm "$f" 2>/dev/null | grep -q ' _oldmac_'; then
				echo "  accepted: $sym in $f (guarded by oldmac_compat)"; continue
			fi ;;
		esac ;;
	esac
	echo "  $line"; bad=$((bad + 1))
done < /tmp/check-weak.$$
rm -f /tmp/check-weak.$$
printf '%s\n' "$out" | tail -1 | sed 's/^/  /'
[ $bad -eq 0 ] && pass "all weak references resolve on $(sw_vers -productVersion) or are guarded by oldmac_compat" || fail "$bad weak reference(s) do not resolve on $(sw_vers -productVersion)"
finish
