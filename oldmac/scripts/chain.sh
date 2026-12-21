#!/bin/bash
# chain.sh <名前-版>...  順にビルドし、最初の失敗で止まる。build/chain.out に経過を書く (切り離して実行する)
R=$(cd "$(dirname "$0")/.." && pwd)
for nv in "$@"; do
  if [ -d "$R/pkgs/$nv" ]; then echo "[$nv] 入っているので飛ばす"; continue; fi
  "$R/scripts/build.sh" "$nv" || { echo "CHAIN-STOP $nv"; exit 1; }
done
echo CHAIN-DONE
