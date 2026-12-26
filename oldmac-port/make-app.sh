#!/bin/bash
# make-app.sh <out directory> - run on the 10.11 Mac, after build-on-mac.sh.
#   Makes <out directory>/Ptyxis.app with everything Ptyxis needs inside:
#     Contents/MacOS/Ptyxis       the launcher (launcher.c)
#     Contents/Resources/bin, libexec, share   the installed Ptyxis (stage/)
#     Contents/Resources/lib      the libraries it uses, as @rpath copies
#                                 (oldmac/scripts/make-rpath-bundle.sh)
#   The libraries come from oldmac/prefix (this repository) and
#   OLDMAC_BASE_PREFIX (default ~/oldmac-build/prefix; GTK and the rest).
#   Only the libraries that ptyxis, ptyxis-agent and the image loaders
#   reach are kept.  The rpaths into the build machine's prefixes are
#   removed, so the app cannot load anything from them.
# Exit 0, 1 (failed), 3 (no stage/, no prefix).
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:?usage: make-app.sh <out directory>}
V=$(cat "$R/oldmac-port/VERSION")
BASEP=${OLDMAC_BASE_PREFIX:-$HOME/oldmac-build/prefix}
TC=$(dirname "$BASEP")
P=$R/oldmac/prefix
STAGE=$R/stage
PIXBUF=lib/gdk-pixbuf-2.0/2.10.0
[ -x "$STAGE/bin/ptyxis" ] || { echo "precondition: no $STAGE/bin/ptyxis (oldmac-port/build-on-mac.sh)" >&2; exit 3; }
[ -d "$BASEP/lib" ] && [ -d "$P/lib" ] || { echo "precondition: no $BASEP/lib or $P/lib" >&2; exit 3; }
export PATH=$BASEP/bin:$TC/toolbin:/usr/bin:/bin:/usr/sbin:/sbin
export SDKROOT=$TC/sysroot MACOSX_DEPLOYMENT_TARGET=10.11

W=$(mktemp -d /tmp/make-app.XXXXXX)
trap 'rm -rf "$W"' EXIT

