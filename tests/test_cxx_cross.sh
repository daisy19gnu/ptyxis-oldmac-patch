#!/bin/sh
# test_cxx_cross.sh - run on this (Linux) host.  Builds tests/cxx20-hello.cc
#   with the cross toolchain (cross/clang++-10.11), sends it to the 10.11 Mac
#   (OLDMAC_HOST) and runs it there, then runs check-deps and check-weak on it.
# Exit 0 / 1 / 3 (no cross toolchain yet, or no Mac).
T=$(cd "$(dirname "$0")" && pwd)
R=$T/..
. "$T/lib.sh"
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
CXX=$R/cross/clang++-10.11
[ -x "$CXX" ] || precond "no cross toolchain: $CXX (cross/setup.sh, cross/build-libcxx.sh)"
mkdir -p "$R/tests/out"
O=$R/tests/out/cxx20-hello
"$CXX" -std=c++20 -O1 -o "$O" "$T/cxx20-hello.cc" || { fail "cxx20-hello does not build"; finish; }
pass "cxx20-hello builds"
"$R/tools/sync-to-mac.sh" || precond "cannot copy to the Mac"
scp -q "$O" "$OLDMAC_HOST:OldMac-Ptyxis/tests/out/cxx20-hello" || precond "cannot copy to the Mac"
out=$(ssh -o BatchMode=yes "$OLDMAC_HOST" 'cd ~/OldMac-Ptyxis && tests/out/cxx20-hello; echo "rc=$?"')
case "$out" in
"cxx20-hello ok 15
rc=0") pass "cxx20-hello runs on the Mac" ;;
*) printf '%s\n' "$out" | sed 's/^/    /'; fail "cxx20-hello output or exit code" ;;
esac
ssh -o BatchMode=yes "$OLDMAC_HOST" 'cd ~/OldMac-Ptyxis && tests/check-deps.sh tests/out/cxx20-hello && tests/check-weak.sh tests/out/cxx20-hello' \
	&& pass "check-deps and check-weak" || fail "check-deps or check-weak"
M=$R/tests/out/meson-cross
rm -rf "$M"
if meson setup --cross-file "$R/cross/out/paths.ini" --cross-file "$R/cross/macos-10.11-x86_64.ini" \
	"$M" "$T/fixtures/meson-cross" > "$M.log" 2>&1 && ninja -C "$M" >> "$M.log" 2>&1; then
	pass "the meson cross file builds C++20 and finds GLib"
else
	tail -20 "$M.log" | sed 's/^/    /'; fail "the meson cross file"
fi
finish
