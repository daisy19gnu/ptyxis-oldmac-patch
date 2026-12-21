#!/bin/bash
# make-rpath-bundle.sh <元 prefix> <出力ディレクトリ>
#
# 目的 (2026-12-14、BlinkGTK-OldMac の依頼 REQ-20261214-001):
#   10.11 向け GTK4 一式の dylib の install name と依存先を @rpath/<ファイル名> に書き換えた「配れる写し」を作る。
#   再ビルドはしない (install name の後処理のみ)。元の prefix は変更しない (読むだけ)。
#
# なぜ後処理でよいか: dylib の install name は今すべて絶対パス
#   (例 /Users/<user>/oldmac-build/pkgs/cairo-1.18.2/lib/libcairo-script-interpreter.2.dylib、最長 83 文字)。
#   @rpath/<ファイル名> はこれより短いので、install_name_tool は余白 (headerpad) を要さない。
#
# 入れるもの (配布に要る実行時ファイル。2026-12-14 実機 prefix で確認):
#   - lib/*.dylib (72 個)
#   - lib/gdk-pixbuf-2.0/<ver>/loaders/*.so と loaders.cache (SVG ローダー)
#   - share/glib-2.0/schemas/gschemas.compiled (GSettings)
#   - share/icons/hicolor (既定のアイコン。--no-icons で省ける)
#   入れないもの: lib/python3* (ビルド時依存)、GIO モジュール (無し)、immodule cache (無し)、fontconfig (macOS は CoreText)。
#
# ツール: otool/install_name_tool (macOS) か llvm-otool/llvm-install-name-tool (Linux) を自動で選ぶ。
#   OTOOL / INSTALL_NAME_TOOL を環境変数で明示もできる。
#
# loaders.cache の注意: この gdk-pixbuf は relocatable 無効でビルドしている (recipe の既定)。
#   そのため cache 内のローダーのパスは絶対でなければ解決されない。このスクリプトは「出力先の絶対パス」で
#   cache を作る。配布先で別の場所へ置くときは、置いた先で scripts/regen-loaders-cache.sh を実行して作り直すこと
#   (または実行時に GDK_PIXBUF_MODULE_FILE で作り直した cache を指す)。
#
# 戻り値: 0 成功 / 2 使い方・前提 / 1 書き換えに失敗 (検証で絶対パスが残った等)
set -u
SRC=${1:-}; DEST=${2:-}
NO_ICONS=0; for a in "$@"; do [ "$a" = --no-icons ] && NO_ICONS=1; done
[ -n "$SRC" ] && [ -n "$DEST" ] || { echo "使い方: $0 <元 prefix> <出力ディレクトリ> [--no-icons]" >&2; exit 2; }
[ -d "$SRC/lib" ] || { echo "前提エラー: $SRC/lib が無い" >&2; exit 2; }
case "$DEST" in "$SRC"|"$SRC"/*) echo "前提エラー: 出力先を元 prefix の中にしない" >&2; exit 2;; esac

# ツールの検出
OTOOL=${OTOOL:-}; INT=${INSTALL_NAME_TOOL:-}
[ -n "$OTOOL" ] || OTOOL=$(command -v otool || command -v llvm-otool || true)
[ -n "$INT" ] || INT=$(command -v install_name_tool || command -v llvm-install-name-tool || true)
[ -n "$OTOOL" ] && [ -n "$INT" ] || { echo "前提エラー: otool/install_name_tool (または llvm 版) が要る" >&2; exit 2; }
echo "使うツール: OTOOL=$OTOOL INT=$INT"

BV=2.10.0  # gdk-pixbuf のバイナリ版 (lib/gdk-pixbuf-2.0/<ここ>)
LOADERDIR=lib/gdk-pixbuf-2.0/$BV/loaders

rm -rf "$DEST"; mkdir -p "$DEST/lib" "$DEST/$LOADERDIR" "$DEST/share/glib-2.0/schemas"

# 1. dylib を実体でコピー (prefix/lib は pkgs へのシンボリックリンクなので -L で実体を取る)。
#    版付きの別名 (libfoo.dylib → libfoo.N.dylib) はシンボリックリンクとして作り直す。
echo "dylib をコピー..."
for f in "$SRC"/lib/*.dylib; do
  [ -e "$f" ] || continue
  b=$(basename "$f")
  if [ -L "$f" ] && [ -f "$DEST/lib/$(basename "$(readlink "$f")")" ]; then
    ln -sf "$(basename "$(readlink "$f")")" "$DEST/lib/$b"
  else
    cp -L "$f" "$DEST/lib/$b"
  fi
done
# 取りこぼした版別名 (実体を先にコピーした後で張る)
for f in "$SRC"/lib/*.dylib; do
  [ -L "$f" ] || continue; b=$(basename "$f"); tgt=$(basename "$(readlink "$f")")
  [ -e "$DEST/lib/$b" ] || { [ -e "$DEST/lib/$tgt" ] && ln -sf "$tgt" "$DEST/lib/$b"; }
done

# 2. gdk-pixbuf のローダー
for f in "$SRC"/$LOADERDIR/*.so; do [ -e "$f" ] && cp -L "$f" "$DEST/$LOADERDIR/"; done

# 3. GSettings スキーマ
[ -f "$SRC/share/glib-2.0/schemas/gschemas.compiled" ] && \
  cp "$SRC/share/glib-2.0/schemas/gschemas.compiled" "$DEST/share/glib-2.0/schemas/"

# 4. アイコン (既定)
if [ "$NO_ICONS" = 0 ] && [ -d "$SRC/share/icons/hicolor" ]; then
  mkdir -p "$DEST/share/icons"; cp -R "$SRC/share/icons/hicolor" "$DEST/share/icons/"
fi

# 書き換え対象の Mach-O と、束ねたファイル名の集合
machos=""
for f in "$DEST"/lib/*.dylib "$DEST"/$LOADERDIR/*.so; do [ -f "$f" ] && [ ! -L "$f" ] && machos="$machos $f"; done
set_names=" "; for f in $machos; do set_names="$set_names$(basename "$f") "; done
in_set() { case "$set_names" in *" $1 "*) return 0;; *) return 1;; esac; }

# 5. install name と依存先を @rpath に書き換える
#    id (LC_ID_DYLIB) は dylib だけが持つ。ローダー (.so は MH_BUNDLE) は id を持たないので id は設定しない。
echo "install name を書き換え..."
for f in $machos; do
  b=$(basename "$f")
  case "$b" in *.dylib) "$INT" -id "@rpath/$b" "$f" 2>/dev/null;; esac
  # 依存先: otool -L の 2 行目以降。束ねた物だけ @rpath に。
  deps=$("$OTOOL" -L "$f" | sed -n '2,$p' | awk '{print $1}')
  for dep in $deps; do
    case "$dep" in @*) continue;; esac
    db=$(basename "$dep")
    if in_set "$db"; then "$INT" -change "$dep" "@rpath/$db" "$f" 2>/dev/null; fi
  done
done

# 6. loaders.cache を「出力先の絶対パス」で作り直す
QL="$SRC/bin/gdk-pixbuf-query-loaders"
if [ -x "$QL" ] && [ -n "$(ls "$DEST"/$LOADERDIR/*.so 2>/dev/null)" ]; then
  absdest=$(cd "$DEST" && pwd)
  # query-loaders は共有ライブラリの絶対パスを引数に取り、cache を標準出力に書く
  GDK_PIXBUF_MODULEDIR="$absdest/$LOADERDIR" "$QL" "$absdest"/$LOADERDIR/*.so > "$absdest/lib/gdk-pixbuf-2.0/$BV/loaders.cache" 2>/dev/null \
    && echo "loaders.cache を再生成 ($absdest 用)" \
    || echo "注意: loaders.cache を作れなかった (query-loaders の実行環境が要る。配布先で regen-loaders-cache.sh を使う)"
else
  echo "注意: $QL が無い/ローダー無し。loaders.cache は未生成 (配布先で regen-loaders-cache.sh を使う)"
fi

# 7. 検証: dylib の id が @rpath であること、束ねた物への依存に元の絶対パスが残っていないこと
#    (サブシェルのパイプラインを避け、素のループで bad/left を数える)
echo "検証..."
bad=0; left=0
for f in $machos; do
  b=$(basename "$f")
  case "$b" in *.dylib)
    idline=$("$OTOOL" -D "$f" | sed -n '2p')
    case "$idline" in @rpath/*) ;; *) echo "FAIL id が @rpath でない: $f ($idline)"; bad=1;; esac
    ;;
  esac
  deps=$("$OTOOL" -L "$f" | sed -n '2,$p' | awk '{print $1}')
  for dep in $deps; do
    case "$dep" in @*|/usr/lib/*|/System/*) continue;; esac
    db=$(basename "$dep")
    if in_set "$db"; then echo "FAIL 依存が絶対のまま: $f -> $dep"; left=$((left+1)); fi
  done
done
n_dylib=$(ls "$DEST"/lib/*.dylib 2>/dev/null | wc -l | tr -d ' ')
echo "----"
echo "出力: $DEST  dylib=$n_dylib  束ねた Mach-O への絶対参照の残り=$left"
[ "$left" = 0 ] && [ "$bad" = 0 ] && { echo "OK"; exit 0; } || { echo "FAIL (書き換え漏れ)"; exit 1; }
