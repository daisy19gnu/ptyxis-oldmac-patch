#!/bin/sh
# check-deps.sh <.app or directory> - every Mach-O may depend only on
#   @rpath/, @loader_path/, @executable_path/ (resolved inside the given
#   path), and /usr/lib/ or /System/ files that exist on this system.
#   Anything else (/usr/local, /opt, a build directory) is a FAIL: the
#   copied app would pick up, or miss, libraries of the machine it runs on.
# Every Mach-O executable in the path counts as a program that may load
# the libraries: for a library, @rpath is also looked up through the
# programs' run paths, and @executable_path may be any program's folder,
# as dyld does for the program that loads it.  (Ptyxis.app has its
# programs in Contents/Resources/bin and libexec, not only Contents/MacOS.)
#   ALLOW_ABSOLUTE=1  also accept other absolute paths that exist (used
#                     before the libraries are bundled)
# Run on the 10.11 Mac (otool).  Exit 0 / 1 / 3 (nothing to check).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
P=${1:?usage: check-deps.sh <.app or directory>}
P=${P%/}
[ -e "$P" ] || precond "no such path: $P"
W=$(mktemp -d /tmp/check-deps.XXXXXX)
trap 'rm -rf "$W"' EXIT
find "$P" -type f | while IFS= read -r f; do
	t=$(file -b "$f")
	case "$t" in *Mach-O*) printf '%s\n' "$f" ;; esac
	case "$t" in *Mach-O*executable*) printf '%s\n' "$f" >> "$W/exes" ;; esac
done > "$W/machos"
touch "$W/exes"
[ -s "$W/machos" ] || precond "no Mach-O file in $P"
rpaths () {  # rpaths <file>: LC_RPATH entries
	otool -l "$1" | awk '$1 == "cmd" && $2 == "LC_RPATH" { want = 1; next } want && $1 == "path" { print $2; want = 0 }'
}
# The programs' folders, and their run paths
: > "$W/exe-rpaths"
while IFS= read -r e; do
	d=$(dirname "$e")
	rpaths "$e" | sed "s|^@executable_path|$d|; s|^@loader_path|$d|" >> "$W/exe-rpaths"
done < "$W/exes"
while IFS= read -r f; do
	dir=$(dirname "$f")
	# @executable_path: the file's own folder if it is a program, else any
	# program's folder (or its own folder when there is no program)
	if grep -qxF "$f" "$W/exes"; then
		echo "$dir" > "$W/exedirs"
	elif [ -s "$W/exes" ]; then
		sed 's|/[^/]*$||' "$W/exes" | sort -u > "$W/exedirs"
	else
		echo "$dir" > "$W/exedirs"
	fi
	id=$(otool -D "$f" | sed -n '2p')
	rpaths "$f" > "$W/own"
	: > "$W/rp"
	while IFS= read -r x; do
		sed "s|^@loader_path|$dir|; s|^@executable_path|$x|" "$W/own" >> "$W/rp"
	done < "$W/exedirs"
	cat "$W/exe-rpaths" >> "$W/rp"
	otool -L "$f" | sed -n '2,$p' | sed 's/ (compatibility version.*//; s/^[[:space:]]*//' | while IFS= read -r dep; do
		[ "$dep" = "$id" ] && continue
		case "$dep" in
		@rpath/*)
			rest=${dep#@rpath/}; ok=0
			while IFS= read -r r; do [ -e "$r/$rest" ] && { ok=1; break; }; done < "$W/rp"
			[ $ok -eq 1 ] || echo "$f: $dep (not found through the run paths)" ;;
		@loader_path/*) [ -e "$dir/${dep#@loader_path/}" ] || echo "$f: $dep (missing)" ;;
		@executable_path/*)
			rest=${dep#@executable_path/}; ok=0
			while IFS= read -r x; do [ -e "$x/$rest" ] && { ok=1; break; }; done < "$W/exedirs"
			[ $ok -eq 1 ] || echo "$f: $dep (missing)" ;;
		/usr/lib/*|/System/*) [ -e "$dep" ] || echo "$f: $dep (not on this system)" ;;
		*)
			if [ "${ALLOW_ABSOLUTE:-0}" = 1 ] && [ -e "$dep" ]; then :; else echo "$f: $dep (outside the app)"; fi ;;
		esac
	done
done < "$W/machos" > "$W/bad"
n=$(wc -l < "$W/machos" | tr -d ' ')
if [ -s "$W/bad" ]; then
	sed 's/^/  /' "$W/bad"
	fail "dependencies outside the allowed places ($(wc -l < "$W/bad" | tr -d ' ') of the links of $n Mach-O files)"
else
	pass "all dependencies of $n Mach-O files are inside $P or in the system"
fi
finish
