# libcroco: librsvg 2.40 の CSS の解析 (<style> 要素・xml-stylesheet・@import) に使われる。上流は保守終了 (Archive)。
# 既知の脆弱性の修正は patches/libcroco-0.6.13/ (docs/2026-12-13-librsvg-design.md)
# glib の .pc が -lintl (prefix/ の proxy-libintl) を要求する。meson で作ったライブラリは @rpath で参照される
export LDFLAGS="-L$R/prefix/lib -Wl,-rpath,$R/prefix/lib" CPPFLAGS="$CPPFLAGS -I$R/prefix/include"
$S configure-$NV ./configure --prefix="$PKG" --disable-static --disable-gtk-doc --disable-Bsymbolic  # macOS の ld に -Bsymbolic は無い
$S make-$NV make -j"$JOBS"
$S install-$NV make install
