# 実装計画: Ptyxis の OldMac 版 (OS X 10.11 向け .dmg)

**目標:** 10.11 の Mac (OS X 10.11.6) で動く Ptyxis 50.1 を、ライブラリをすべて同梱した .dmg として作る。

**構成:** C の部分は 10.11 の Mac (clang 8) で oldmac-build と同じ仕組みでビルドし、VTE (C++20) は Linux のビルド機 (clang 23) で
10.11 向けにクロスコンパイルして渡す。.app は依存を @rpath で同梱し、検査で外部参照・10.11 に無いシンボル・起動・
シェルの動作・.dmg の中身を確かめる。

**道具:** bash、meson、ninja、clang 8 (10.11 の Mac)、clang 23 と ld64.lld (Linux のビルド機)、oldmac-build のスクリプト、hdiutil。

**設計書:** `docs/design/2026-12-20-oldmac-ptyxis-design.md`

## 全体の約束 (設計書より)

- 動作の下限は OS X 10.11。Info.plist の `LSMinimumSystemVersion` は `10.11`。
- 版はコードに書かない。上流の版は `oldmac-port/VERSION` から読む (macOS 版の `macos-port/VERSION` と同じ形)。
- 依存の版: libadwaita 1.10.0、VTE 0.84.3、JSON-GLib 1.10.8、Ptyxis 50.1 (2026-12-20 時点の最新の安定版)。
  lz4・simdutf・fmt・fast_float は、VTE 0.84.3 の subprojects が固定する版を使う。
- ソースは Linux のビルド機で取得し、`sources.tsv` に URL と SHA-256 を記録してから 10.11 の Mac へ送る。
- 改変はすべて `diff -u` で作ったパッチにする。手で直したツリーに頼らない。
- コミットは Sasaki Kenji 名義、AI の痕跡なし。push の前に、姉妹 port と同じ語で AI の痕跡を検索し 0 件であることを確かめる (語は git の管理外の作業メモに書き、リポジトリには書かない)。
- 次のことは、その都度 Lead の許可を得てから行う: GitHub のリポジトリ作成、push、Release の作成、写したスクリプトのライセンスの決定、
  10.11 の Mac の再起動、oldmac-build・BlinkGTK-OldMac のファイルの変更。
- 10.11 の Mac へは ssh で入る (接続先は環境変数 `OLDMAC_HOST`)。作業場所は `~/OldMac-Ptyxis` (Linux のビルド機の同名ディレクトリから rsync で送る)。
- 検査の終了コード: 0 = PASS、1 = FAIL、3 = 前提条件エラー (測れない。PASS にしない)。
- GUI セッションを使う検査と長いビルドの前に、10.11 の Mac で他のセッションの検査が動いていないかを確かめる。

## 注意して見る点 (どの検査も直接は試していない、利用者が当たりやすい条件)

1. **Homebrew や MacPorts が入った Mac**: `/usr/local/lib` や `/opt/local/lib` にある同名のライブラリを拾わないこと。
   → Task 3 の check-session で `DYLD_PRINT_LIBRARIES=1` の記録を取り、読み込んだ dylib が .app の中か `/usr/lib`・`/System` だけであることを確かめる。
2. **空白や日本語を含むフォルダに置いた .app** (例 `~/アプリ/My Apps/Ptyxis.app`): relocate の処理がパスを正しく扱うこと。
   → Task 9 の check-dmg で、この名前のフォルダへコピーして起動する。
3. **.dmg をマウントしたまま起動** (書き込めない場所): gdk-pixbuf の loaders.cache などを .app の中へ書こうとしないこと。
   → Task 9 の check-dmg で、マウントした .dmg の中の .app を直接起動する。
4. **GUI から起動したときのロケール**: 10.11 の Finder から起動すると `LANG` が無い。VTE が UTF-8 で動き、日本語が化けないこと。
   → Task 3 の check-session で `locale charmap` と、日本語の文字列を書いて読み戻した結果を記録して確かめる。
