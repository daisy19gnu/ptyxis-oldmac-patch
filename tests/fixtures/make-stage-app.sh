#!/bin/sh
# make-stage-app.sh <stage directory> <out.app> - a minimal .app whose
#   executable is a symbolic link to <stage>/bin/ptyxis, for checking the
#   build before the real app (Task 9) exists.  open on 10.11 refuses a
#   shell script as the executable, so a link to the program is used, and
#   the settings schemas and data under <stage>/share are given through
#   LSEnvironment (open passes no environment of the caller).
set -eu
S=$(cd "$1" && pwd)
A=$2
rm -rf "$A"
mkdir -p "$A/Contents/MacOS"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>ptyxis</string><key>CFBundleIdentifier</key><string>local.oldmac.ptyxis-stage</string><key>CFBundlePackageType</key><string>APPL</string><key>LSEnvironment</key><dict><key>GSETTINGS_SCHEMA_DIR</key><string>%s/share/glib-2.0/schemas</string><key>XDG_DATA_DIRS</key><string>%s/share:/usr/local/share:/usr/share</string></dict></dict></plist>\n' "$S" "$S" > "$A/Contents/Info.plist"
ln -s "$S/bin/ptyxis" "$A/Contents/MacOS/ptyxis"
