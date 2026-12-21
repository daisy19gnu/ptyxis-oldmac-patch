#!/usr/bin/env python3
"""pkg.py — パッケージごとのディレクトリを prefix/ にシンボリックリンクで見せる (GNU Stow 方式)

  pkg.py link   <名前-版>   pkgs/<名前-版>/ の全ファイルを prefix/ に相対リンクで張る
  pkg.py unlink <名前-版>   prefix/ から pkgs/<名前-版>/ を指すリンクを外し、空になったディレクトリを消す
  pkg.py remove <名前-版>   unlink してから pkgs/<名前-版>/ を消す (アンインストール)
  pkg.py list               パッケージと、リンクされているかを一覧する
  pkg.py check              prefix/ の切れたリンク・管理外のファイルを報告する (あれば rc=1)

ルート (pkgs/ と prefix/ の親) は既定でこのスクリプトの 1 つ上。環境変数 OLDMAC_ROOT で変えられる。
link は先に全件を調べ、衝突 (管理外のファイル、他パッケージのリンク) が 1 件でもあれば何も張らずに rc=2。
"""
import os
import shutil
import sys

ROOT = os.environ.get("OLDMAC_ROOT") or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PKGS = os.path.join(ROOT, "pkgs")
PREFIX = os.path.join(ROOT, "prefix")


def die(msg, rc=1):
    print(f"pkg.py: {msg}", file=sys.stderr)
    sys.exit(rc)


def pkg_dir(name):
    if not name or "/" in name or name.startswith("."):
        die(f"不正なパッケージ名: {name!r}", 64)
    d = os.path.join(PKGS, name)
    return d


def files_of(d):
    """パッケージ内のファイルとシンボリックリンク (ディレクトリ以外) の相対パス"""
    out = []
    for base, dirs, files in os.walk(d):
        for n in dirs + files:
            p = os.path.join(base, n)
            if os.path.islink(p) or not os.path.isdir(p):
                out.append(os.path.relpath(p, d))
    return sorted(out)


def link_target(rel, d):
    dst = os.path.join(PREFIX, rel)
    return dst, os.path.relpath(os.path.join(d, rel), os.path.dirname(dst))


def owner_of(link_path):
    """prefix/ 内のリンクが指すパッケージ名 (管理外なら None)"""
    real = os.path.normpath(os.path.join(os.path.dirname(link_path), os.readlink(link_path)))
    rel = os.path.relpath(real, PKGS)
    return None if rel.startswith("..") else rel.split(os.sep)[0]


def cmd_link(name):
    d = pkg_dir(name)
    if not os.path.isdir(d):
        die(f"パッケージがありません: {d}")
    plan, conflicts = [], []
    for rel in files_of(d):
        dst, target = link_target(rel, d)
        parent = os.path.dirname(dst)
        # 途中のディレクトリがファイルやリンクなら衝突
        p = parent
        while p != PREFIX and len(p) > len(PREFIX):
            if os.path.lexists(p) and (os.path.islink(p) or not os.path.isdir(p)):
                conflicts.append(f"{os.path.relpath(p, PREFIX)}: ディレクトリの位置にファイルかリンクがある")
                break
            p = os.path.dirname(p)
        if os.path.islink(dst):
            if os.readlink(dst) == target:
                continue  # 張り済み
            conflicts.append(f"{rel}: 既に {owner_of(dst) or '管理外'} のリンクがある")
        elif os.path.lexists(dst):
            conflicts.append(f"{rel}: 管理外のファイルがある")
        else:
            plan.append((dst, target))
    if conflicts:
        for c in conflicts:
            print(f"衝突: {c}", file=sys.stderr)
        die(f"{len(conflicts)} 件の衝突。何も張っていません", 2)
    for dst, target in plan:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        os.symlink(target, dst)
    print(f"link {name}: {len(plan)} 件張った")


def cmd_unlink(name):
    pkg_dir(name)
    n = 0
    if os.path.isdir(PREFIX):
        for base, dirs, files in os.walk(PREFIX, topdown=False):
            for f in dirs + files:
                p = os.path.join(base, f)
                if os.path.islink(p) and owner_of(p) == name:
                    os.unlink(p)
                    n += 1
            if base != PREFIX and not os.listdir(base):
                os.rmdir(base)
    print(f"unlink {name}: {n} 件外した")


def cmd_remove(name):
    d = pkg_dir(name)
    cmd_unlink(name)
    if os.path.isdir(d):
        shutil.rmtree(d)
        print(f"remove {name}: {d} を消した")


def linked_counts():
    counts = {}
    if os.path.isdir(PREFIX):
        for base, dirs, files in os.walk(PREFIX):
            for f in dirs + files:
                p = os.path.join(base, f)
                if os.path.islink(p):
                    o = owner_of(p)
                    counts[o] = counts.get(o, 0) + 1
    return counts


def cmd_list():
    counts = linked_counts()
    names = sorted(os.listdir(PKGS)) if os.path.isdir(PKGS) else []
    for n in names:
        total = len(files_of(os.path.join(PKGS, n)))
        c = counts.get(n, 0)
        state = "linked" if c == total else ("partial" if c else "not linked")
        print(f"{n}\t{state}\t{c}/{total}")


def cmd_check():
    bad = 0
    if os.path.isdir(PREFIX):
        for base, dirs, files in os.walk(PREFIX):
            for f in dirs + files:
                p = os.path.join(base, f)
                rel = os.path.relpath(p, PREFIX)
                if os.path.islink(p):
                    if not os.path.exists(p):
                        print(f"切れたリンク: {rel}"); bad += 1
                    elif owner_of(p) is None:
                        print(f"管理外のリンク: {rel}"); bad += 1
                elif not os.path.isdir(p):
                    print(f"管理外のファイル: {rel}"); bad += 1
    print(f"check: 問題 {bad} 件")
    return 1 if bad else 0


def main(argv):
    if len(argv) < 2:
        die(__doc__.strip(), 64)
    c, args = argv[1], argv[2:]
    if c in ("link", "unlink", "remove") and len(args) == 1:
        {"link": cmd_link, "unlink": cmd_unlink, "remove": cmd_remove}[c](args[0])
        return 0
    if c == "list" and not args:
        cmd_list(); return 0
    if c == "check" and not args:
        return cmd_check()
    die(__doc__.strip(), 64)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
