#!/bin/sh
# check-dmg.sh <.dmg> [sources-manifest.txt] - check the image:
#   - it mounts and holds Ptyxis.app, a link to /Applications, Read Me.txt;
#     the app's LSMinimumSystemVersion is 10.11
#   - with a manifest (release/sources-manifest.txt, the sources attached to
#     the Release): the packages in the image's license list
#     (Licenses/packages.tsv) are the same as those in the manifest
#   - no file in the image holds a path into a home folder of the build
#     machines (tests/check-build-paths.sh)
#   - the app runs from the mounted image (read-only) and from a copy in
#     ~/アプリ/My Apps/ (a path with non-ASCII characters and a space):
#     tests/check-session.sh on each, without ALLOW_ABSOLUTE, so every
#     library must come from the app or the system
#   CHECK_DMG_STATIC=1  only the contents (for the sample images of
#                       tests/test_static_checks.sh, whose app cannot run)
# Run on the Mac in the GUI session (hdiutil, open).
# Exit 0 / 1 / 3 (no image, it cannot be mounted, or Ptyxis is running).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
DMG=${1:?usage: check-dmg.sh <.dmg> [sources-manifest.txt]}
MANIFEST=${2:-}
[ -f "$DMG" ] || precond "no such image: $DMG"
[ -z "$MANIFEST" ] || [ -f "$MANIFEST" ] || precond "no such manifest: $MANIFEST"
W=$(mktemp -d /tmp/check-dmg.XXXXXX)
M=$W/mnt
APPS="$HOME/アプリ/My Apps"
COPYDIR=""
made_apps=0
cleanup () {
	[ -n "$COPYDIR" ] && rm -rf "$COPYDIR"
	[ "$made_apps" = 1 ] && rmdir "$APPS" "$HOME/アプリ" 2>/dev/null
	# macOS can hold a new volume for a while, and detach then fails.  rmdir
	# refuses a folder with a volume on it, so rm never runs over the image.
	n=0
	until rmdir "$M" 2>/dev/null || [ ! -d "$M" ]; do
		if [ $n -ge 7 ]; then
			echo "NOTE the image is still mounted; detach it with: hdiutil detach -force $M"
			return
		fi
		[ $n -gt 0 ] && sleep 1
		# (the volume is read-only: -force loses nothing)
		if [ $n -lt 5 ]; then hdiutil detach -quiet "$M" 2>/dev/null
		else hdiutil detach -quiet -force "$M" 2>/dev/null; fi
		n=$((n + 1))
	done
	rm -rf "$W"
}
trap cleanup EXIT
mkdir "$M"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$M" "$DMG" || precond "cannot mount $DMG"
[ -d "$M/Ptyxis.app" ] && pass "Ptyxis.app is in the image" || fail "no Ptyxis.app in the image"
[ -L "$M/Applications" ] && [ "$(readlink "$M/Applications")" = /Applications ] && pass "link to /Applications" || fail "no link to /Applications"
[ -f "$M/Read Me.txt" ] && pass "Read Me.txt" || fail "no Read Me.txt"
min=$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$M/Ptyxis.app/Contents/Info.plist" 2>/dev/null)
[ "$min" = 10.11 ] && pass "LSMinimumSystemVersion is 10.11" || fail "LSMinimumSystemVersion is '$min', not 10.11"
# (the app and the licenses; the image's own .Trashes cannot be read.
# Licenses is read when it is there; with a manifest, a missing Licenses
# already fails above)
for d in Ptyxis.app Licenses; do
	[ "$d" = Licenses ] && [ ! -d "$M/$d" ] && continue
	"$T/check-build-paths.sh" "$M/$d" > "$W/buildpaths" 2>&1
	case $? in
	0) pass "no path into a home folder of the build machines in $d" ;;
	1) head -5 "$W/buildpaths"; fail "paths into a home folder of the build machines are in $d" ;;
	*) cat "$W/buildpaths"; fail "check-build-paths could not read $d" ;;
	esac
done

if [ -n "$MANIFEST" ]; then
	L="$M/Licenses/packages.tsv"
	if [ -f "$L" ]; then
		grep -v '^#' "$L" | cut -f1 | sort -u > "$W/in-dmg"
		grep -v '^#' "$MANIFEST" | cut -f1 | sort -u > "$W/in-release"
		if [ -s "$W/in-dmg" ] && cmp -s "$W/in-dmg" "$W/in-release"; then
			pass "the license list names the $(wc -l < "$W/in-dmg" | tr -d ' ') packages whose sources are attached"
		else
			fail "the license list and the sources differ: only in the image [$(comm -23 "$W/in-dmg" "$W/in-release" | tr '\n' ' ')] only in the sources [$(comm -13 "$W/in-dmg" "$W/in-release" | tr '\n' ' ')]"
		fi
	else
		fail "no Licenses/packages.tsv in the image"
	fi
fi

# run_session <app> <what>: tests/check-session.sh on the app
run_session () {
	"$T/check-session.sh" "$1" > "$W/session" 2>&1
	case $? in
	0) pass "$2" ;;
	3) cat "$W/session"; precond "check-session could not run ($2)" ;;
	*) sed 's/^/    /' "$W/session"; fail "not so: $2" ;;
	esac
}
if [ -d "$M/Ptyxis.app" ] && [ "${CHECK_DMG_STATIC:-0}" != 1 ]; then
	# From the mounted image (read-only: loaders.cache must go elsewhere)
	run_session "$M/Ptyxis.app" "the app runs from the mounted image"
	# A copy in ~/アプリ/My Apps/
	[ -d "$APPS" ] || { mkdir -p "$APPS" && made_apps=1; }
	COPYDIR=$(mktemp -d "$APPS/check-dmg.XXXXXX") || precond "cannot make a folder in $APPS"
	ditto "$M/Ptyxis.app" "$COPYDIR/Ptyxis.app" || precond "cannot copy the app"
	run_session "$COPYDIR/Ptyxis.app" "a copy in ~/アプリ/My Apps/ runs"
fi
finish
