#!/bin/sh
# test_static_checks.sh - run on the 10.11 Mac.  Builds broken and good
# samples and checks that check-deps, check-weak and check-dmg tell them
# apart.  Exit 0 when every expectation holds.
T=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d /tmp/static-checks.XXXXXX)
trap 'rm -rf "$W"' EXIT
fails=0
expect () {  # expect <rc> <description> <command...>
	want=$1; what=$2; shift 2
	"$@" > "$W/out" 2>&1
	rc=$?
	if [ "$rc" -eq "$want" ]; then echo "PASS $what"; else echo "FAIL $what (rc=$rc, want $want)"; sed 's/^/    /' "$W/out"; fails=1; fi
}
"$T/fixtures/make-dylibs.sh" "$W/dylib" || { echo "could not build the dylib samples"; exit 3; }
expect 0 "check-deps: dylib that links only the system" "$T/check-deps.sh" "$W/dylib/good"
expect 1 "check-deps: dylib that links /usr/local" "$T/check-deps.sh" "$W/dylib/usrlocal"
expect 1 "check-deps: @rpath that cannot be found" "$T/check-deps.sh" "$W/dylib/norpath"
expect 0 "check-deps: @rpath found through LC_RPATH" "$T/check-deps.sh" "$W/dylib/rpath"
expect 0 "check-deps: an app whose program is in Contents/Resources/bin" "$T/check-deps.sh" "$W/dylib/app/X.app"
expect 1 "check-deps: the same app without a library" "$T/check-deps.sh" "$W/dylib/appmissing/X.app"
expect 3 "check-deps: nothing to check" "$T/check-deps.sh" "$W/dylib/empty"
expect 1 "check-weak: weak clock_gettime (10.12) on 10.11" "$T/check-weak.sh" "$W/dylib/weak"
expect 0 "check-weak: clock_gettime from oldmac_compat" "$T/check-weak.sh" "$W/dylib/compat"
"$T/fixtures/make-dmg.sh" 10.13 "$W/bad.dmg" > /dev/null || { echo "could not build the dmg samples"; exit 3; }
"$T/fixtures/make-dmg.sh" 10.11 "$W/good.dmg" > /dev/null || exit 3
expect 1 "check-dmg: LSMinimumSystemVersion 10.13" env CHECK_DMG_STATIC=1 "$T/check-dmg.sh" "$W/bad.dmg"
expect 0 "check-dmg: LSMinimumSystemVersion 10.11" env CHECK_DMG_STATIC=1 "$T/check-dmg.sh" "$W/good.dmg"
"$T/fixtures/make-dmg.sh" 10.11 "$W/home.dmg" homepath > /dev/null || exit 3
expect 1 "check-dmg: a path into a home folder in the app" env CHECK_DMG_STATIC=1 "$T/check-dmg.sh" "$W/home.dmg"
expect 3 "check-dmg: no such image" "$T/check-dmg.sh" "$W/none.dmg"

# A volume that cannot be detached at once: check-dmg must not run rm over
# it, and must not leave it behind when it can be detached after all.
mkdir "$W/bin" && cp "$T/fixtures/hdiutil-busy.sh" "$W/bin/hdiutil"
busy () {  # busy <left|gone> <description> <VAR=value>
	expect 0 "check-dmg: $2: the result is still PASS" env CHECK_DMG_STATIC=1 PATH="$W/bin:$PATH" "$3" "$T/check-dmg.sh" "$W/good.dmg"
	if grep -q '^rm: ' "$W/out"; then echo "FAIL check-dmg: $2: rm ran over the mounted image ($(grep -c '^rm: ' "$W/out") errors)"; fails=1
	else echo "PASS check-dmg: $2: rm did not touch the image"; fi
	hdiutil info | sed -n 's|^/dev/.*\(/private/tmp/check-dmg\.[^/]*/mnt\)$|\1|p' > "$W/mounted"
	if [ -s "$W/mounted" ]; then state=left; else state=gone; fi
	if [ "$state" = "$1" ]; then echo "PASS check-dmg: $2: the image is $1"; else echo "FAIL check-dmg: $2: the image is $state, want $1"; fails=1; fi
	if [ "$state" = left ]; then
		m=$(head -1 "$W/mounted")
		if grep -q "still mounted.*${m#/private}" "$W/out"; then echo "PASS check-dmg: $2: it says where the image is still mounted"
		else echo "FAIL check-dmg: $2: nothing says that the image is still mounted"; fails=1; fi
		while read -r m; do hdiutil detach -quiet -force "$m" && rmdir "$m" && rm -rf "$(dirname "$m")"; done < "$W/mounted"
	fi
}
hdiutil info | grep -q '/tmp/check-dmg\.' && { echo "PRECONDITION an image of check-dmg is already mounted"; exit 3; }
busy gone "in use for 3 seconds" BUSY_HOLD=3
busy gone "in use for longer than it waits" BUSY_HOLD=60
busy left "detach always refused" BUSY_REFUSE=1
exit $fails
