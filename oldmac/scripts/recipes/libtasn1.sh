# libtasn1: GnuTLS が必須とする (同梱は無い)
$S configure-$NV ./configure --prefix="$PKG" --enable-shared --disable-static --disable-doc --disable-valgrind-tests
$S make-$NV make -j"$JOBS"
$S install-$NV make install
