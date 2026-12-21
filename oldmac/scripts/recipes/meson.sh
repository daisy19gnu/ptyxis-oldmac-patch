# meson: Python のスクリプトなのでビルドは無い。ツリーを pkgs/ に置き、bin/meson から呼ぶ
mkdir -p "$PKG/lib" "$PKG/bin"
cp -R . "$PKG/lib/meson"
printf '#!/bin/sh\nPYTHONDONTWRITEBYTECODE=1 exec "%s/prefix/bin/python3" "%s/lib/meson/meson.py" "$@"\n' "$R" "$PKG" > "$PKG/bin/meson"
chmod +x "$PKG/bin/meson"
$S version-$NV "$PKG/bin/meson" --version
