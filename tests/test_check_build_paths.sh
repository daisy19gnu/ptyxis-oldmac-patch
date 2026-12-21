#!/bin/sh
# test_check_build_paths.sh - check-build-paths.sh must find a home folder
# path (/Users/<name>/, /home/<name>/) in text and in binary files, and pass
# on files without one.  Runs on Linux and on the Mac.
T=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
# The paths are put together from parts, so that this file itself holds
# no home folder path (tests/check-private.sh reads it).
U=/Users; H=/home
expect () {  # expect <rc> <description> <dir>
	"$T/check-build-paths.sh" "$3" > "$W/out" 2>&1
	rc=$?
	if [ "$rc" -eq "$1" ]; then echo "PASS $2"; else echo "FAIL $2 (rc=$rc, want $1)"; cat "$W/out"; fails=1; fi
}
mkdir "$W/clean"
printf '\177ELF\000/usr/lib/x\000/var/empty/xx/b/share/locale\000@rpath/libz.1.dylib\000' > "$W/clean/lib.dylib"
printf '%s/Shared/x is shared\n' "$U" > "$W/clean/note.txt"
expect 0 "no home folder path" "$W/clean"
mkdir "$W/bin"; printf '\317\372\355\376\000%s/someone/work/pkgs/glib/share/locale\000' "$U" > "$W/bin/lib.dylib"
expect 1 "finds /Users/<name>/ in a binary" "$W/bin"
mkdir "$W/linux"; printf 'x\000%s/someone/src/a.cpp\000' "$H" > "$W/linux/lib.dylib"
expect 1 "finds /home/<name>/ in a binary" "$W/linux"
mkdir -p "$W/text/share/dbus-1"; printf '[D-BUS Service]\nExec=%s/someone/stage/bin/x\n' "$U" > "$W/text/share/dbus-1/x.service"
expect 1 "finds a home folder path in a text file below the top" "$W/text"
mkdir "$W/none"
expect 3 "an empty folder cannot be measured" "$W/none"
expect 3 "a missing folder cannot be measured" "$W/no-such"
exit $fails
