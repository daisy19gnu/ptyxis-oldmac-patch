. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dtests=false -Dinstalled_tests=false -Dintrospection=disabled -Ddocumentation=false \
  -Dman-pages=disabled -Dsysprof=disabled -Dlibelf=disabled -Ddtrace=disabled -Dsystemtap=disabled -Dnls=disabled
