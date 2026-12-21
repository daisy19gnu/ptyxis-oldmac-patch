#!/bin/sh
# check-private.sh [path...] - list lines that would put private details into
# the public repository: names of our machines, IPv4 addresses, personal home
# paths and mail addresses.  Default path: the repository.
# The machine names are not in the repository: they are read from
# $PRIVATE_HOSTS_FILE (default ~/.config/ptyxis-oldmac/private-hosts), one
# name per line; empty lines and lines starting with # are ignored.  Without
# that list the check cannot measure and exits 3.
# This file and test_check_private.sh hold the other patterns and are skipped.
# In a git work tree, files git ignores are skipped (they are not published).
# Exit: 0 = nothing found, 1 = found (lines are printed), 3 = no list.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
[ $# -gt 0 ] || set -- "$T/.."
HF=${PRIVATE_HOSTS_FILE:-$HOME/.config/ptyxis-oldmac/private-hosts}
[ -r "$HF" ] || precond "list of machine names not found: $HF"
HOSTS=$(grep -v -E '^[[:space:]]*(#|$)' "$HF" | tr -d ' \t' | sed 's/[.]/\\./g' | paste -s -d'|' -)
[ -n "$HOSTS" ] || precond "no machine names in $HF"
PAT="(^|[^A-Za-z0-9_])($HOSTS)([^A-Za-z0-9_]|$)"
PAT="$PAT|(^|[^0-9.])([0-9]{1,3}\.){3}[0-9]{1,3}([^0-9.]|$)"
PAT="$PAT|/(Users|home)/[A-Za-z0-9_][A-Za-z0-9_.-]*"
PAT="$PAT|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"
# A directory inside a git work tree is checked as git would publish it:
# tracked files and new files, not the files git ignores (build output,
# copies of system headers).  Elsewhere, and for files named directly,
# everything is read.
scan () {
	if [ -d "$1" ] && git -C "$1" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
		(cd "$1" && git ls-files -co --exclude-standard -z -- . \
			| grep -z -v -E '(^|/)(check-private\.sh|test_check_private\.sh)$' \
			| xargs -0 -r grep -H -n -I -E "$PAT" -- 2>/dev/null) | sed "s|^|${1%/}/|"
	else
		grep -r -n -I -E "$PAT" --exclude-dir=.git --exclude=check-private.sh --exclude=test_check_private.sh "$1" 2>/dev/null
	fi
}
found=$(for a in "$@"; do scan "$a"; done)
# Author lines of upstream patches (From:, Signed-off-by: ...) credit their
# authors and must stay.  Only lines of *.patch files are dropped here.
ATTR='^[^:]*\.patch:[0-9]+:(From|Signed-off-by|Reviewed-by|Acked-by|Tested-by|Reported-by|Co-developed-by): '
found=$(printf '%s\n' "$found" | grep -v -E "$ATTR" | grep -v '^$')
if [ -n "$found" ]; then
	printf '%s\n' "$found"
	fail "private details found ($(printf '%s\n' "$found" | wc -l | tr -d ' ') line(s))"
else
	pass "no private details in $*"
fi
finish
