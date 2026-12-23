#!/bin/sh
# make-quit-app.sh <out.app> - an app whose executable exits after a second
# (when it exits at once, open itself often fails with error -10810).
# The executable is a C program: on OS X 10.11, open refuses an app whose
# executable is a shell script (LSOpenURLsWithRole error -10665).
set -eu
A=$1
mkdir -p "$A/Contents/MacOS"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>fx-quit</string><key>CFBundleIdentifier</key><string>local.oldmac.fx-quit</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' > "$A/Contents/Info.plist"
printf '#include <unistd.h>\nint main (void) { sleep (1); return 0; }\n' > "$A/quit.c"
cc -o "$A/Contents/MacOS/fx-quit" "$A/quit.c"
rm "$A/quit.c"
