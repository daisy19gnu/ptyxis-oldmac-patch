#!/bin/sh
# make-dmg.sh <LSMinimumSystemVersion> <out.dmg> [homepath] - a .dmg laid
# out like the real one (Ptyxis.app, a link to /Applications, Read Me.txt)
# whose app is an empty shell with the given minimum system version.
# With "homepath", a library in the app holds a path into a home folder.
set -eu
MIN=$1; OUT=$2; EXTRA=${3:-}
S=$(mktemp -d /tmp/make-dmg.XXXXXX)
trap 'rm -rf "$S"' EXIT
mkdir -p "$S/Ptyxis.app/Contents/MacOS"
cat > "$S/Ptyxis.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Ptyxis</string>
<key>CFBundleIdentifier</key><string>org.gnome.Ptyxis</string>
<key>LSMinimumSystemVersion</key><string>$MIN</string>
</dict></plist>
PLIST
printf '#!/bin/sh\nexit 0\n' > "$S/Ptyxis.app/Contents/MacOS/Ptyxis"
chmod +x "$S/Ptyxis.app/Contents/MacOS/Ptyxis"
if [ "$EXTRA" = homepath ]; then
	mkdir -p "$S/Ptyxis.app/Contents/Resources/lib"
	U=/Users  # put together from parts: tests/check-private.sh reads this file
	printf 'x\000%s/someone/pkgs/glib/share/locale\000' "$U" > "$S/Ptyxis.app/Contents/Resources/lib/libx.dylib"
fi
ln -s /Applications "$S/Applications"
printf 'sample\n' > "$S/Read Me.txt"
rm -f "$OUT"
hdiutil create -quiet -volname Ptyxis -srcfolder "$S" -format UDZO "$OUT"
