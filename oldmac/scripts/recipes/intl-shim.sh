# intl-shim-<gettext の版>: proxy-libintl と同じ名前の関数を持ち、GNU libintl (gettext の
# gettext-runtime/intl を静的に) へ渡す libintl.8.dylib (tools/intl-shim/intl-shim.c の冒頭を見る)。
# アプリの中の libintl.8.dylib だけを置き換える (oldmac-port/make-app.sh)。NO_LINK=1 で作り prefix/ には入れない。
GV=${NV#intl-shim-}
$S extract-gettext-$GV tar -xf "$R/src/gettext-$GV.tar.xz"
cd "gettext-$GV/gettext-runtime"
$S configure-$NV ./configure --disable-shared --enable-static --with-included-gettext \
  --disable-java --disable-csharp --disable-libasprintf --disable-openmp --disable-c++
$S make-$NV make -C intl -j"$JOBS"
cd ../..
mkdir -p "$PKG/lib"
$S link-$NV cc -O2 -Wall -dynamiclib -o "$PKG/lib/libintl.8.dylib" intl-shim.c \
  "gettext-$GV/gettext-runtime/intl/.libs/libintl.a" -liconv -framework CoreFoundation \
  -install_name @rpath/libintl.8.dylib -compatibility_version 10.0.0 -current_version 10.5.0 \
  -Wl,-exported_symbols_list,exports.txt
$S exports-$NV nm -gU "$PKG/lib/libintl.8.dylib"
