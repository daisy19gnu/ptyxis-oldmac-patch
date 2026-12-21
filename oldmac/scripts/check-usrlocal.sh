#!/bin/bash
# check-usrlocal.sh <ディレクトリ>: 配下の Mach-O が /usr/local (別ユーザーの Homebrew の残り) を参照していたら rc=1
set -u
[ -d "${1:-}" ] || { echo "usage: check-usrlocal.sh <dir>" >&2; exit 64; }
n=0; bad=0
while IFS= read -r f; do
  refs=$(otool -L "$f" 2>/dev/null | tail -n +2 | grep -E '^[[:space:]]+/usr/local/') || continue
  echo "$f"; echo "$refs"; bad=$((bad + 1))
done < <(find "$1" -type f \( -perm -u+x -o -name '*.dylib' -o -name '*.so' \))
echo "check-usrlocal: /usr/local を参照するファイル $bad 件"
[ $bad -eq 0 ]
