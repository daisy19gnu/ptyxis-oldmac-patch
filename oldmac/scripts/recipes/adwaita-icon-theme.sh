# adwaita-icon-theme: GTK の既定のアイコンテーマ。oldmac-build の prefix には hicolor しか無く、
# Ptyxis が使うアイコンのうち 8 個 (tab-new-symbolic ほか) が見つからず、欠けた絵で表示された
# (tests/check-icons.sh、2026-12-22)。データだけのパッケージで、コンパイラを使わないので、
# _meson.sh (コンパイラのオプションを渡す) を使わずに meson を直接呼ぶ。カーソルは上流が入れない
$S setup-$NV meson setup _build --prefix="$PKG"
$S install-$NV meson install -C _build