5. **日本語入力 (ことえり)**: macOS 版の preedit のパッチが 10.11 の入力メソッドでも動くこと。
   → Task 9 の最後に、macOS 版の `tests/preedit-harness.c` を 10.11 でビルドして動かす。動かせない場合は、Lead に目視で確かめてもらう項目として README に残す。

---

### Task 1: リポジトリの骨組みと、oldmac-build・oldmac_compat の写し

**Files:**
- Create: `oldmac-port/VERSION` (`50.1`)、`sources.tsv`、`.gitignore`
- Create: `oldmac/` (oldmac-build の `scripts/`・`scripts/recipes/`・`patches/`・`tests/gate-window/`・`tests/gate-window.sh`・`sources.tsv` の写し)
- Create: `oldmac/compat/` (`~/BlinkGTK-OldMac/oldmac_compat/` の `oldmac_compat.{c,h}`・`test_oldmac_compat.c`・`run-tests.sh`)
- Create: `oldmac/PROVENANCE.md` (写した元のパスと commit、写した日。oldmac_compat は git の外なので各ファイルの SHA-256)
- Create: `tests/lib.sh`、`tests/check-private.sh`

**Interfaces:**
- Produces: `tests/lib.sh` の `pass <説明>`・`fail <説明>`・`precond <説明>` (precond は終了コード 3 で終わる)、`finish` (FAIL が 1 つでもあれば 1)。
  以降の検査はすべてこれを使う。
- Produces: `tests/check-private.sh [パス...]`: 機械の名前 (一覧は `tests/check-private.sh` の中)、
  IPv4 アドレス、`/Users/<名前>`・`/home/<名前>`、メールアドレスを含む行を列挙する。見つかれば 1。

- [ ] Step 1: `tests/check-private.sh` を書き、`printf 'ssh <機械の名前>\n' > /tmp/x/a.sh` のような、わざと 1 行だけ含めたファイルで FAIL すること、空のディレクトリで PASS することを確かめる。
- [ ] Step 2: oldmac-build と oldmac_compat を写し、`PROVENANCE.md` を書く。元のファイルは変えない。
- [ ] Step 3: `tests/check-private.sh oldmac` を流す。Expected: FAIL (oldmac-build の場所を指す絶対パスと機械の名前が出る)。
- [ ] Step 4: 写しの中の個人のパスは、スクリプトの場所から求める形 (`R=$(cd "$(dirname "$0")/.." && pwd)` 等) か環境変数に直す。
  機械の名前はコメントからは消し、既定値としては `OLDMAC_HOST` などの環境変数に移す。
  直した内容は `PROVENANCE.md` の「写しで変えた所」に 1 件ずつ書く。
- [ ] Step 5: `tests/check-private.sh oldmac docs tests` が PASS するまで直す。Expected: PASS。
- [ ] Step 6: コミットする (`Copy the OS X 10.11 build scripts and patches`)。

### Task 2: 静的な検査 (check-deps・check-weak・check-dmg の骨組み)

**Files:**
- Create: `tests/check-deps.sh`、`tests/check-weak.sh`、`tests/check-dmg.sh`、`tests/fixtures/` (わざと壊した物を作るスクリプト)

**Interfaces:**
- Produces: `tests/check-deps.sh <.app か dylib のディレクトリ>`: すべての Mach-O の `otool -L` と `LC_RPATH` を調べ、
  依存先が `@rpath/`・`@loader_path/`・`@executable_path/`・`/usr/lib/`・`/System/` 以外なら FAIL。`@rpath` は .app の中で解決できることも確かめる。
- Produces: `tests/check-weak.sh <ディレクトリ>`: 10.11 の Mac で `oldmac/scripts/weakcheck.py` を動かす。対象が無ければ 3。
- Produces: `tests/check-dmg.sh <.dmg>`: 中身の構成を確かめる (Task 9 で項目を足す)。この Task では
  「マウントできる」「`Ptyxis.app` と `Applications` へのリンクと `Read Me.txt` がある」「Info.plist の `LSMinimumSystemVersion` が `10.11`」まで。

