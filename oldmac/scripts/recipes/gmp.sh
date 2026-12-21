# gmp: nettle の公開鍵の処理 (hogweed) が使う。GnuTLS -> VTE のスクロールバックの暗号化のため。
# --enable-fat: CPU 向けのコードを実行時に選ぶ。無いとビルドした Mac の CPU に合わせて作られ、
# 10.11 が動く古い Mac (Core 2) で使えない命令が入りうる
$S configure-$NV ./configure --prefix="$PKG" --enable-shared --disable-static --enable-fat --disable-cxx
$S make-$NV make -j"$JOBS"
$S install-$NV make install
