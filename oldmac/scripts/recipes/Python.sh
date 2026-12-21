# Python: 最小構成。ensurepip なし
# --with-openssl: configure は /usr/local なども自分で探し、別ユーザーの Homebrew の OpenSSL を拾う (2026-12-12 実測)。
# OpenSSL の無い prefix/ を指定して _ssl・_hashlib を作らない (meson には不要)
$S configure-$NV ./configure --prefix="$PKG" --without-ensurepip --with-openssl="$R/prefix"
$S make-$NV make -j"$JOBS"
$S install-$NV make install
$S version-$NV "$PKG/bin/python3" -VV
