# JSON-GLib: Ptyxis が必須とする。文書・型情報・検査は作らない
. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dintrospection=disabled -Ddocumentation=disabled -Dgtk_doc=disabled -Dman=false \
  -Dtests=false -Dconformance=false -Dinstalled_tests=false
