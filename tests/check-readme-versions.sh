#!/bin/sh
# check-readme-versions.sh [README.md] [packages.txt] - the table of bundled
#   packages in the README names the same packages and versions as the
#   last build: packages.txt (default dist/packages.txt), written by
#   build-dmg.sh from what make-app.sh put in the app.  The table is the
#   rows after the line "<!-- packages.txt -->" up to the next blank line,
#   "| name | version | ..." (the header and the |---| line are skipped).
#   Run it after build-dmg.sh; update the table when it FAILs.
# Exit 0 / 1 / 3 (no README, no packages.txt, or no table).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
R=$T/..
README=${1:-$R/README.md}
LIST=${2:-$R/dist/packages.txt}
[ -f "$README" ] || precond "no $README"
[ -f "$LIST" ] || precond "no $LIST (build-dmg.sh writes it)"
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
awk '/<!-- packages.txt -->/ { on = 1; next } on && /^[[:space:]]*$/ { exit } on' "$README" \
	| awk -F'|' 'NF >= 3 { n = $2; v = $3; gsub(/[ `*]/, "", n); gsub(/[ `*]/, "", v);
		if (n != "" && v != "" && n !~ /^-+$/ && n != "パッケージ") print n "-" v }' \
	| sort -u > "$W/readme"
[ -s "$W/readme" ] || precond "no package table after <!-- packages.txt --> in $README"
sort -u "$LIST" > "$W/built"
if cmp -s "$W/readme" "$W/built"; then
	pass "the README's table names the $(wc -l < "$W/built" | tr -d ' ') packages of the last build"
else
	fail "the README's table differs from $LIST: only in the README [$(comm -23 "$W/readme" "$W/built" | tr '\n' ' ')] only in the build [$(comm -13 "$W/readme" "$W/built" | tr '\n' ' ')]"
fi
finish
