#!/bin/bash
# setup-toolchain.sh: OS 自身の 10.11 のヘッダ・ライブラリだけを見るシステムルートと、xcrun を通らない道具の置き場を作る
#
# なぜ (2026-12-12 実測):
#  - 素の cc は /usr/local/include・/usr/local/lib を先に探し、別ユーザーの Homebrew の残りを拾う
#  - SDK 10.12 を使うと、configure が 10.12 の関数 (clock_gettime 等) を「ある」と判定し、10.11 で異常終了する
#    (Python の _freeze_module: "dyld: Symbol not found: _clock_gettime")
#  - xcrun は自作のシステムルートを SDK と認めない ("SDK ... cannot be located")
# そこで: sysroot/ に OS のヘッダ・ライブラリへのリンクだけを置き (usr/local は置かない)、
# toolbin/ にツールチェーンの実行ファイルを直接リンクして xcrun を通さない。SDKROOT=sysroot で使う。
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(env -u SDKROOT xcrun --find clang | xargs dirname)
rm -rf "$R/sysroot" "$R/toolbin"
mkdir -p "$R/sysroot/usr" "$R/sysroot/System/Library" "$R/toolbin"
ln -s /usr/include "$R/sysroot/usr/include"
ln -s /usr/lib "$R/sysroot/usr/lib"
ln -s /System/Library/Frameworks "$R/sysroot/System/Library/Frameworks"
for f in "$T"/*; do [ -x "$f" ] && [ ! -d "$f" ] && ln -s "$f" "$R/toolbin/$(basename "$f")"; done
# make など Developer/usr/bin の道具 (/usr/bin の同名のものは xcrun を通る入口)。ツールチェーン側を優先
DV=$(env -u SDKROOT xcrun --find make | xargs dirname)
for f in "$DV"/*; do [ -x "$f" ] && [ ! -d "$f" ] && [ ! -e "$R/toolbin/$(basename "$f")" ] && ln -s "$f" "$R/toolbin/$(basename "$f")"; done
for n in cc gcc; do ln -sf "$T/clang" "$R/toolbin/$n"; done
for n in c++ g++; do ln -sf "$T/clang++" "$R/toolbin/$n"; done
echo "toolchain: $T ($(ls "$R/toolbin" | wc -l | tr -d ' ') 個)"
