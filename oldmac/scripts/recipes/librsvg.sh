# librsvg 2.40 (C で書かれた最後の系列)。gdk-pixbuf の SVG のローダーと rsvg-convert を作る。
# 既知の脆弱性の修正は patches/librsvg-2.40.21/ (docs/2026-12-13-librsvg-design.md)
# ローダーはこのパッケージの中に入れる。loaders.cache もこのパッケージが持ち、中のパスは prefix/ 経由にする
# (gdk-pixbuf はパッチで prefix/lib の loaders.cache を読む)
LDIR=lib/gdk-pixbuf-2.0/2.10.0
# glib の .pc が -lintl (prefix/ の proxy-libintl) を要求する。meson で作ったライブラリは @rpath で参照される
export LDFLAGS="-L$R/prefix/lib -Wl,-rpath,$R/prefix/lib" CPPFLAGS="$CPPFLAGS -I$R/prefix/include"
$S configure-$NV ./configure --prefix="$PKG" --disable-static --disable-introspection --disable-vala \
  --disable-gtk-doc --enable-pixbuf-loader --disable-Bsymbolic
$S make-$NV make -j"$JOBS"
$S install-$NV make install gdk_pixbuf_moduledir="$PKG/$LDIR/loaders" gdk_pixbuf_cache_file="$PKG/$LDIR/loaders.cache.unused"
rm -f "$PKG/$LDIR/loaders.cache.unused"
$S loaders-cache-$NV sh -c "gdk-pixbuf-query-loaders '$PKG/$LDIR/loaders/libpixbufloader-svg.so' | sed 's|$PKG/|$R/prefix/|' > '$PKG/$LDIR/loaders.cache'"
