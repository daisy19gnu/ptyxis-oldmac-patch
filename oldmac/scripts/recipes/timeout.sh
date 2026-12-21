# timeout: tools/timeout/ (このリポジトリで書いた。OS X 10.11 に timeout(1) が無いため)
$S make-$NV make PKG="$PKG" install
$S test-$NV "$R/tests/test_timeout.sh" "$PKG/bin/timeout"
