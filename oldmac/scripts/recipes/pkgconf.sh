# pkgconf: 既定の検索先は prefix/ だけにする。pkg-config の名前でも呼べるようリンクを置く
$S configure-$NV ./configure --prefix="$PKG" \
  --with-pkg-config-dir="$R/prefix/lib/pkgconfig:$R/prefix/share/pkgconfig" \
  --with-system-libdir=/usr/lib --with-system-includedir=/usr/include
$S make-$NV make -j"$JOBS"
$S install-$NV make install
ln -s pkgconf "$PKG/bin/pkg-config"
$S version-$NV "$PKG/bin/pkg-config" --version
