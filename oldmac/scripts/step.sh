#!/bin/bash
# step.sh <名前> <コマンド...>
# 1 段階を実行し、logs/NNN-<名前>.log に日時・cwd・コマンド・出力全文・終了コードを残す。
# 終了コードはコマンドのものをそのまま返す (パイプで消さない)。
# El Capitan の /bin/bash 3.2 で動くこと。
set -u
if [ $# -lt 2 ]; then echo "usage: step.sh <name> <command...>" >&2; exit 64; fi
name=$1; shift
root=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$root/logs"
n=$(ls "$root/logs" | grep -c '^[0-9][0-9][0-9]-' || true)
log=$(printf '%s/logs/%03d-%s.log' "$root" $((n + 1)) "$name")
{
  echo "# step: $name"
  echo "# date: $(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo "# host: $(hostname) / $(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))"
  echo "# cwd:  $(pwd)"
  printf '# cmd: '; printf '%q ' "$@"; echo
  echo "# df before: $(df -h / | tail -1)"
  echo "# ---- output ----"
} > "$log"
start=$(date +%s)
"$@" >> "$log" 2>&1
rc=$?
end=$(date +%s)
{
  echo "# ---- end ----"
  echo "# df after:  $(df -h / | tail -1)"
  echo "# elapsed: $((end - start))s"
  echo "rc=$rc"
} >> "$log"
echo "[$name] rc=$rc ($((end - start))s) -> $log"
exit $rc
