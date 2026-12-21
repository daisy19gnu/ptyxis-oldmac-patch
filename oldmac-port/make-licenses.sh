#!/bin/bash
# make-licenses.sh <out directory> - run on the Linux host after
#   release/collect-sources.sh.  Makes the Licenses folder of the .dmg:
#     packages.tsv        one line per package in release/sources-manifest.txt:
#                         name-version, license, license files, patches,
#                         URL, SHA-256
#     <name-version>/...  the license files, as they are in the tarball
#     README.txt          what the folder holds (Japanese and English)
#   The license is the one the package states: the "license" field of its
#   meson.build, or else oldmac-port/licenses.tsv (read from the license
#   files; the date it was read is there).  The patches are the ones this
#   repository applies to the package.
# Exit 0, 1 (a package has no license files or no stated license).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:?usage: make-licenses.sh <out directory>}
MAN=$R/release/sources-manifest.txt
SRC=$R/release/sources
[ -f "$MAN" ] || { echo "no $MAN (release/collect-sources.sh)" >&2; exit 1; }
rm -rf "$OUT"
mkdir -p "$OUT"
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
# License files: every file at any depth whose name starts with COPYING,
# LICENSE, LICENCE, COPYRIGHT or NOTICE, in any case, plus README.ijg and
# the files of a top LICENSES/ folder (REUSE; GLib's COPYING is a link into
# it).  Code built into a library keeps its license next to it (GnuTLS's
# lib/inih, GTK's gtk/roaring, HarfBuzz's src/ms-use, libintl's
# gettext-runtime/intl/COPYING.LIB), so the top of the tarball is not enough.
LIC_RE='^[^/]+/(([^/]+/)*((copying|license|licence|copyright|notice)[^/]*|readme\.ijg)|licenses/[^/]+)$'

patches_of () {  # patches_of <name-version>: the patch files applied to it
	local nv=$1 d
	case $nv in
	ptyxis-*) ls "$R/oldmac-port/patches" | grep '^patch-' ;;
	llvm-project-*) ls "$R/cross/patches/libcxx" 2>/dev/null ;;
	*) for d in "$R/oldmac/patches/$nv"; do [ -d "$d" ] && ls "$d"; done ;;
	esac
}

printf '# name-version\tlicense\tlicense files\tpatches\tURL\tSHA-256\n' > "$OUT/packages.tsv"
bad=0
for nv in $(grep -v '^#' "$MAN" | cut -f1 | sort -u); do
	line=$(grep -v '^#' "$MAN" | awk -F'\t' -v n="$nv" '$1 == n && $2 !~ /\.overlay\.zip$/' | head -1)
	file=$(cut -f2 <<<"$line"); sum=$(cut -f3 <<<"$line"); url=$(cut -f4 <<<"$line")
	tb=$SRC/$file
	members=$(tar -tf "$tb" | grep -i -E "$LIC_RE" | grep -v '/$' || true)
	[ -n "$members" ] || { echo "$nv: no license file in $file" >&2; bad=1; continue; }
	mkdir -p "$W/x" "$OUT/$nv"
	tar -xf "$tb" -C "$W/x" $members
	for m in $members; do
		mkdir -p "$OUT/$nv/$(dirname "${m#*/}")"
		# a link (GLib's COPYING) is copied as the file it names
		cp -L "$W/x/$m" "$OUT/$nv/${m#*/}"
	done
	rm -rf "$W/x"
	# The license the package states
	lic=""
	top=$(tar -tf "$tb" | head -1 | cut -d/ -f1)
	if tar -xOf "$tb" "$top/meson.build" > "$W/meson.build" 2>/dev/null; then
		lic=$(python3 -I - "$W/meson.build" <<'EOF'
import re, sys
s = open(sys.argv[1], encoding='utf-8', errors='replace').read()
m = re.search(r"project\s*\((.*?)\n\)", s, re.S)
if m:
    l = re.search(r"license\s*:\s*(\[[^\]]*\]|'[^']*')", m.group(1))
    if l:
        print(' AND '.join(re.findall(r"'([^']*)'", l.group(1))))
EOF
)
	fi
	if [ -z "$lic" ]; then
		lic=$(awk -F'\t' -v n="${nv%-*}" '!/^#/ && $1 == n { print $2 }' "$R/oldmac-port/licenses.tsv")
	fi
	[ -n "$lic" ] || { echo "$nv: no license in meson.build and none in oldmac-port/licenses.tsv" >&2; bad=1; }
	files=$(cd "$OUT/$nv" && find . -type f | sed 's|^\./||' | sort | paste -sd, -)
	pat=$(patches_of "$nv" | paste -sd, -)
	printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$nv" "${lic:--}" "$files" "${pat:--}" "$url" "$sum" >> "$OUT/packages.tsv"
done
cat > "$OUT/README.txt" <<'EOF'
同梱しているライブラリのライセンス
==================================

Ptyxis.app には、Ptyxis と、それが使うライブラリが入っています。
packages.tsv に、各パッケージの名前と版、ライセンス、ライセンスの
ファイル、このビルドで当てたパッチ、ソースの入手先 (URL) と SHA-256 を
書いています。各フォルダには、そのパッケージのソースに含まれる
ライセンスのファイルをそのまま入れています。

ソースの tarball は、この .dmg と同じ GitHub の Release に添付しています。
パッチとビルドの手順は、同じ Release のリポジトリのソース (Source code)
にあります。


Licenses of the bundled libraries
=================================

Ptyxis.app contains Ptyxis and the libraries it uses. packages.tsv lists
for each package its name and version, its license, its license files,
the patches applied in this build, and where its source comes from (URL)
with its SHA-256. Each folder holds the license files from the package's
source, unchanged.

The source tarballs are attached to the same GitHub Release as this .dmg.
The patches and the build scripts are in the repository's source (Source
code) of the same Release.
EOF
[ $bad = 0 ] || exit 1
echo "licenses: $(grep -vc '^#' "$OUT/packages.tsv") packages in $OUT"