- [ ] Step 1: `tests/fixtures/make-bad-dylib.sh` で、`/usr/local/lib/libfoo.dylib` を参照する dylib を作る (10.11 の Mac で clang 8)。
- [ ] Step 2: `check-deps.sh` を書き、壊した dylib で FAIL、`/usr/lib/libSystem.B.dylib` だけを参照する dylib で PASS することを確かめる。
- [ ] Step 3: `tests/fixtures/make-weak-dylib.sh` で、10.12 の `clock_gettime` を弱参照する dylib を SDK 10.12 で作る。
  `check-weak.sh` がこれで FAIL し、`oldmac/compat` を足した版で PASS することを確かめる。
- [ ] Step 4: `tests/fixtures/make-bad-dmg.sh` で、`LSMinimumSystemVersion` が `10.13` の空の .app を入れた .dmg を作る。
  `check-dmg.sh` がこれで FAIL し、値を `10.11` にした物で PASS することを確かめる。
- [ ] Step 5: コミットする。

### Task 3: 実行の検査 (check-window・check-session・check-vte-cross の骨組み)

**Files:**
- Create: `tests/check-window.sh`、`tests/check-session.sh`、`tests/check-vte-cross.sh`、`tests/vte-harness.c`

**Interfaces:**
- Consumes: `oldmac/tests/gate-window.sh <app> [待つ秒]` (0 = PASS、3 = 前提条件エラー、10〜13 = FAIL)。
- Produces: `tests/check-window.sh <.app>`: gate-window.sh を呼び、終了コードを 0/1/3 に読み替える。
- Produces: `tests/check-session.sh <.app>`: .app の中の ptyxis を `--standalone -x "/bin/sh <run.sh>"` で起動する
  (`open` を使い、Finder からの起動と同じく `LANG` を渡さない)。run.sh は 6 回、1 秒ごとに `stty size` を書き、最後に `done`。
  あわせて `locale charmap` と、日本語の文字列 (`日本語`) を `printf` して `od` で読んだ値を書く。`DYLD_PRINT_LIBRARIES=1` の出力も残す。
  判定: 6 秒動いた、`stty size` の最初と最後が `0 0` でない、日本語のバイト列が UTF-8 のまま、
  読み込んだ dylib が .app の中か `/usr/lib`・`/System` だけ、異常終了の記録 (`~/Library/Logs/DiagnosticReports/ptyxis*`) が増えていない。
- Produces: `tests/check-vte-cross.sh <VTE の pkgs ディレクトリ>`: `vte-harness.c` (GtkWindow に VteTerminal を置き、`/bin/echo` を起動して
  文字が出たかを `vte_terminal_get_text_range_format` で確かめ、終了コードで返す) を 10.11 の Mac でビルドして動かす。

- [ ] Step 1: check-window を、gatehelper の対照 (ウィンドウを出さずに終わるアプリ。oldmac-build の `tests/test_gate_window.sh` が使っている物) で FAIL、
  oldmac-build の `apps/hello-gtk4` で PASS することを確かめる。画面がロックされていれば 3 で終わることも確かめる。
- [ ] Step 2: check-session を、起動してすぐ終わる偽の .app (`Contents/MacOS/ptyxis` が `exit 0` するだけ) で FAIL することを確かめる。
  本物の .app はまだ無いので、PASS の確認は Task 8・9 で行う。
- [ ] Step 3: check-vte-cross を、VTE が無い状態で 3 (前提条件エラー) になることを確かめる。
- [ ] Step 4: コミットする。

### Task 4: oldmac-build との調整、lz4 と JSON-GLib (10.11 の Mac)

**Files:**
- Create: `oldmac/scripts/recipes/lz4.sh`、`oldmac/scripts/recipes/json-glib.sh`、必要なら `oldmac/patches/<名前-版>/`
- Modify: `sources.tsv`

**Interfaces:**
- Consumes: oldmac-build の `prefix/` (GLib など)。
- Produces: 10.11 の Mac の `~/OldMac-Ptyxis/pkgs/<名前-版>/` と、それをまとめた `~/OldMac-Ptyxis/prefix/`。
  `PKG_CONFIG_PATH` は `~/OldMac-Ptyxis/prefix/lib/pkgconfig:~/oldmac-build/prefix/lib/pkgconfig` の順。

