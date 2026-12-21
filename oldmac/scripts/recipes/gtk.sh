# GTK 4: macOS バックエンドだけ。メディア・印刷・Vulkan・文書・テストは外す (目的はウィンドウを出すこと)
# デモ (gtk4-widget-factory 等) はフェーズ 4 で入れる (docs/2026-12-13-gtk4-demos-design.md)
# -Dbuild-tests=false 等の名前は gtk-4.24.2 の meson.options で照合 (2026-12-12)
. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dmacos-backend=true -Dx11-backend=false -Dwayland-backend=false -Dbroadway-backend=false \
  -Dwin32-backend=false -Dandroid-backend=false \
  -Dmedia-gstreamer=disabled -Dprint-cpdb=disabled -Dprint-cups=disabled -Dvulkan=disabled \
  -Dcloudproviders=disabled -Dsysprof=disabled -Dtracker=disabled -Dcolord=disabled -Daccesskit=disabled \
  -Dintrospection=disabled -Ddocumentation=false -Dman-pages=false \
  -Dbuild-demos=true -Dbuild-testsuite=false -Dbuild-examples=false -Dbuild-tests=false
