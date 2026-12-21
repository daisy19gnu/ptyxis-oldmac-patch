$S configure-$NV ./configure --prefix="$PKG" --disable-static --disable-docs
$S make-$NV make -j"$JOBS"
$S install-$NV make install
