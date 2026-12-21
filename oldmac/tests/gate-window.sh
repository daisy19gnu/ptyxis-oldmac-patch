#!/bin/bash
# gate-window.sh <検査する .app> [待つ秒 (既定 5)]
# 10.11 の Mac の GUI セッションで .app を起動し、gatehelper にウィンドウを判定させる。
# 終了コードは gatehelper の判定 (0=PASS, 3=前提条件エラー, 10/11/12/13=FAIL)。
# 撮影は tests/out/<アプリ名>.png、判定は同 .png.txt に残る。
set -u
[ $# -ge 1 ] || { echo "usage: gate-window.sh <app> [wait]" >&2; exit 64; }
APP=${1%/}; WAIT=${2:-5}
HERE=$(cd "$(dirname "$0")" && pwd)
HELPER=$HERE/gate-window/gatehelper.app
[ -d "$HELPER" ] || { echo "gatehelper.app がありません (tests/gate-window で make)" >&2; exit 64; }
[ -d "$APP" ] || { echo "$APP がありません" >&2; exit 64; }
EXE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")
NAME=$(basename "$APP" .app)
mkdir -p "$HERE/out"
OUT=$HERE/out/$NAME.png
rm -f "$OUT" "$OUT.txt"

# 既に同名の実行ファイルが動いていたら、どれが今回の起動か分からないので止める
if pgrep -x "$EXE" >/dev/null; then echo "前提条件エラー: $EXE が既に動いている" >&2; exit 3; fi

open -n "$APP"
pid=
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  pid=$(pgrep -nx "$EXE") && break
  sleep 0.25
done
if [ -z "$pid" ]; then
  # 起動直後に終了した場合もここに来る。gatehelper には存在しない pid を渡して rc=10 を得る
  pid=999999
fi

open -W -n "$HELPER" --args "$pid" "$WAIT" "$OUT"
[ "$pid" != 999999 ] && kill "$pid" 2>/dev/null

if [ ! -f "$OUT.txt" ]; then echo "判定結果がありません (gatehelper が起動しなかった)" >&2; exit 13; fi
cat "$OUT.txt"
rc=$(sed -n 's/^rc=\([0-9]*\).*/\1/p' "$OUT.txt")
exit "${rc:-13}"
