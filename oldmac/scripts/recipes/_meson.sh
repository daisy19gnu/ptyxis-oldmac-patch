# meson のパッケージで共通の手順。recipe から `. "$R/scripts/recipes/_meson.sh"; meson_pkg <オプション>...` で使う。
# --wrap-mode=nofallback: 依存は prefix/ のものだけを使い、subproject を取りに行かない
# -I/-L prefix: meson の dependency('intl') などは pkg-config を使わずコンパイラの既定の場所だけを探す
#   (2026-12-12 GLib で "Dependency 'intl' is required but not found")。prefix/ を既定の場所に加える
# EXTRA_CPPFLAGS: recipe ごとに足すプリプロセッサの指定
# MESON_LIBRARY: 作るライブラリの種類 (既定 shared。static にすると静的ライブラリ)
# -rpath prefix/lib: macOS の meson は @rpath で参照するので、prefix/lib のリンク経由で見つけさせる
meson_pkg() {
  local inc="-I$R/prefix/include${BASEP:+ -I$BASEP/include} $OLDMAC_CPPFLAGS ${EXTRA_CPPFLAGS:-}"
  local lnk="-L$R/prefix/lib -Wl,-rpath,$R/prefix/lib${BASEP:+ -L$BASEP/lib -Wl,-rpath,$BASEP/lib}"
  $S setup-$NV meson setup _build --prefix="$PKG" --buildtype=release --default-library="${MESON_LIBRARY:-shared}" \
    --wrap-mode=nofallback \
    -Dc_args="$inc" -Dcpp_args="$inc" -Dobjc_args="$inc" \
    -Dc_link_args="$lnk" -Dcpp_link_args="$lnk" -Dobjc_link_args="$lnk" "$@"
  $S compile-$NV ninja -C _build -j"$JOBS"
  $S install-$NV ninja -C _build install
}
