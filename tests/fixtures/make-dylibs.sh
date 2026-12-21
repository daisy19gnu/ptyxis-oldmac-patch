#!/bin/sh
# make-dylibs.sh <dir> - build sample dylibs for the static checks (on the
# 10.11 Mac, with its clang and SDK, deployment target 10.11):
#   good/     links only the system
#   usrlocal/ links /usr/local/lib/libfoo.dylib
#   norpath/  links @rpath/libdep.dylib and has no LC_RPATH
#   rpath/    links @rpath/libdep.dylib, found through @loader_path
#   empty/    no Mach-O at all
#   weak/     calls clock_gettime (10.12): a weak reference on 10.11
#   compat/   the same, with clock_gettime from oldmac_compat
#   app/X.app the layout of Ptyxis.app: a launcher in Contents/MacOS, the
#             program in Contents/Resources/bin with the run path
#             @executable_path/../lib, and in Contents/Resources/lib a
#             library that links another one by @rpath (found through
#             the program's run path)
#   appmissing/X.app  the same without the second library
# The SDK (10.12 on the Mac) is used so that 10.12 functions are visible
# and become weak references, as in a real build.
set -eu
D=$1
C=$(cd "$(dirname "$0")/../../oldmac/oldmac_compat" && pwd)
SDK=$(xcrun --show-sdk-path)
CC="xcrun clang -isysroot $SDK -mmacosx-version-min=10.11 -O1"
mkdir -p "$D/tmp" "$D/good" "$D/usrlocal" "$D/norpath" "$D/rpath" "$D/empty" "$D/weak" "$D/compat"
cd "$D/tmp"
printf 'int f (void) { return 1; }\n' > f.c
printf 'int f (void); int g (void) { return f (); }\n' > g.c
printf '#include <time.h>\nlong h (void) { struct timespec t; clock_gettime (CLOCK_MONOTONIC, &t); return t.tv_sec; }\n' > h.c
$CC -dynamiclib -o "$D/good/libgood.dylib" -install_name @rpath/libgood.dylib f.c
$CC -dynamiclib -o libfoo.dylib -install_name /usr/local/lib/libfoo.dylib f.c
$CC -dynamiclib -o "$D/usrlocal/libbad.dylib" -install_name @rpath/libbad.dylib g.c libfoo.dylib
$CC -dynamiclib -o libdep.dylib -install_name @rpath/libdep.dylib f.c
$CC -dynamiclib -o "$D/norpath/libnr.dylib" -install_name @rpath/libnr.dylib g.c libdep.dylib
cp libdep.dylib "$D/rpath/"
$CC -dynamiclib -o "$D/rpath/libuser.dylib" -install_name @rpath/libuser.dylib -Wl,-rpath,@loader_path g.c libdep.dylib
printf 'not a binary\n' > "$D/empty/readme.txt"
$CC -dynamiclib -o "$D/weak/libweak.dylib" -install_name @rpath/libweak.dylib h.c
$CC -fvisibility=hidden -c -o compat.o "$C/oldmac_compat.c"
$CC -include "$C/oldmac_compat.h" -c -o h.o h.c
$CC -dynamiclib -o "$D/compat/libcompat.dylib" -install_name @rpath/libcompat.dylib h.o compat.o
printf 'int main (void) { return 0; }\n' > launcher.c
printf 'int g (void); int main (void) { return g (); }\n' > prog.c
$CC -dynamiclib -o libuser.dylib -install_name @rpath/libuser.dylib g.c libdep.dylib
for a in app appmissing; do
	X=$D/$a/X.app/Contents
	mkdir -p "$X/MacOS" "$X/Resources/bin" "$X/Resources/lib"
	$CC -o "$X/MacOS/X" launcher.c
	$CC -o "$X/Resources/bin/prog" -Wl,-rpath,@executable_path/../lib prog.c libuser.dylib
	cp libuser.dylib "$X/Resources/lib/"
done
cp libdep.dylib "$D/app/X.app/Contents/Resources/lib/"
rm -rf "$D/tmp"
