#!/bin/sh
# setup.sh - copy what the cross build needs from the 10.11 Mac into
#   cross/sysroot/ on this (Linux) host:
#   - the OS's own headers and libraries: /usr/include, /usr/lib/*.dylib and
#     /usr/lib/system (the build on the Mac uses these too, not SDK 10.12:
#     with SDK 10.12, configure finds functions that 10.11 does not have);
#   - the 10.11 builds of GTK and the rest: ~/oldmac-build/{prefix,pkgs} and
#     ~/OldMac-Ptyxis/oldmac/{prefix,pkgs}, at the same absolute paths under
#     cross/sysroot/, so that PKG_CONFIG_SYSROOT_DIR maps the paths in the .pc
#     files.  The .pc files of prefix/ are symbolic links with absolute
#     targets on the Mac; they are copied as files.
#   OLDMAC_HOST  ssh destination of the Mac (required)
# Running it again brings the copy up to date.
set -eu
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
C=$(cd "$(dirname "$0")" && pwd)
S=$C/sysroot
MH=$(ssh -o BatchMode=yes "$OLDMAC_HOST" 'echo $HOME')
mkdir -p "$S/usr/include" "$S/usr/lib" "$S$MH"
rsync -a --delete "$OLDMAC_HOST:/usr/include/" "$S/usr/include/"
rsync -a -L --delete --include '/*.dylib' --include '/system/' --include '/system/**' --exclude '*' \
	"$OLDMAC_HOST:/usr/lib/" "$S/usr/lib/"
for d in oldmac-build OldMac-Ptyxis/oldmac; do
	mkdir -p "$S$MH/$d/prefix/lib/pkgconfig"
	rsync -a --delete --exclude '/*/share/locale' --exclude '/*/share/doc' --exclude '/*/share/man' \
		"$OLDMAC_HOST:$d/pkgs/" "$S$MH/$d/pkgs/"
	rsync -a -L --delete "$OLDMAC_HOST:$d/prefix/lib/pkgconfig/" "$S$MH/$d/prefix/lib/pkgconfig/"
	# The libraries in prefix/lib (some .pc files name only -lintl and the
	# like, found there on the Mac): symbolic links with absolute targets,
	# pointed into cross/sysroot.
	rsync -a --delete --exclude '/pkgconfig' --exclude '/*/' "$OLDMAC_HOST:$d/prefix/lib/" "$S$MH/$d/prefix/lib/"
	# prefix/include likewise (libintl.h is found there, not through a .pc file)
	rsync -a --delete "$OLDMAC_HOST:$d/prefix/include/" "$S$MH/$d/prefix/include/"
	find "$S$MH/$d/prefix/lib" -maxdepth 1 -type l | while read -r l; do
		t=$(readlink "$l")
		case $t in /*) ln -sfn "$S$t" "$l" ;; esac
	done
done
# For pkg-config.sh: where the copies are
printf '%s\n' "$MH" > "$C/sysroot.home"
echo "sysroot: $(du -sh "$S" | cut -f1) in $S"
