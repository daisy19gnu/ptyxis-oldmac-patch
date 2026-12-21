# ninja: configure.py --bootstrap で自分自身をビルドする (C++ と python3 が要る)
$S bootstrap-$NV python3 configure.py --bootstrap
mkdir -p "$PKG/bin"
cp ninja "$PKG/bin/ninja"
$S version-$NV "$PKG/bin/ninja" --version