- [ ] Step 1: oldmac-build のセッションに、新しいライブラリを `~/OldMac-Ptyxis/pkgs` に置く (oldmac-build の `prefix/` は読むだけ) 案を伝え、
  返事を記録する (`docs/coordination.md`)。返事が別の置き場所なら、この Task の Interfaces をそれに合わせて直す。
- [ ] Step 2: lz4 (VTE の wrap が固定する版) と JSON-GLib 1.10.8 の tarball を Linux のビルド機で取り、SHA-256 を `sources.tsv` に書いて送る。
- [ ] Step 3: `oldmac/scripts/build.sh` で順にビルドする (`R` を `~/OldMac-Ptyxis` にした写しで動く形。Task 1 で直してある)。
  Expected: `pkg-config --modversion liblz4 json-glib-1.0` が版を返す。
- [ ] Step 4: `tests/check-weak.sh ~/OldMac-Ptyxis/pkgs` と `tests/check-deps.sh` (この時点では絶対パスの依存を許す設定 `ALLOW_ABSOLUTE=1`) を流す。Expected: PASS。
- [ ] Step 5: コミットする。

### Task 5: libadwaita 1.10.0 (10.11 の Mac)

**Files:**
- Create: `oldmac/scripts/recipes/libadwaita.sh`、`oldmac/patches/libadwaita-1.10.0/*.patch` (clang 8・10.11 で通らない所)、
  `tests/adw-harness.c` (AdwApplicationWindow に AdwHeaderBar と AdwToastOverlay を置くだけの .app)

**Interfaces:**
- Produces: `libadwaita-1` の `.pc` と dylib (`~/OldMac-Ptyxis/prefix`)。

- [ ] Step 1: `tests/adw-harness.c` を書く。libadwaita が無いのでビルドできないことを確かめる (check-window は 3)。
- [ ] Step 2: libadwaita 1.10.0 の tarball と、ministream の wrap が指すソースを取り、`sources.tsv` に書いて送る。
  10.11 の Mac はネットから wrap を取れないので、`subprojects/packagecache` に置く。
- [ ] Step 3: ビルドする。止まった所ごとにパッチを作り、冒頭に「10.11 / clang 8 に何が無いか」と根拠のエラー文を書く。
  clang 8 で通らない C の構文が多く、パッチが 10 個を超える場合は、ここで止めて Lead に状況を報告する (Linux のビルド機へ移すかの判断)。
- [ ] Step 4: adw-harness を .app にして `tests/check-window.sh` を流す。Expected: PASS。スクリーンショットでヘッダーバーのアイコンが出ているかを見て、
  欠けていれば `docs/coordination.md` に記録する (アイコンの同梱は Task 9)。
- [ ] Step 5: `check-weak.sh` を流す。Expected: PASS。コミットする。

### Task 6: Linux のビルド機のクロスビルド環境と、10.11 向け libc++

**Files:**
- Create: `cross/setup.sh` (SDK 10.12 と 10.11 の Mac の prefix を Linux のビルド機へ写す)、`cross/macos-10.11-x86_64.ini` (meson の cross file)、
  `cross/pkg-config.sh` (`PKG_CONFIG_SYSROOT_DIR` と `PKG_CONFIG_LIBDIR` を設定して pkg-config を呼ぶ)、`cross/build-libcxx.sh`、`tests/cxx20-hello.cc`

**Interfaces:**
- Produces: Linux のビルド機の `~/OldMac-Ptyxis/cross/out/libcxx/{include,lib}` (`libc++.a`・`libc++abi.a`、`-fvisibility=hidden` でビルド)。
- Produces: cross file。`c_args`・`cpp_args` に `-target x86_64-apple-macos10.11 -isysroot <SDK>`、`cpp_args` に `-nostdinc++ -isystem <libcxx>/include/c++/v1`、
  `cpp_link_args` に `-nostdlib++ <libcxx>/lib/libc++.a <libcxx>/lib/libc++abi.a`、リンカは `ld64.lld`、`-mmacosx-version-min=10.11`。

