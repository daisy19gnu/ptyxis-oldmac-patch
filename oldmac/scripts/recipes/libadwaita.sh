# libadwaita: Ptyxis が必須とする。ministream は先に作ったパッケージを pkg-config で使う。
# スタイルシートは tarball に生成済みの gtk.css があるので sassc は要らない
. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dintrospection=disabled -Dvapi=false -Ddocumentation=false -Dgtk_doc=false \
  -Dtests=false -Dexamples=false
