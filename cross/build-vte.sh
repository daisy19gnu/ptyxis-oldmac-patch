#!/bin/sh
# build-vte.sh - cross-build VTE (GTK 4 only) for x86_64 OS X 10.11 on this
#   (Linux) host, and install it on the Mac as one of the packages of
#   ~/OldMac-Ptyxis/oldmac/pkgs (then pkg.py link puts it into prefix/).
#   - The source is oldmac/.cache/vte-<version>.tar.xz (sources.tsv).  Its
#     subprojects/ already holds fmt, fast_float and simdutf.
#   - oldmac/patches/vte-<version>/*.patch are applied.
#   - The install prefix is the package's path on the Mac, so the dylib's
#     install name is that absolute path, like the other packages (the copy
#     in the app gets @rpath).
#   - libc++ is linked statically from cross/out/libcxx; its symbols are
#     hidden (build-libcxx.sh).
#   OLDMAC_HOST  ssh destination of the Mac (required)
#   VTE_VERSION  default: the vte line of sources.tsv
# Exit 0, 1 (build failed), 3 (cross/setup.sh or build-libcxx.sh not run).
set -eu
: "${OLDMAC_HOST:?set OLDMAC_HOST to the ssh destination of the 10.11 Mac}"
C=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$C/.." && pwd)
[ -f "$C/out/paths.ini" ] && [ -x "$C/clang++-10.11" ] || { echo "precondition: run cross/setup.sh and cross/build-libcxx.sh first" >&2; exit 3; }
NV=vte-${VTE_VERSION:-$(awk -F'\t' '$1 ~ /^vte-/ {sub(/^vte-/, "", $1); print $1}' "$R/sources.tsv")}
TB=$R/oldmac/.cache/$NV.tar.xz
[ -f "$TB" ] || { echo "precondition: no $TB" >&2; exit 3; }
want=$(awk -F'\t' -v n="$NV" '$1 == n {print $3}' "$R/sources.tsv")
[ "$(sha256sum "$TB" | cut -d' ' -f1)" = "$want" ] || { echo "SHA-256 of $TB does not match sources.tsv" >&2; exit 1; }
MH=$(cat "$C/sysroot.home")
PKG=$MH/OldMac-Ptyxis/oldmac/pkgs/$NV
B=$C/build/$NV
STAGE=$C/out/stage-$NV
rm -rf "$B" "$STAGE"
mkdir -p "$C/build"
tar -xJf "$TB" -C "$C/build"
if [ -d "$R/oldmac/patches/$NV" ]; then
	for p in "$R"/oldmac/patches/"$NV"/*.patch; do
		patch -s -d "$B" -p1 < "$p" || { echo "patch does not apply: $p" >&2; exit 1; }
	done
fi
cd "$B"
# GnuTLS: VTE encrypts the scrollback it writes to disk with it; without it
# VTE writes it in plain text and prints a warning in every terminal
# (oldmac/scripts/recipes/gnutls.sh builds it on the Mac).
meson setup _build --cross-file "$C/out/paths.ini" --cross-file "$C/macos-10.11-x86_64.ini" \
	--prefix="$PKG" --buildtype=release --default-library=shared --wrap-mode=nodownload \
	-Dgtk3=false -Dgtk4=true -Dgir=false -Dvapi=false -Dicu=false -Dgnutls=true \
	-D_systemd=false -Ddocs=false -Dglade=false -Dapp=false -Dfribidi=true \
	> "$C/build/$NV-setup.log" 2>&1 || { tail -30 "$C/build/$NV-setup.log"; exit 1; }
ninja -C _build -k 0 > "$C/build/$NV-ninja.log" 2>&1 || { grep -E 'error:|FAILED' "$C/build/$NV-ninja.log" | sort -u | head -40; exit 1; }
DESTDIR=$STAGE meson install -C _build --no-rebuild > "$C/build/$NV-install.log" 2>&1 || { tail -20 "$C/build/$NV-install.log"; exit 1; }
# Meson does not rewrite a cross build's Mach-O on install: drop the rpaths
# into cross/sysroot and give each dylib its absolute install name on the
# Mac, as the packages built there have.
find "$STAGE$PKG" -type f -name '*.dylib' | while read -r f; do
	llvm-otool -l "$f" | awk '/LC_RPATH/ {r=1} r && /path / {print $2; r=0}' | while read -r rp; do
		case $rp in "$C"/*) llvm-install-name-tool -delete_rpath "$rp" "$f" ;; esac
	done
	llvm-install-name-tool -id "$PKG/lib/$(basename "$f")" "$f"
done
left=$(find "$STAGE$PKG" -type f -name '*.dylib' -exec llvm-otool -l {} \; | grep -c "path $C" || true)
[ "$left" -eq 0 ] || { echo "rpaths into cross/sysroot remain ($left)" >&2; exit 1; }
# The C++ standard library must not be visible outside the dylib
leak=$(llvm-nm -gU "$STAGE$PKG"/lib/libvte-2.91-gtk4*.dylib | grep -c '__1' || true)
[ "$leak" -eq 0 ] || { echo "the dylib exports $leak symbols of libc++ (std::__1)" >&2; exit 1; }
# To the Mac, as a package of oldmac/pkgs, and into prefix/
ssh -o BatchMode=yes "$OLDMAC_HOST" "cd ~/OldMac-Ptyxis/oldmac && { [ ! -d '$PKG' ] || ~/oldmac-build/prefix/bin/python3 scripts/pkg.py remove $NV; } && rm -rf '$PKG' && mkdir -p '$PKG'"
rsync -a "$STAGE$PKG/" "$OLDMAC_HOST:$PKG/"
ssh -o BatchMode=yes "$OLDMAC_HOST" "cd ~/OldMac-Ptyxis/oldmac && ~/oldmac-build/prefix/bin/python3 scripts/pkg.py link $NV"
echo "$NV: built and installed in $PKG"
