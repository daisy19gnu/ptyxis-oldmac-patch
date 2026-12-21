# lz4: VTE が必須とする。meson のビルド定義は build/meson にある。ライブラリだけを作る
cd build/meson
. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dprograms=false -Dtests=false -Dexamples=false -Dcontrib=false
