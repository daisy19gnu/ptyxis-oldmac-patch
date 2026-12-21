#!/bin/bash
# check-objc-warnings.sh <ログ>...: 10.11 に無い ObjC のメソッドを呼んでいる警告がログに在れば rc=1
# なぜ: clang 8 は宣言の無いメソッドの呼び出しを警告だけで通す。実行時に "unrecognized selector" で異常終了する。
#  - "instance/class method '...' not found (return type defaults to 'id')"  ← -Werror=objc-method-access でも止まる
#  - "'NSScreen' may not respond to 'localizedName'"  ← 警告グループが無く -Werror にできない (2026-12-12 実測)
# 戻り値: 0 なし / 1 在る / 64 引数なし
[ $# -ge 1 ] || { echo "使い方: $0 <ログ>..." >&2; exit 64; }
pat="may not respond to|method '[-+][^']*' not found|not found \(return type defaults"
hits=$(grep -hE "$pat" "$@" 2>/dev/null | sed -E 's/^(\.\.\/)+//' | sort -u)
if [ -n "$hits" ]; then
  echo "$hits"
  echo "check-objc-warnings: 10.11 に無い ObjC メソッドの呼び出し $(printf '%s\n' "$hits" | wc -l | tr -d ' ') 件"
  exit 1
fi
echo "check-objc-warnings: なし ($# ログ)"
