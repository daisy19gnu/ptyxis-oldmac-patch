# gdk-pixbuf: 読み込みは組み込み (png・jpeg・tiff・gif)。SVG のローダーは librsvg のパッケージが持つ
# (patches/gdk-pixbuf-2.43.3/0001 で、外部のローダーの一覧を共有の prefix/lib から読む)
. "$R/scripts/recipes/_meson.sh"
EXTRA_CPPFLAGS=-DOLDMAC_SHARED_LOADERS meson_pkg -Dpng=enabled -Djpeg=enabled -Dtiff=enabled -Dgif=enabled -Dglycin=disabled -Dothers=disabled -Dbuiltin_loaders=all -Dintrospection=disabled -Ddocumentation=false -Dman=false -Dtests=false -Dinstalled_tests=false -Dthumbnailer=disabled
# インストール時に作られる一覧 (組み込みだけなので中身は空) は持たない。共有の一覧と衝突するため
rm -f "$PKG/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache"
