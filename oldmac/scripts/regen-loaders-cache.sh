#!/bin/bash
# regen-loaders-cache.sh <バンドルのディレクトリ> [query-loaders のパス]
#
# 目的 (2026-12-14): @rpath 版バンドル (make-rpath-bundle.sh の出力) を別の場所へ置いたあと、
#   gdk-pixbuf の loaders.cache を「今の場所の絶対パス」で作り直す。
#   この gdk-pixbuf は relocatable 無効なので、cache 内のローダーのパスは絶対でなければ解決されない。
#
# query-loaders: 既定は PATH 上の gdk-pixbuf-query-loaders、無ければ第 2 引数で渡す。
#   配布先の mac に無ければ、oldmac-build の prefix/bin/gdk-pixbuf-query-loaders を持ち込んで渡す。
#
# 実行時に libblinkgtk を使うプロセスは、この cache を GDK_PIXBUF_MODULE_FILE で指すか、
#   バンドルを prefix と同じ構成で置いて既定の探索に任せる。
set -u
B=${1:-}; QL=${2:-}
[ -n "$B" ] || { echo "使い方: $0 <バンドルのディレクトリ> [query-loaders のパス]" >&2; exit 2; }
BV=2.10.0; LOADERDIR="$B/lib/gdk-pixbuf-2.0/$BV/loaders"
[ -d "$LOADERDIR" ] || { echo "前提エラー: $LOADERDIR が無い" >&2; exit 2; }
[ -n "$QL" ] || QL=$(command -v gdk-pixbuf-query-loaders || true)
[ -x "$QL" ] || { echo "前提エラー: gdk-pixbuf-query-loaders が要る (第 2 引数で渡す)" >&2; exit 2; }
ls "$LOADERDIR"/*.so >/dev/null 2>&1 || { echo "前提エラー: ローダー (*.so) が無い" >&2; exit 2; }

abs=$(cd "$B" && pwd)
out="$abs/lib/gdk-pixbuf-2.0/$BV/loaders.cache"
GDK_PIXBUF_MODULEDIR="$abs/lib/gdk-pixbuf-2.0/$BV/loaders" "$QL" "$abs"/lib/gdk-pixbuf-2.0/$BV/loaders/*.so > "$out" 2>/dev/null \
  || { echo "FAIL: query-loaders の実行に失敗" >&2; exit 1; }
n=$(grep -c '\.so"' "$out" 2>/dev/null || echo 0)
echo "OK: $out にローダー $n 件を記録 ($abs 用)"
