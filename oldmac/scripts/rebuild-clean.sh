#!/bin/bash
# 2026-12-12: SDKROOT 無しでビルドしたパッケージを、SDKROOT と検査付きでビルドし直す (1 回限りの手順。記録として残す)
set -u
R=$(cd "$(dirname "$0")/.." && pwd); cd "$R"
OLD=$R/tmp/python-old
"$R/prefix/bin/python3" scripts/pkg.py unlink python-3.15.3 || exit 1
rm -rf "$OLD"; mv pkgs/python-3.15.3 "$OLD" || exit 1
TOOL_PY=$OLD/bin/python3 scripts/build.sh Python-3.15.3 || { echo "REBUILD-STOP Python"; exit 1; }
for nv in ninja-1.13.2 pkgconf-3.0.11 pcre2-10.46 libffi-3.5.2 proxy-libintl-0.5; do
  prefix/bin/python3 scripts/pkg.py remove "$nv"
done
scripts/chain.sh ninja-1.13.2 pkgconf-3.0.11 pcre2-10.46 libffi-3.5.2 proxy-libintl-0.5 || { echo "REBUILD-STOP chain"; exit 1; }
rm -rf "$OLD"
prefix/bin/python3 scripts/pkg.py check && prefix/bin/python3 scripts/pkg.py list
scripts/check-usrlocal.sh pkgs | tail -1
prefix/bin/python3 scripts/weakcheck.py pkgs | tail -1
echo REBUILD-DONE
