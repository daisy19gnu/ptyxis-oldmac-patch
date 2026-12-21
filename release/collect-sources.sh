#!/bin/bash
# collect-sources.sh <packages.txt> - run on the Linux host.  Gathers the
#   source tarball of every package in the app, to attach to the Release:
#     release/sources/<name-version>.<ext>   (git-ignored)
#     release/sources-manifest.txt           name-version, file, SHA-256, URL
#   <packages.txt> is written by oldmac-port/make-app.sh (the packages whose
#   files are in the app).  oldmac-port/static-parts.tsv adds what is linked
#   statically inside them (ministream, libc++ of LLVM, GNU libintl).
#   Each tarball comes from a download cache and is checked against the
#   SHA-256 in sources.tsv or oldmac/sources.tsv:
#     oldmac/.cache, cross/.cache, and OLDMAC_BASE_CACHE (default
#     ~/oldmac-build/.cache, read only)
#   The patches, recipes and this repository's own code (oldmac_compat,
#   intl-shim) are in the source archive of the tagged repository, which
#   GitHub attaches to every Release.
# Exit 0, 1 (a tarball is missing or does not match), 64 (usage).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
LIST=${1:?usage: collect-sources.sh <packages.txt>}
[ -f "$LIST" ] || { echo "no such file: $LIST" >&2; exit 64; }
OUT=$R/release/sources
MAN=$R/release/sources-manifest.txt
CACHES="$R/oldmac/.cache $R/cross/.cache ${OLDMAC_BASE_CACHE:-$HOME/oldmac-build/.cache}"
ROWS=$(mktemp)
trap 'rm -f "$ROWS"' EXIT
grep -h -v '^#' "$R/sources.tsv" "$R/oldmac/sources.tsv" > "$ROWS"

# name-version -> the rows of its sources (the tarball and a wrap overlay)
rows_of () { awk -F'\t' -v n="$1" '$1 == n || $1 == n ".overlay"' "$ROWS"; }
# name -> the one name-version in the sources lists with that name
nv_of_name () {
	local m
	m=$(cut -f1 "$ROWS" | grep -v '\.overlay$' | grep -E "^$1-[^-]+$" | sort -u)
	[ "$(printf '%s\n' "$m" | grep -c .)" = 1 ] || { echo "not one source named $1: [$m]" >&2; return 1; }
	echo "$m"
}

want=$(mktemp)
trap 'rm -f "$ROWS" "$want"' EXIT
while IFS= read -r nv; do
	[ -n "$nv" ] || continue
	[ -n "$(rows_of "$nv")" ] && echo "$nv" >> "$want"
	name=${nv%-*}
	for part in $(awk -F'\t' -v n="$name" '!/^#/ && $1 == n { print $2 }' "$R/oldmac-port/static-parts.tsv"); do
		nv_of_name "$part" >> "$want"
	done
	[ -n "$(rows_of "$nv")" ] || [ -n "$(awk -F'\t' -v n="$name" '!/^#/ && $1 == n' "$R/oldmac-port/static-parts.tsv")" ] \
		|| { echo "no source for $nv in sources.tsv or oldmac/sources.tsv" >&2; exit 1; }
done < "$LIST"

mkdir -p "$OUT"
rm -f "$OUT"/*
{
	echo "# The sources of the packages in Ptyxis.app ($(cat "$R/oldmac-port/VERSION")-$(cat "$R/oldmac-port/REVISION")), as attached to the Release."
	echo "# The patches and recipes are in the source archive of the tagged repository."
	printf '# name-version\tfile\tSHA-256\tURL\n'
} > "$MAN"
bad=0
for nv in $(sort -u "$want"); do
	while IFS=$'\t' read -r name url sum _; do
		case $name:$url in
		*.overlay:*) ext=zip ;; *:*.tar.gz|*:*.tgz) ext=tar.gz ;; *:*.tar.xz) ext=tar.xz ;;
		*:*.tar.bz2) ext=tar.bz2 ;; *:*.zip) ext=zip ;; *) echo "$name: unknown extension: $url" >&2; bad=1; continue ;;
		esac
		file=$name.$ext
		src=""
		for c in $CACHES; do
			for f in "$c/$file" "$c/$(basename "$url")"; do
				[ -f "$f" ] && { src=$f; break 2; }
			done
		done
		[ -n "$src" ] || { echo "$file: not in $CACHES" >&2; bad=1; continue; }
		got=$(sha256sum "$src" | cut -d' ' -f1)
		[ "$got" = "$sum" ] || { echo "$file: SHA-256 $got, the list says $sum" >&2; bad=1; continue; }
		cp "$src" "$OUT/$file"
		printf '%s\t%s\t%s\t%s\n' "$nv" "$file" "$sum" "$url" >> "$MAN"
	done < <(rows_of "$nv")
done
[ $bad = 0 ] || exit 1
echo "sources: $(grep -vc '^#' "$MAN") files of $(grep -v '^#' "$MAN" | cut -f1 | sort -u | wc -l) packages in $OUT ($(du -sh "$OUT" | cut -f1))"
