#!/bin/sh
# build-libcxx.sh - build static libc++ and libc++abi for x86_64 OS X 10.11
#   from the LLVM source of the same version as this host's clang, into
#   cross/out/libcxx/{include,lib}.  The libraries are "hermetic": their
#   symbols are hidden, so a dylib that links them statically does not
#   export the C++ standard library.  Exceptions unwind through the system's
#   unwinder (libSystem), not LLVM's.
#   The source is cross/.cache/llvm-project-<version>.src.tar.xz (from the
#   LLVM release on GitHub, checked against the SHA-256 GitHub lists).
# Then writes the compiler wrappers cross/clang-10.11 and cross/clang++-10.11.
set -eu
C=$(cd "$(dirname "$0")" && pwd)
S=$C/sysroot
[ -d "$S/usr/include" ] || { echo "precondition: run cross/setup.sh first" >&2; exit 3; }
V=$(clang -dumpversion)
TB=$C/.cache/llvm-project-$V.src.tar.xz
[ -f "$TB" ] || { echo "precondition: no $TB (the LLVM source of the host clang $V)" >&2; exit 3; }
SRC=$C/src/llvm-project-$V.src
# Extract afresh each time, then apply cross/patches/libcxx/*.patch
rm -rf "$SRC"
mkdir -p "$C/src"
tar -xJf "$TB" -C "$C/src" \
	"llvm-project-$V.src/runtimes" "llvm-project-$V.src/libcxx" "llvm-project-$V.src/libcxxabi" \
		"llvm-project-$V.src/libunwind" "llvm-project-$V.src/cmake" "llvm-project-$V.src/llvm/cmake" \
		"llvm-project-$V.src/llvm/utils/llvm-lit" "llvm-project-$V.src/third-party" "llvm-project-$V.src/libc"
for p in "$C"/patches/libcxx/*.patch; do
	patch -s -d "$SRC" -p1 < "$p" || { echo "patch does not apply: $p" >&2; exit 1; }
done
OUT=$C/out/libcxx
B=$C/build/libcxx
rm -rf "$B" "$OUT"
mkdir -p "$B"
TFLAGS="-target x86_64-apple-macos10.11 -isysroot $S -mmacosx-version-min=10.11"
cmake -G Ninja -S "$SRC/runtimes" -B "$B" \
	-DCMAKE_BUILD_TYPE=Release \
	-DCMAKE_INSTALL_PREFIX="$OUT" \
	-DCMAKE_SYSTEM_NAME=Darwin \
	-DCMAKE_SYSTEM_PROCESSOR=x86_64 \
	-DCMAKE_OSX_ARCHITECTURES=x86_64 \
	-DCMAKE_OSX_SYSROOT="$S" \
	-DCMAKE_OSX_DEPLOYMENT_TARGET=10.11 \
	-DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
	-DCMAKE_C_COMPILER_TARGET=x86_64-apple-macos10.11 -DCMAKE_CXX_COMPILER_TARGET=x86_64-apple-macos10.11 \
	-DCMAKE_AR="$(command -v llvm-ar)" -DCMAKE_RANLIB="$(command -v llvm-ranlib)" \
	-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
	-DCMAKE_C_FLAGS="$TFLAGS" -DCMAKE_CXX_FLAGS="$TFLAGS" \
	-DLLVM_ENABLE_RUNTIMES="libcxx;libcxxabi" \
	-DLIBCXX_ENABLE_SHARED=OFF -DLIBCXXABI_ENABLE_SHARED=OFF \
	-DLIBCXX_HERMETIC_STATIC_LIBRARY=ON -DLIBCXXABI_HERMETIC_STATIC_LIBRARY=ON \
	-DLIBCXX_CXX_ABI=libcxxabi \
	-DLIBCXXABI_USE_LLVM_UNWINDER=OFF \
	-DLIBCXX_ENABLE_TIME_ZONE_DATABASE=OFF \
	-DLIBCXX_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_BENCHMARKS=OFF -DLIBCXXABI_INCLUDE_TESTS=OFF \
	-DLIBCXX_INSTALL_MODULES=OFF \
	> "$C/build/libcxx-cmake.log" 2>&1 || { tail -30 "$C/build/libcxx-cmake.log"; exit 1; }
ninja -C "$B" install-cxx install-cxxabi > "$C/build/libcxx-ninja.log" 2>&1 || { grep -E 'error|FAILED' "$C/build/libcxx-ninja.log" | head -30; exit 1; }

# Compiler wrappers.  The link arguments are added only when linking.
for lang in c c++; do
	cc=clang; [ $lang = c++ ] && cc=clang++
	w=$C/clang-10.11; [ $lang = c++ ] && w=$C/clang++-10.11
	{
		echo '#!/bin/sh'
		echo "# $(basename "$w") - $cc for x86_64 OS X 10.11 with cross/sysroot (written by build-libcxx.sh)"
		echo 'C=$(cd "$(dirname "$0")" && pwd)'
		echo 'link=1'
		echo 'for a in "$@"; do case $a in -c|-E|-S|-M|-MM) link=0 ;; esac; done'
		echo '# prefix/lib of the 10.11 builds, searched last as on the Mac (setup.sh copies it)'
		echo 'H=$C/sysroot$(cat "$C/sysroot.home")'
		echo '# Linker arguments only when linking: meson checks compiler options with -Werror=unused-command-line-argument'
		echo '[ $link = 1 ] && set -- "$@" -fuse-ld=lld -L"$H/OldMac-Ptyxis/oldmac/prefix/lib" -L"$H/oldmac-build/prefix/lib"'
		echo '# prefix/include likewise, after the directories the build names (-idirafter)'
		echo '[ $link = 0 ] && set -- "$@" -idirafter "$H/OldMac-Ptyxis/oldmac/prefix/include" -idirafter "$H/oldmac-build/prefix/include"'
		if [ $lang = c++ ]; then
			echo 'set -- -nostdinc++ -isystem "$C/out/libcxx/include/c++/v1" "$@"'
			echo '[ $link = 1 ] && set -- "$@" -nostdlib++ "$C/out/libcxx/lib/libc++.a" "$C/out/libcxx/lib/libc++abi.a"'
			echo '# A dylib must not export libc++ (typeinfo of std::__1 templates the program instantiates would be)'
			echo 'for a in "$@"; do case $a in -dynamiclib|-shared) set -- "$@" "-Wl,-unexported_symbol,*St3__1*"; break ;; esac; done'
		fi
		echo "exec $cc -target x86_64-apple-macos10.11 -isysroot \"\$C/sysroot\" -mmacosx-version-min=10.11 \"\$@\""
	} > "$w"
	chmod +x "$w"
done
echo "libc++ $V: $(ls "$OUT/lib")"
# The constant for cross/macos-10.11-x86_64.ini
printf "[constants]\ncross = '%s'\n" "$C" > "$C/out/paths.ini"
