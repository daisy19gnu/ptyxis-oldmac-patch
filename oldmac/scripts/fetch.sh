#!/bin/bash
# fetch.sh <名前-版>...   (Linux のビルド機で実行)
# sources.tsv の行 (名前-版 / URL / SHA-256 / 照合の根拠) に従って取得し、照合してから 10.11 の Mac の src/ へ送る。
# SHA-256 欄が "-" の行は、取得して値を表示し rc=2 で止まる (値を確かめて sources.tsv に書いてから再実行)。
# 取得物は ~/oldmac-build/.cache/ に置く (git 管理外)。
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
TSV=${OLDMAC_SOURCES:-$R/sources.tsv}
# OLDMAC_REMOTE_DIR: 送り先 (Mac のホームからの相対パス。既定は oldmac-build)
RDIR=${OLDMAC_REMOTE_DIR:-oldmac-build}
CACHE=$R/.cache
HOST=${OLDMAC_HOST:?OLDMAC_HOST に 10.11 の Mac の ssh の接続先を設定する}
mkdir -p "$CACHE"
[ $# -ge 1 ] || { echo "usage: fetch.sh <名前-版>..." >&2; exit 64; }
rc=0
for name in "$@"; do
  line=$(awk -F'\t' -v n="$name" '$1==n' "$TSV")
  [ -n "$line" ] || { echo "$name: sources.tsv に無い" >&2; rc=1; continue; }
  url=$(cut -f2 <<<"$line"); want=$(cut -f3 <<<"$line")
  case $name:$url in *.overlay:*) ext=zip;; *:*.tar.gz) ext=tar.gz;; *:*.tar.xz) ext=tar.xz;; *:*.tar.bz2) ext=tar.bz2;; *:*.tgz) ext=tar.gz;; *:*.zip) ext=zip;; *) echo "$name: 拡張子が不明 $url" >&2; rc=1; continue;; esac
  file=$CACHE/$name.$ext
  [ -f "$file" ] || curl -sfL -o "$file.part" "$url" && { [ -f "$file" ] || mv "$file.part" "$file"; } \
    || { echo "$name: 取得失敗 $url" >&2; rm -f "$file.part"; rc=1; continue; }
  got=$(sha256sum "$file" | cut -d' ' -f1)
  if [ "$want" = - ]; then
    echo "$name: SHA-256 未登録。取得した値 = $got  (確かめて sources.tsv に書くこと)" >&2; rc=2; continue
  fi
  [ "$got" = "$want" ] || { echo "$name: SHA-256 不一致 (期待 $want / 実際 $got)" >&2; rc=1; continue; }
  scp -q "$file" "$HOST:$RDIR/src/" || { echo "$name: 送信失敗" >&2; rc=1; continue; }
  remote=$(ssh -o BatchMode=yes "$HOST" "shasum -a 256 ~/$RDIR/src/$(basename "$file")" | cut -d' ' -f1)
  [ "$remote" = "$want" ] && echo "$name: OK ($(basename "$file"))" || { echo "$name: 送信後の SHA-256 不一致" >&2; rc=1; }
done
exit $rc
