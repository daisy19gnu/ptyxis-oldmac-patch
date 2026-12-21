# nettle: GnuTLS の暗号の実装。hogweed (公開鍵) のために gmp を使う。
# --enable-fat: AES-NI などを実行時に選ぶ (gmp と同じく、古い Mac でも動くように)
# gmp の場所は CPPFLAGS・LDFLAGS で渡す (nettle 4.0 は --with-include-path・--with-lib-path を
# 受け付けず、警告だけ出して無視する。2026-12-21 実測)
$S configure-$NV ./configure --prefix="$PKG" --enable-shared --disable-static --enable-fat \
  --disable-openssl --disable-documentation \
  CPPFLAGS="$CPPFLAGS -I$R/prefix/include" LDFLAGS="-L$R/prefix/lib"
$S make-$NV make -j"$JOBS"
$S install-$NV make install
# gmp が見つからないと hogweed を作らずに成功する。GnuTLS は hogweed が要るので、ここで止める
$S hogweed-$NV test -f "$PKG/lib/pkgconfig/hogweed.pc"
