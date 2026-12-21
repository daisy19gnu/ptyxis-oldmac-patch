#!/bin/sh
# list-packages.sh <Contents/Resources> <intl-shim libintl.8.dylib> <Ptyxis version> <prefix>...
#   Prints, sorted, the packages whose files are in the app: for each
#   library in Resources/lib and each gdk-pixbuf loader, the
#   pkgs/<name-version> its file in the first prefix that has it links to;
#   libintl.8.dylib as the intl-shim package; the Adwaita icon theme (from
#   the first prefix); and ptyxis-<version>.  make-app.sh writes this to
#   packages.txt, which collect-sources.sh and make-licenses.sh read.
# Exit 0, 1 (a library is in no prefix, or its prefix file is not a link
#   into a pkgs/ folder: nothing is printed then, so that no short list is
#   written), 64 (usage).
set -u
RES=${1:-}; SHIM=${2:-}; V=${3:-}
[ $# -ge 4 ] && [ -d "$RES" ] && [ -f "$SHIM" ] && [ -n "$V" ] || {
	echo "usage: list-packages.sh <Contents/Resources> <libintl.8.dylib of intl-shim> <version> <prefix>..." >&2; exit 64; }
shift 3
PIXBUF=lib/gdk-pixbuf-2.0/2.10.0
W=$(mktemp)
trap 'rm -f "$W"' EXIT

origin () {  # origin <file in a prefix>: the pkgs/<name-version> it links to
	python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1" | sed -n 's|.*/pkgs/\([^/]*\)/.*|\1|p'
}
# the pkgs/<name-version> folder that holds the shim
shim=$(basename "$(dirname "$(dirname "$SHIM")")")
bad=0
for f in "$RES"/lib/*.dylib "$RES/$PIXBUF"/loaders/*.so; do
	[ -f "$f" ] && [ ! -L "$f" ] || continue
	b=$(basename "$f")
	if [ "$b" = libintl.8.dylib ]; then
		echo "$shim" >> "$W"
		continue
	fi
	found=""
	for pre in "$@"; do
		for c in "$pre/lib/$b" "$pre/$PIXBUF/loaders/$b"; do
			[ -e "$c" ] && { found=$c; break 2; }
		done
	done
	if [ -z "$found" ]; then
		echo "cannot tell the package of $b: it is in no prefix" >&2; bad=1; continue
	fi
	o=$(origin "$found")
	if [ -z "$o" ]; then
		echo "cannot tell the package of $b: $found is not a link into a pkgs/ folder" >&2; bad=1; continue
	fi
	echo "$o" >> "$W"
done
o=$(origin "$1/share/icons/Adwaita/index.theme")
[ -n "$o" ] || { echo "cannot tell the package of the Adwaita icon theme in $1" >&2; bad=1; }
echo "$o" >> "$W"
echo "ptyxis-$V" >> "$W"
[ $bad = 0 ] || exit 1
grep -v '^$' "$W" | sort -u