# 1. One view of both prefixes for make-rpath-bundle.sh, which rewrites
#    only the references between the libraries it is given.  This
#    repository's prefix wins when both have a file of the same name.
M=$W/merged
mkdir -p "$M/lib" "$M/bin"
for pre in "$P" "$BASEP"; do
	for f in "$pre"/lib/*.dylib; do
		b=$(basename "$f")
		[ -e "$M/lib/$b" ] || ln -s "$f" "$M/lib/$b"
	done
done
ln -s "$BASEP/lib/gdk-pixbuf-2.0" "$M/lib/gdk-pixbuf-2.0"
ln -s "$BASEP/bin/gdk-pixbuf-query-loaders" "$M/bin/"
"$R/oldmac/scripts/make-rpath-bundle.sh" "$M" "$W/bundle" --no-icons > "$W/bundle.log" 2>&1 || { tail -20 "$W/bundle.log"; exit 1; }

# 2. The app
APP=$W/Ptyxis.app
C=$APP/Contents
RES=$C/Resources
mkdir -p "$C/MacOS" "$RES/lib"
ditto "$STAGE" "$RES"
ditto "$W/bundle/lib" "$RES/lib"
# hicolor: only Ptyxis's own icons (stage/).  The base prefix's hicolor
# holds GTK's demo programs' icons and a cache that does not list Ptyxis's
# icons; GTK finds hicolor icons without the theme's index.theme
# (tests/check-icons.sh asks for the app icons, 2026-12-22).
# The Adwaita icon theme (oldmac/scripts/recipes/adwaita-icon-theme.sh):
# GTK's default theme, with icons Ptyxis uses that GTK does not build in
[ -d "$P/share/icons/Adwaita" ] || { echo "precondition: no Adwaita icon theme in $P" >&2; exit 3; }
# (the prefix holds links into pkgs/: copy the files they point to; GTK
# on macOS uses the system's cursors)
mkdir -p "$RES/share/icons/Adwaita"
cp -RL "$P/share/icons/Adwaita/." "$RES/share/icons/Adwaita/"
rm -rf "$RES/share/icons/Adwaita/cursors"

# 3. No rpath into the build machine (-Wl,-rpath of the builds).  First,
#    so that the rpaths added next fit in the load commands.
for f in "$RES"/bin/* "$RES"/libexec/* "$RES"/lib/*.dylib "$RES/$PIXBUF"/loaders/*.so; do
	[ -f "$f" ] && [ ! -L "$f" ] || continue
	for rp in $(otool -l "$f" | awk '$1 == "cmd" { rpath = ($2 == "LC_RPATH") } rpath && $1 == "path" { print $2 }'); do
		case "$rp" in @*) ;; *) install_name_tool -delete_rpath "$rp" "$f" ;; esac
	done
done

# 4. ptyxis and ptyxis-agent: the libraries by @rpath, found in Resources/lib
for exe in "$RES/bin/ptyxis" "$RES/libexec/ptyxis-agent"; do
	for dep in $(otool -L "$exe" | sed -n '2,$p' | awk '{print $1}'); do
		case "$dep" in /usr/lib/*|/System/*|@*) continue ;; esac
		install_name_tool -change "$dep" "@rpath/$(basename "$dep")" "$exe"
	done
	install_name_tool -add_rpath @executable_path/../lib "$exe"
done
for so in "$RES/$PIXBUF"/loaders/*.so; do
	[ -f "$so" ] && install_name_tool -add_rpath @loader_path/../../.. "$so"
done

# 5. Keep only the libraries that are reached
need=" "
todo="$RES/bin/ptyxis $RES/libexec/ptyxis-agent $(ls "$RES/$PIXBUF"/loaders/*.so 2>/dev/null | tr '\n' ' ')"
while [ -n "${todo// /}" ]; do
	next=""
	for f in $todo; do
		for dep in $(otool -L "$f" | sed -n '2,$p' | awk '$1 ~ /^@rpath\// {print $1}'); do
			b=${dep#@rpath/}
			case "$need" in *" $b "*) continue ;; esac
			[ -f "$RES/lib/$b" ] || { echo "missing library: $b (needed by $(basename "$f"))" >&2; exit 1; }
			need="$need$b "
			next="$next $RES/lib/$b"
		done
	done
	todo=$next
done
for f in "$RES"/lib/*.dylib; do
	case "$need" in *" $(basename "$f") "*) ;; *) rm -f "$f" ;; esac
done

# libintl: proxy-libintl never translates (built with STUB_ONLY); the
# app gets the shim with the same functions that hands them to GNU
# libintl (oldmac/tools/intl-shim, recipes/intl-shim.sh)
SHIM=$(ls "$R"/oldmac/pkgs/intl-shim-*/lib/libintl.8.dylib 2>/dev/null | sort | tail -1)
[ -n "$SHIM" ] || { echo "precondition: no intl-shim in oldmac/pkgs (NO_LINK=1 oldmac/scripts/build.sh intl-shim-<gettext version>)" >&2; exit 3; }
[ -f "$RES/lib/libintl.8.dylib" ] || { echo "no libintl.8.dylib among the libraries" >&2; exit 1; }
cp "$SHIM" "$RES/lib/libintl.8.dylib"

