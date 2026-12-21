$S configure-$NV ./configure --prefix="$PKG" --disable-static
$S make-$NV make -j"$JOBS"
$S install-$NV make install
