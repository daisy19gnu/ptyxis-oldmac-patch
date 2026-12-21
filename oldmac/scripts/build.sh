#!/bin/bash
# build.sh <名前-版>   (10.11 の Mac で実行。切り離して動かすこと)
# src/<名前-版>.tar.* (無ければ tools/<名前>/) を build/ に展開 → patches/<名前-版>/*.patch を当てる → recipes/<名前>.sh を実行
# → pkg.py link → 成功したらビルドツリーを消す (KEEP_BUILD=1 なら残す)。
# recipe の中では $PKG (pkgs/<名前-版> の絶対パス)、$R、$S (step.sh)、$JOBS が使える。
# 最後に build/<名前-版>.result に "rc=N" を書く (待ち合わせ用)。
#
# 変種ビルド (2026-12-17): 同じソース・recipe でパッチの集合だけを変えた別の pkg を作るとき:
#   BASE_NV=gtk-4.24.2 NO_LINK=1 build.sh gtk-4.24.2-nsapp
#   - BASE_NV: ソース (src/<BASE_NV>.tar.*) と recipe (<名前>.sh) を基底の名前-版から引く。
#     パッチ (patches/<NV>/) と出力 (pkgs/<NV>) は NV (変種名) のまま。
#   - NO_LINK=1: pkg.py link を飛ばす (基底の pkg が既に prefix に link 済みだと同名で衝突するため)。
#     検査 1〜3 (usrlocal/weak/objc) は link の前なので、NO_LINK でも実行される。
set -u
[ $# -eq 1 ] || { echo "usage: build.sh <名前-版>" >&2; exit 64; }
NV=$1
BASE=${BASE_NV:-$NV}   # 変種ビルドのとき、ソースと recipe は基底の名前-版から引く
NAME=${BASE%-*}
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/scripts/step.sh
PKG=$R/pkgs/$NV
JOBS=${JOBS:-4}
RESULT=$R/build/$NV.result
# 道具として使う Python (pkg.py・weakcheck.py を動かす)。Python 自身を入れ直すときは TOOL_PY で別のものを渡す
# OLDMAC_BASE_PREFIX: 既にある 10.11 向けの prefix (GTK 一式・Python・meson など)。指定すると、道具と依存の
#   検索に加える (読むだけ。そこへは何も入れない)。このリポジトリの prefix/ が先に探される
BASEP=${OLDMAC_BASE_PREFIX:-}
PY=${TOOL_PY:-$R/prefix/bin/python3}
[ -x "$PY" ] || [ -z "$BASEP" ] || PY=$BASEP/bin/python3
export R S PKG JOBS NV BASEP
# OS 自身の 10.11 のヘッダ・ライブラリだけを見る (scripts/setup-toolchain.sh の説明を参照)。
# /usr/local (別ユーザーの Homebrew の残り) も SDK 10.12 も見ない。道具は xcrun を通さず toolbin/ から
# OLDMAC_BASE_PREFIX を指定し、ここに sysroot/toolbin が無いときは、その prefix の隣のものを使う
TC=$R
[ -d "$TC/sysroot" ] || [ -z "$BASEP" ] || TC=$(dirname "$BASEP")
[ -d "$TC/sysroot" ] && [ -d "$TC/toolbin" ] || { echo "sysroot/toolbin が無い (scripts/setup-toolchain.sh)" >&2; exit 64; }
export PATH=$R/prefix/bin${BASEP:+:$BASEP/bin}:$TC/toolbin:/usr/bin:/bin:/usr/sbin:/sbin
export SDKROOT=$TC/sysroot
export MACOSX_DEPLOYMENT_TARGET=10.11
# 10.11 の TargetConditionals.h に無く 10.12 の SDK から定義されたマクロを補う (2026-12-12 実測で差はこの 2 つ)。
# 無いと `#if TARGET_OS_OSX` が黙って偽になり、macOS 用の分岐を通らない
# (GLib: giomodule.c:1275 でモジュールの置き場所が NULL → "g_dir_open_with_errno: assertion 'path != NULL' failed")
# 10.12 で改名された AppKit の名前の対応表 (compat/oldmac-appkit-compat.h、tests/compat/test-appkit-names.sh で照合)
# -Werror=objc-method-access: 10.11 に無い ObjC のメソッドを呼ぶと clang 8 は警告だけで通し、実行時に
# "unrecognized selector" で異常終了する (GTK 4.24.2 の convertPointToScreen: が実例)。コンパイル時に止める
export OLDMAC_CPPFLAGS="-DTARGET_OS_OSX=1 -DTARGET_OS_BRIDGE=0 -include $R/compat/oldmac-appkit-compat.h -Werror=objc-method-access"
export CPPFLAGS="$OLDMAC_CPPFLAGS"
# 依存の検索は prefix/ だけ (/usr/local の Homebrew の残りを拾わない)
export PKG_CONFIG_PATH=$R/prefix/lib/pkgconfig:$R/prefix/share/pkgconfig${BASEP:+:$BASEP/lib/pkgconfig:$BASEP/share/pkgconfig}
export PKG_CONFIG_LIBDIR=$PKG_CONFIG_PATH
mkdir -p "$R/build"
rm -f "$RESULT"
done_rc() { echo "rc=$1 $2" > "$RESULT"; echo "[$NV] rc=$1 $2"; exit "$1"; }

recipe=$R/scripts/recipes/$NAME.sh
[ -f "$recipe" ] || done_rc 64 "recipe が無い: $recipe"
src=$(ls "$R"/src/"$BASE".tar.* 2>/dev/null | grep -v overlay | head -1)
# このリポジトリで書いた道具 (tools/<名前>/、例: timeout) は tar の代わりにそのディレクトリを使う
[ -n "$src" ] || [ -d "$R/tools/$NAME" ] || done_rc 64 "ソースが無い: src/$NV.tar.* も tools/$NAME/ も無い"
[ ! -e "$PKG" ] || done_rc 64 "既に $PKG がある (pkg.py remove $NV してから)"

B=$R/build/$NV
rm -rf "$B"; mkdir -p "$B"
if [ -n "$src" ]; then
  $S extract-$NV tar -xf "$src" -C "$B" --strip-components 1 || done_rc 1 "展開に失敗"
else
  $S copy-$NV cp -R "$R/tools/$NAME/." "$B/" || done_rc 1 "tools/$NAME の複写に失敗"
fi
cd "$B"
# wrapdb のオーバーレイ (meson のビルド定義だけを足す zip。コードは変えない) があれば上からかぶせる
if [ -f "$R/src/$BASE.overlay.zip" ]; then
  O=$R/build/$NV.overlay; rm -rf "$O"; mkdir -p "$O"
  $S overlay-$NV unzip -q -o "$R/src/$BASE.overlay.zip" -d "$O" || done_rc 1 "オーバーレイの展開に失敗"
  top=$(ls "$O"); cp -R "$O/$top/." "$B/" && rm -rf "$O"
fi
if [ -d "$R/patches/$NV" ]; then
  for p in "$R"/patches/"$NV"/*.patch; do
    patch -p1 --dry-run -s < "$p" >/dev/null || done_rc 1 "パッチが当たらない: $p"
  done
  for p in "$R"/patches/"$NV"/*.patch; do
    $S patch-$NV-$(basename "$p" .patch) patch -p1 -i "$p" || done_rc 1 "パッチ適用に失敗: $p"
  done
fi
# この回のログだけを検査 3 で見るための印 (logs/ は版をまたいで番号が続く)
STAMP=$R/build/$NV.start; touch "$STAMP"
( set -e; . "$recipe" ) || done_rc 1 "recipe が失敗 (logs/ の最後のログを見る)"
[ -d "$PKG" ] || done_rc 1 "recipe は成功したが $PKG ができていない"
# 検査 1: /usr/local (別ユーザーの Homebrew の残り) を参照する Mach-O が無いこと
$S gate-usrlocal-$NV "$R/scripts/check-usrlocal.sh" "$PKG" || done_rc 3 "/usr/local を参照している (logs の gate-usrlocal を見る)。リンクしていない"
# 検査 2: 弱参照がこの OS (10.11) で解決できること
$S gate-weak-$NV "$PY" "$R/scripts/weakcheck.py" "$PKG" || done_rc 3 "10.11 に無い API を弱参照している (logs の gate-weak を見る)。リンクしていない"
# 検査 3: 10.11 に無い ObjC メソッドの呼び出しの警告が、この回のビルドのログに無いこと
mylogs=$(find "$R/logs" -name "*-$NV.log" -newer "$STAMP" ! -name "*gate-*" | sort)
$S gate-objc-$NV "$R/scripts/check-objc-warnings.sh" $mylogs || done_rc 3 "10.11 に無い ObjC メソッドを呼んでいる (logs の gate-objc を見る)。リンクしていない"
rm -f "$STAMP"
if [ "${NO_LINK:-0}" = 1 ]; then
  echo "[$NV] NO_LINK=1 のため pkg.py link を飛ばす (prefix には入れない)"
else
  "$PY" "$R/scripts/pkg.py" link "$NV" || done_rc 2 "pkg.py link に失敗 (衝突)"
fi
cd "$R"
[ "${KEEP_BUILD:-0}" = 1 ] || rm -rf "$B"
done_rc 0 "OK"
