# libxml2: librsvg 2.40 の依存 (フェーズ 5、docs/2026-12-13-librsvg-design.md)。OS の libxml2 (10.11 同梱の古い版) は使わない。
# 攻撃面を減らすため、使わない機能 (HTTP・Python・readline・ICU・zlib) は外す。SAX1 は librsvg 2.40 が
# startElement (SAX1 の形のコールバック) を使うので残す (rsvg-base.c:1045)。オプション名は 2.15.4 の meson_options.txt で照合 (2026-12-13)
. "$R/scripts/recipes/_meson.sh"
meson_pkg -Dpython=disabled -Ddocs=disabled -Dreadline=disabled -Dhistory=disabled -Dicu=disabled \
  -Dhttp=disabled -Dzlib=disabled -Dsax1=enabled
