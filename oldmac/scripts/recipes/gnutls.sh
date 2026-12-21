# GnuTLS: VTE がスクロールバックをディスクに書くときの暗号化に使う (無いと VTE は端末に警告を出し、
# 平文で書く)。VTE が使うのは共通鍵の暗号だけなので、通信のための部品 (p11-kit・IDN・証明書の
# 圧縮・TPM・DANE) と道具は作らない。libunistring は同梱のものを使う
$S configure-$NV ./configure --prefix="$PKG" --enable-shared --disable-static \
  --with-included-unistring --without-p11-kit --without-idn --without-zlib --without-brotli --without-zstd \
  --without-tpm --without-tpm2 --disable-libdane --disable-tools --disable-doc --disable-tests \
  --disable-guile --disable-cxx --disable-nls --disable-valgrind-tests \
  GMP_CFLAGS="-I$R/prefix/include" GMP_LIBS="-L$R/prefix/lib -lgmp"
$S make-$NV make -j"$JOBS"
$S install-$NV make install
