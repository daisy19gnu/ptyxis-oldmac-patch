#!/usr/bin/env python3
"""weakcheck.py <ファイルかディレクトリ>...   (10.11 の Mac で、ビルドした Python で実行する)

Mach-O が弱参照 (weak import) しているシンボルを `nm -m -u` で列挙し、
**いま動いている OS の上で** 参照先のライブラリを dlopen して dlsym し、存在するかを確かめる。
SDK 10.12 で 10.11 向けにビルドすると、10.12 以降の API は弱参照になりビルドは通るが、
10.11 で呼ぶと NULL を呼んで異常終了する。それを実行前に見つけるための検査。

rc=0: 弱参照はすべて解決できた / rc=1: 解決できない弱参照がある / rc=2: 検査できなかった
"""
import ctypes
import os
import re
import subprocess
import sys

RTLD_NOW = 0x2
RTLD_GLOBAL = 0x8
LINE = re.compile(r"^\s*\(undefined\) (weak )?external (\S+) \(from (\S+)\)")


def is_macho(path):
    try:
        with open(path, "rb") as f:
            m = f.read(4)
    except OSError:
        return False
    return m in (b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe")


def install_names(path):
    """otool -L の結果: 依存ライブラリのパス (最初の行は自分自身の install_name のことがある)"""
    out = subprocess.run(["otool", "-L", path], capture_output=True, text=True).stdout
    return [l.strip().split(" (")[0] for l in out.splitlines()[1:]]


def weak_imports(path):
    out = subprocess.run(["nm", "-m", "-u", path], capture_output=True, text=True)
    if out.returncode != 0:
        return None
    res = []
    for l in out.stdout.splitlines():
        m = LINE.match(l)
        if m and m.group(1):
            res.append((m.group(2), m.group(3)))
    return res


def resolve(lib_short, deps):
    """nm の (from X) は短い名前。依存一覧から該当するパスを探す"""
    for d in deps:
        base = os.path.basename(d)
        if base == lib_short or base.split(".")[0] == lib_short or ("/" + lib_short + ".framework/") in d:
            return d
    return None


def main(args):
    if not args:
        print(__doc__)
        return 2
    files = []
    for a in args:
        if os.path.isdir(a):
            for base, _, names in os.walk(a):
                for n in names:
                    p = os.path.join(base, n)
                    if not os.path.islink(p) and is_macho(p):
                        files.append(p)
        elif is_macho(a):
            files.append(a)
    missing, checked, nfiles = [], 0, 0
    handles = {}
    for f in sorted(files):
        w = weak_imports(f)
        if w is None:
            print(f"検査できない: {f}", file=sys.stderr)
            return 2
        if not w:
            continue
        nfiles += 1
        deps = install_names(f)
        for sym, lib in w:
            checked += 1
            path = resolve(lib, deps)
            if path is None:
                missing.append((f, sym, lib, "参照先のライブラリが特定できない"))
                continue
            if path not in handles:
                try:
                    handles[path] = ctypes.CDLL(path, mode=RTLD_NOW | RTLD_GLOBAL)
                except OSError as e:
                    handles[path] = None
                    missing.append((f, sym, lib, f"dlopen 失敗: {e}"))
                    continue
            h = handles[path]
            if h is None:
                continue
            name = sym[1:] if sym.startswith("_") else sym
            try:
                getattr(h, name)
            except AttributeError:
                missing.append((f, sym, lib, "この OS に無い"))
    for f, sym, lib, why in missing:
        print(f"MISSING: {sym} (from {lib}) in {f}: {why}")
    print(f"weakcheck: Mach-O {len(files)} 件、弱参照を持つもの {nfiles} 件、弱参照 {checked} 件、解決できない {len(missing)} 件")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
