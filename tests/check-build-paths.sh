#!/bin/sh
# check-build-paths.sh <dir> - no file below <dir> (text or binary) holds a
# path into a home folder of the build machines: /Users/<name>/ (except the
# Shared folder) or /home/<name>/.  Such paths carry the builder's account
# name, and a library that looks there at run time would load files from
# whoever has that account name on the user's Mac.
# Runs on Linux and on the 10.11 Mac (perl).
# Exit: 0 = none, 1 = found (files and counts are printed), 3 = nothing to read.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
D=${1:?usage: check-build-paths.sh <dir>}
[ -d "$D" ] || precond "not a folder: $D"
n=$(find "$D" -type f | wc -l | tr -d ' ')
[ "$n" -gt 0 ] || precond "no files in $D"
found=$(find "$D" -type f -print0 | perl -0 -ne '
	chomp; my $f = $_;
	open(my $h, "<:raw", $f) or next;
	local $/; my $b = <$h>; close $h;
	my $c = () = $b =~ m{/(?:Users/(?!Shared/)[A-Za-z0-9_][A-Za-z0-9_.-]*|home/[A-Za-z0-9_][A-Za-z0-9_.-]*)/}g;
	print "$c $f\n" if $c;
')
if [ -n "$found" ]; then
	printf '%s\n' "$found"
	fail "home folder paths in $(printf '%s\n' "$found" | wc -l | tr -d ' ') of $n file(s)"
else
	pass "no home folder path in $n file(s) below $D"
fi
finish
