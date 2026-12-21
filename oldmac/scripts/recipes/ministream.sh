# ministream: libadwaita 1.10 が静的に取り込む (libadwaita の meson.build が default_library=static で求める)。
# 10.11 の Mac はネットから wrap を取れないので、subproject ではなく別のパッケージとして作り、pkg-config で見つけさせる
MESON_LIBRARY=static
. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dintrospection=disabled -Das-compare=disabled -Dtests=false -Dinstall-profile=default