- [ ] Step 1: `tests/cxx20-hello.cc` (std::span・concepts・std::optional・例外を使う小さなプログラム) を書く。
  cross file が無い状態ではビルドできないことを確かめる。
- [ ] Step 2: `cross/setup.sh` で SDK 10.12 (10.11 の Mac の Xcode 8.2 の中の物) と、10.11 の Mac の `~/oldmac-build/prefix`・`~/OldMac-Ptyxis/prefix` を
  Linux のビルド機の `cross/sysroot/` へ写す。シンボリックリンクの先も写す。
- [ ] Step 3: `cross/build-libcxx.sh` で、Linux のビルド機の clang と同じ LLVM の版の libc++・libc++abi を 10.11 向けに静的ライブラリとしてビルドする。
  10.11 に無い関数 (`clock_gettime`・`aligned_alloc` など) は、libc++ の設定で使わないようにするか、`oldmac/compat` をリンクする。
- [ ] Step 4: cxx20-hello を Linux のビルド機でビルドし、10.11 の Mac へ送って実行する。Expected: 期待する文字列が出て終了コード 0。
  `tests/check-deps.sh` と `tests/check-weak.sh` も PASS (libc++ を外から参照していない)。
- [ ] Step 5: コミットする。

### Task 7: VTE 0.84.3 のクロスビルド (Linux のビルド機)

**Files:**
- Create: `cross/build-vte.sh`、`oldmac/patches/vte-0.84.3/*.patch` (必要な分だけ)

**Interfaces:**
- Consumes: Task 6 の cross file と libc++。
- Produces: 10.11 の Mac の `~/OldMac-Ptyxis/pkgs/vte-0.84.3/` (`lib/libvte-2.91-gtk4.0.dylib`、`include/`、`lib/pkgconfig/vte-2.91-gtk4.pc`)。
  dylib の install name は pkgs の絶対パス (他の pkgs と同じ形。配布の写しで @rpath にする)。

- [ ] Step 1: `tests/check-vte-cross.sh` が 3 で終わることを確かめる (VTE がまだ無い)。
- [ ] Step 2: VTE を `-Dgtk3=false -Dgtk4=true -Dgir=false -Dvapi=false -Dicu=false -Dgnutls=true -D_systemd=false -Ddocs=false` で
  クロスビルドする。subprojects (simdutf・fmt・fast_float、lz4 は 10.11 の Mac の物を使う) のソースは `sources.tsv` に記録する。
  10.11 に無い API で止まった所はパッチにする。
- [ ] Step 3: `llvm-nm` で dylib が libc++ の記号 (`std::__1::`) を外に出していないことを確かめる。
- [ ] Step 4: 10.11 の Mac へ送り、`pkg.py link` 相当で prefix に入れる。`tests/check-vte-cross.sh` を流す。Expected: PASS (文字が出た)。
  `check-weak.sh` も PASS。
- [ ] Step 5: コミットする。

### Task 8: Ptyxis 本体のパッチとビルド (10.11 の Mac)

**Files:**
- Create: `oldmac-port/patches/` (macOS 版の 23 種を写し、分類に従って直す)、`docs/patch-table.md` (23 種の分類と理由)、`build-ptyxis.sh`

**Interfaces:**
- Consumes: Task 4・5・7 の prefix。
- Produces: `build-ptyxis.sh`: Linux のビルド機から実行し、パッチとソースを 10.11 の Mac へ送り、上流のソースに `oldmac-port/patches/` を順に当て、
  meson でビルドし、10.11 の Mac の `~/OldMac-Ptyxis/stage/` に入れる。版は `oldmac-port/VERSION` から読む。

- [ ] Step 1: macOS 版の 23 種を「そのまま」「10.11 向けに直す」「使わない」に分けた `docs/patch-table.md` を書く。
  判断の根拠 (Homebrew の前提、Apple Silicon の前提、SDK 27 の API) を各行に書く。