# 6. Settings schemas of GLib, GTK, libadwaita and Ptyxis, compiled together
mkdir -p "$W/schemas"
for d in "$BASEP" "$P" "$STAGE"; do
	cp "$d"/share/glib-2.0/schemas/*.gschema.xml "$W/schemas/" 2>/dev/null || true
done
rm -rf "$RES/share/glib-2.0/schemas"
mkdir -p "$RES/share/glib-2.0/schemas"
glib-compile-schemas --strict --targetdir="$RES/share/glib-2.0/schemas" "$W/schemas"

# 7. Translations of the libraries (Ptyxis's own are in stage/)
for d in "$BASEP" "$P"; do
	[ -d "$d/share/locale" ] && mkdir -p "$RES/share/locale" && cp -RL "$d/share/locale/." "$RES/share/locale/"
done

# 8. loaders.cache with the loaders' folder as @LOADERDIR@; the launcher
#    writes the real one for wherever the app is (launcher.c)
# make-rpath-bundle.sh writes the folder as "cd && pwd" gives it (/tmp, not /private/tmp)
src_dir=$(cd "$W/bundle/$PIXBUF/loaders" && pwd)
grep -q "$src_dir" "$W/bundle/$PIXBUF/loaders.cache" || { echo "loaders.cache does not name $src_dir" >&2; exit 1; }
sed "s|$src_dir|@LOADERDIR@|g" "$W/bundle/$PIXBUF/loaders.cache" > "$RES/$PIXBUF/loaders.cache.in"
rm -f "$RES/$PIXBUF/loaders.cache"

# 9. Launcher, Info.plist, icon
# The launcher has the name of the program it becomes (execv): the running
# process is "ptyxis", and tools that find the app by its executable's name
# (pgrep -x in oldmac/tests/gate-window.sh, tests/check-session.sh) look
# for that name
cc -O2 -Wall -Werror -mmacosx-version-min=10.11 -o "$C/MacOS/ptyxis" "$R/oldmac-port/launcher.c" -framework OpenGL
cat > "$C/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>ptyxis</string>
  <key>CFBundleIconFile</key><string>Ptyxis.icns</string>
  <key>CFBundleIdentifier</key><string>org.gnome.Ptyxis</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>Ptyxis</string>
  <key>CFBundleDisplayName</key><string>Ptyxis</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$V</string>
  <key>CFBundleVersion</key><string>$V</string>
  <key>LSMinimumSystemVersion</key><string>10.11</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
plutil -lint "$C/Info.plist" > /dev/null
SVG=$RES/share/icons/hicolor/scalable/apps/org.gnome.Ptyxis.svg
[ -f "$SVG" ] || { echo "no icon: $SVG" >&2; exit 1; }
SET=$W/Ptyxis.iconset
mkdir "$SET"
for s in 16 32 128 256 512; do
	rsvg-convert -w $s -h $s "$SVG" -o "$SET/icon_${s}x${s}.png"
	rsvg-convert -w $((s * 2)) -h $((s * 2)) "$SVG" -o "$SET/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$SET" -o "$RES/Ptyxis.icns"

# 10. Every symbolic link stays inside the app and points to something
#     (links copied from the prefixes would point into the build machine)
find "$APP" -type l | while IFS= read -r l; do
	t=$(cd "$(dirname "$l")" && cd "$(dirname "$(readlink "$l")")" 2>/dev/null && pwd -P) || t=""
	case "$t" in "$(cd "$APP" && pwd -P)"*) [ -e "$l" ] || echo "$l" ;; *) echo "$l" ;; esac
done > "$W/badlinks"
[ -s "$W/badlinks" ] && { echo "links that leave the app or point nowhere:" >&2; head "$W/badlinks" >&2; exit 1; }

# 10b. No path into a home folder of the build machines.  The libraries
#      keep the folders they were built for (translations, GIO modules,
#      the C++ library's source names); those carry the builder's account
#      name, and a library looking there would read whatever the account
#      of the same name on the user's Mac holds.  Each such path becomes
#      one of the same length below /var/empty (owned by root, empty), so
#      the binaries keep their layout.  Ptyxis finds its own files next to
#      the program (patch-src_ptyxis-macos-relocate_c) and does not need
#      the old paths.  The D-Bus service file names the build's stage/
#      folder; 10.11 has no session bus to start it, so it is left out.
rm -rf "$RES/share/dbus-1"
find "$APP" -type f -print0 | xargs -0 perl -0777 -i -pe '
	s{/(?:Users/(?!Shared/)|home/)[A-Za-z0-9_][A-Za-z0-9_.-]*/}{
		my $l = length($&);
		$l >= 12 ? "/var/empty/" . ("x" x ($l - 12)) . "/" : "/" . ("x" x ($l - 2)) . "/"
	}ge'
"$R/tests/check-build-paths.sh" "$APP" > "$W/buildpaths" \
	|| { cat "$W/buildpaths" >&2; echo "make-app: paths into a home folder are left" >&2; exit 1; }

# 11. The packages whose files are in the app (oldmac-port/make-licenses.sh
#     and release/collect-sources.sh read the list).  list-packages.sh fails
#     when it cannot tell the package of a library; stop then, so that no
#     short list goes on to the licenses and the sources
"$R/oldmac-port/list-packages.sh" "$RES" "$SHIM" "$V" "$P" "$BASEP" > "$W/packages.txt" \
	|| { echo "make-app: the package list is not complete" >&2; exit 1; }

mkdir -p "$OUT"
rm -rf "$OUT/Ptyxis.app"
cp "$W/packages.txt" "$OUT/packages.txt"
mv "$APP" "$OUT/Ptyxis.app"
echo "Ptyxis.app: $OUT/Ptyxis.app ($(echo $need | wc -w | tr -d ' ') libraries, $(du -sh "$OUT/Ptyxis.app" | cut -f1))"
