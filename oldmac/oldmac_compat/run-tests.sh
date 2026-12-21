#!/usr/bin/env bash
# oldmac_compat の検査を対象の Mac で動かす (2026-12-13、v2 は 2026-12-14)。
# 使い方: oldmac_compat/run-tests.sh <ssh の接続先>   例: 10.11 の Mac (代わりの実装を通る) / 10.12 以降の Mac (OS の本物へ転送する)
# 対象の Mac の clang で、動作下限 10.11 としてコンパイルする。作業は対象の一時ディレクトリで行い、最後に消す。
# 終了コード: 検査の結果 (0 = 全部 PASS / 1 = FAIL あり)、3 = 前提条件エラー
set -uo pipefail
HOST=${1:?接続先を指定}
DIR=$(cd "$(dirname "$0")" && pwd)
# 1. Linux のビルド機で Chromium の clang + SDK (下限 10.11) でコンパイルし、付け替え漏れと weak 参照を見る (2026-12-14)。
#    対照: 付け替えなしの検査は「only available on macOS」のエラーが出ること。
SRC=${CHROMIUM_SRC:?CHROMIUM_SRC に Chromium のソースツリー (src) を設定する}
CL=$SRC/third_party/llvm-build/Release+Asserts/bin/clang
NM=$SRC/third_party/llvm-build/Release+Asserts/bin/llvm-nm
SDK=$(ls -d "$SRC"/build/mac_files/xcode_binaries/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX*.sdk 2>/dev/null | grep -v 'MacOSX.sdk$' | sort -V | tail -1)
[ -x "$CL" ] && [ -x "$NM" ] && [ -n "$SDK" ] || { echo "前提条件エラー: Chromium の clang / SDK が無い ($SRC)" >&2; exit 3; }
W=$(mktemp -d) || exit 3
trap 'rm -rf "$W"' EXIT
CF="--target=x86_64-apple-macos10.11 -isysroot $SDK -std=c11 -O2 -Wall -Wextra -Werror -Werror=unguarded-availability -Wno-unused-parameter -I$DIR"
echo "build: $("$CL" --version | head -1) / SDK $(basename "$SDK")"
ctl=$("$CL" $CF -DOLDMAC_COMPAT_H_ -c -o "$W/ctl.o" "$DIR/test_oldmac_compat.c" 2>&1 | grep -c 'only available on macOS')
[ "$ctl" -gt 0 ] || { echo "前提条件エラー: 対照 (付け替えなし) で可用性のエラーが出ない (検査が働いていない)" >&2; exit 3; }
# Chromium と同じく -fvisibility=hidden で作る (2026-12-17: これが無いと自前の clock_gettime が公開され、
#   試験の dlsym がそれを見つけて 10.11 でも path=real と表示していた)。
"$CL" $CF -fvisibility=hidden -c -o "$W/compat.o" "$DIR/oldmac_compat.c" || { echo "FAIL 実体のコンパイル"; exit 1; }
"$CL" $CF -include "$DIR/oldmac_compat.h" -c -o "$W/test.o" "$DIR/test_oldmac_compat.c" || { echo "FAIL 付け替え漏れ (可用性のエラー)"; exit 1; }
strong=$("$NM" -m "$W/compat.o" | grep '(undefined) external' | grep -cE '_(clock_gettime|getentropy|os_unfair_lock|mach_continuous_time)')
left=$("$NM" -u "$W/test.o" | grep -vE '^_oldmac_' | grep -cE '^_(clock_gettime|getentropy|os_unfair_lock|mach_continuous_time)')
echo "build: 対照のエラー $ctl 件 / 実体の強参照 $strong 件 (0 が正) / 検査に残った OS の名前 $left 件 (0 が正)"
[ "$strong" -eq 0 ] && [ "$left" -eq 0 ] || { echo "FAIL ビルド機の検査"; exit 1; }

# 2. ビルド機で実行ファイルまで作り (Chromium と同じ clang + LLD + SDK)、対象の Mac へ送って動かす。
#    対象の Mac の /usr/include は古い OS のもので os/lock.h 等が無いため、対象ではコンパイルしない (2026-12-14 実機で確認)。
"$CL" --target=x86_64-apple-macos10.11 -isysroot "$SDK" -fuse-ld=lld -o "$W/t" "$W/compat.o" "$W/test.o" || { echo "FAIL リンク"; exit 1; }
# 2026-12-16: clock_gettime は名前そのものを oldmac_compat.c で定義する (Rust の std がヘッダを通らずに参照するため)。
#   実行ファイルの中で定義され、libSystem への参照 (weak も含む) が残らないこと。
weak=$("$NM" -m "$W/t" | grep -cE 'weak external _(clock_gettime_nsec_np|getentropy|mach_continuous_time|os_unfair_lock_(lock|lock_with_options|trylock|unlock)) ')
cg_def=$("$NM" -m "$W/t" | grep -cE '\(__TEXT,__text\) .* _clock_gettime$')
cg_ref=$("$NM" -m "$W/t" | grep -cE '\(undefined\).* _clock_gettime ')
echo "build: 実行ファイルの OS の本物への weak 参照 $weak 件 (7 が正) / clock_gettime の定義 $cg_def 件 (1 が正)・未定義の参照 $cg_ref 件 (0 が正)"
[ "$weak" -eq 7 ] && [ "$cg_def" -eq 1 ] && [ "$cg_ref" -eq 0 ] || { echo "FAIL weak 参照の数 / clock_gettime の定義"; exit 1; }
timeout 300 ssh -o BatchMode=yes "$HOST" '
  set -u
  T=$(mktemp -d /tmp/oldmac_compat.XXXXXX) || exit 3
  trap "rm -rf $T" EXIT
  cat > $T/t || exit 3
  chmod +x $T/t
  echo "対象: $(sw_vers -productVersion) $(sw_vers -buildVersion)"
  $T/t' < "$W/t"