- [ ] Step 2: パッチを当ててビルドする。clang 8・SDK 10.12 で止まった所は新しいパッチにする (`diff -u`)。
- [ ] Step 3: `stage/bin/ptyxis --version` を 10.11 の Mac で実行する。Expected: Ptyxis・GTK・VTE の版が、実行時の値として出る。
- [ ] Step 4: stage を簡易な .app にして `tests/check-session.sh` を流す。Expected: すべて PASS
  (この時点では dylib が pkgs の絶対パスなので、dylib の場所の判定は `ALLOW_ABSOLUTE=1` で緩める)。
- [ ] Step 5: コミットする。

### Task 9: .app と .dmg

**Files:**
- Create: `oldmac-port/make-app.sh`、`oldmac-port/make-dmg.sh`、`oldmac-port/launcher.sh`、`oldmac-port/dmg-readme.txt` (日本語・英語)、
  `oldmac-port/make-licenses.sh` (同梱ライブラリの名前・版・ライセンス・URL・SHA-256・パッチの一覧を作る)、`release/collect-sources.sh`、`build-dmg.sh`

**Interfaces:**
- Consumes: `oldmac/scripts/make-rpath-bundle.sh <元 prefix> <出力>`、`oldmac/scripts/regen-loaders-cache.sh`。
- Produces: `Ptyxis.app/Contents/{MacOS,Frameworks,Resources}`。launcher は起動時に `GDK_PIXBUF_MODULE_FILE`・`GSETTINGS_SCHEMA_DIR`・
  `XDG_DATA_DIRS` を .app の中に向ける。loaders.cache は .app の外 (`~/Library/Caches/Ptyxis-OldMac/`) に作り直す (書き込めない場所でも動くように)。
- Produces: `build-dmg.sh`: Linux のビルド機から実行し、10.11 の Mac で .app と .dmg を作り、`dist/Ptyxis-<版>-<rN>-x86_64-10.11.dmg` を Linux のビルド機へ取り戻す。
- Produces: `release/collect-sources.sh`: `sources.tsv` の全 tarball とパッチをまとめ、Release に添付する一覧 (`release/sources-manifest.txt`) を作る。

- [ ] Step 1: check-dmg に項目を足す: .dmg 内のライセンスの一覧と `release/sources-manifest.txt` が一致する、
  `~/アプリ/My Apps/` へコピーして起動できる、マウントした .dmg から直接起動できる。足した項目が、まだ .dmg が無いので 3 で終わることを確かめる。
- [ ] Step 2: make-app.sh・make-dmg.sh・launcher.sh を、macOS 版から Homebrew の確認とインストールを除いて作る。
- [ ] Step 3: `build-dmg.sh` を流す。続けて `check-deps.sh`・`check-weak.sh`・`check-window.sh`・`check-session.sh`・`check-dmg.sh` を流す。
  Expected: すべて PASS (`ALLOW_ABSOLUTE` なし)。
- [ ] Step 4: 起動した画面のスクリーンショットでアイコンの欠けを確かめる。欠けていれば Adwaita アイコンテーマを同梱し (置き場所は oldmac-build と相談)、
  Step 3 を流し直す。
- [ ] Step 5: macOS 版の `tests/preedit-harness.c` を 10.11 でビルドして動かす (注意して見る点 5)。動かせなければ、その旨と理由を記録する。
- [ ] Step 6: コミットする。

### Task 10: 文書と公開の準備

**Files:**
- Create: `README.md` (版の表は測定日つき、ビルドの手順、検査の一覧、確認済みの機種、`GSK_RENDERER=cairo` の回避)、作業メモ (git の管理外)

- [ ] Step 1: README を書く。版の数字は実測し、測定日を併記する。姉妹 port への参照を書く。
- [ ] Step 2: `tests/check-private.sh .` と、AI の痕跡の検索 (全体の約束の語) を流す。Expected: どちらも 0 件。
- [ ] Step 3: 全検査を流し直し、結果を README の「動作確認状況」に書く。コミットする。
- [ ] Step 4: Lead に次の 4 点を確かめる: 写したスクリプトのライセンス、GitHub のリポジトリ `ptyxis-oldmac-patch` の作成、push、
  Release (.dmg とソース) の作成。許可が出た物だけを行う。
