# 設計書: Ptyxis の OldMac 版 (OS X 10.11 向け .dmg)

2026-12-20 / リポジトリ `~/OldMac-Ptyxis` (公開予定: GitHub `daisy19gnu/ptyxis-oldmac-patch`)

## 1. 目的

OS X 10.11 (El Capitan) の Intel Mac で動く Ptyxis 50.1 を、**ライブラリをすべて同梱した .dmg** として配る。
パッチと手順は公開リポジトリに置く。姉妹 port の macOS 版 (`~/macOS-Ptyxis`、Apple Silicon、Homebrew 前提) を流用する。

背景: 古い Mac では Homebrew が新しい GTK4・libadwaita・VTE を提供しない。macOS 版の .dmg は依存を
`brew install` で入れる作りなので、10.11 では使えない。

## 2. ゴール・非ゴール・失敗の条件

ゴール
- 10.11 の Mac (MacBookAir4,1、OS X 10.11.6) で、.dmg からコピーした Ptyxis.app が起動し、シェルが使える。
- 他の 10.11 の Intel Mac に .dmg を持って行けば、追加のインストールなしで動く (ライブラリは .app 内)。
- 作り方が再現できる: ソースの URL と SHA-256、パッチ、スクリプトがリポジトリにあり、同じ物を作り直せる。

非ゴール
- 10.10 以下への対応 (検証機が無い)。10.12 以降での動作確認は、できる範囲で行うが必須にしない。
- Apple Silicon・32 bit。署名と公証 (10.11 では Gatekeeper の「このまま開く」で十分。Developer ID を使うかは後で判断)。
- 上流 GTK・VTE への機能追加。

失敗とみなすこと
- 手で直したソースツリーに依存する (改変はすべてパッチとして残す)。
- 10.11 に無いシンボルを参照したまま配る (起動時や特定の操作で異常終了する)。
- LGPL・GPL のライブラリについて、対応するソースとパッチの入手先を示さずに配る。
- Homebrew・MacPorts の物を .app が拾う (配布先の環境で挙動が変わる)。

## 3. 制約 (実測 2026-12-20)

| 項目 | 値 |
|---|---|
| 実機 | MacBookAir4,1 (OS X 10.11.6)。Linux のビルド機から ssh で使う |
| OS / コンパイラ | OS X 10.11.6、Apple LLVM 8.0.0 (Xcode 8.2、SDK 10.12) |
| メモリ / 空き | 4 GB / 11 GiB |
| Linux のビルド機 | Fedora、clang 23.1.6、ld64.lld あり |
| Ptyxis 50.1 の要求 | GLib 2.80、GTK 4.14、libadwaita 1.8、JSON-GLib 1.6、VTE 0.79 (`meson.build:47-51`) |
| libadwaita 1.10.0 の要求 | GLib 2.89.3、GTK 4.23.1、fribidi、ministream (subproject、静的) |
| VTE 0.84.3 の要求 | clang 14 以上 (`meson.build:35`、C++20)。必須: cairo、GLib 2.72、Pango、PCRE2、lz4、simdutf、fmt 11、fast_float。ICU・GnuTLS は無効にできる。ただし GnuTLS を無効にすると、VTE はスクロールバックを暗号化せずにディスクに書き、端末を開くたびに警告を表示する (`src/vte.cc` の `#if !WITH_GNUTLS`)。そのため GnuTLS は有効にし、gmp・nettle・libtasn1 とともに 10.11 向けにビルドする (2026-12-21 決定) |

既にあるもの (`~/oldmac-build`、10.11 の Mac で 10.11 向けにソースからビルド、`prefix/`):
GLib 2.90.0、GTK 4.24.2 (macOS バックエンド、10.11 向けパッチ 0001〜0010)、Pango 1.58.3、cairo 1.18.2、
HarfBuzz 14.4.0、fribidi、gdk-pixbuf、graphene、libepoxy、PCRE2 10.46、librsvg 2.40.21、Python 3.15.3、meson 1.12.1、ninja。
道具: `scripts/build.sh`・`pkg.py` (パッケージの入れ方)、`make-rpath-bundle.sh` (dylib を @rpath に書き換えた配布用の写し)、
`weakcheck.py` (10.11 で解決できない弱参照の検出)、`tests/gate-window.sh` (ウィンドウが出たかの判定)。

## 4. 作り方 (2026-12-20 Lead 決定)

| どこで | 作るもの |
|---|---|
| 10.11 の Mac (clang 8) | C の部分: lz4、JSON-GLib、libadwaita 1.10.0 (ministream を含む)、Ptyxis 本体 |
| Linux のビルド機 (clang 23、クロス) | C++ の部分: VTE 0.84.3 と simdutf・fmt・fast_float。libc++ は 10.11 向けに作り静的にリンク。10.11 に無い関数は oldmac_compat で補う |
| 10.11 の Mac | VTE を受け取って Ptyxis をリンクし、.app と .dmg を作り、実行と検査 |

検討して採らなかった案
- すべて 10.11 の Mac: 新しい clang を 10.11 の Mac で作るのはメモリ 4 GB・空き 11 GiB では現実的でない。VTE は clang 8 では作れない。
- すべて Linux のビルド機: 「開発は 10.11 の Mac で」(Lead 指示) から離れ、oldmac-build が 10.11 で確かめた C のライブラリを作り直すことになる。
- MacPorts: oldmac-build の方針 (2026-12-12 Lead) により使わない。

### 4.1 依存の置き方
- 新しい C のライブラリは oldmac-build と同じ形 (`pkgs/<名前>-<版>/` に入れ `pkg.py link`) で入れる。置き場所は
  OldMac-Ptyxis 側に持つか、oldmac-build に依頼して足してもらうかを、着手時に oldmac-build のセッションと決める
  (oldmac-build の成果は BlinkGTK-OldMac も使っているので、勝手に変えない)。
- ソースは Linux のビルド機で取得し SHA-256 を記録してから 10.11 の Mac へ送る (10.11 の Mac の curl は GitHub・gnome.org の証明書を検証できない)。

### 4.2 Linux のビルド機での VTE のクロスビルド
- 対象: `x86_64-apple-macos10.11`。ヘッダとライブラリは、10.11 の Mac の OS 自身の物 (`/usr/include`・`/usr/lib`) を Linux のビルド機へ写したもの。
  (2026-12-20 変更: 当初は SDK 10.12 としていたが、oldmac-build は SDK 10.12 を使わず OS 自身の物を使っていた。
  SDK 10.12 では configure が 10.11 に無い関数を「ある」と判定するため。これにそろえた。)
- GTK・Pango・cairo・GLib などは、10.11 の Mac の `prefix/` を Linux のビルド機へ写し、`PKG_CONFIG_SYSROOT_DIR` で読ませる
  (BlinkGTK-OldMac の `scripts/pkg-config-oldmac.sh` と同じ方法)。リンクは ld64.lld、meson の cross file を置く。
- libc++: LLVM のソースから 10.11 向けの静的な libc++ と libc++abi を作り、VTE の dylib に静的にリンクする。
  libc++ の記号は外へ出さない (他の C++ のライブラリと衝突させない)。
- oldmac_compat: `~/BlinkGTK-OldMac/oldmac_compat` を使う (clock_gettime など)。足りない関数が出たら同じ形で足し、
  BlinkGTK-OldMac に知らせる。
- 出力: `libvte-2.91-gtk4.*.dylib`、ヘッダ、`.pc`。10.11 の Mac の pkgs の形で受け渡す。

### 4.3 Ptyxis 本体のパッチ
- macOS 版の 23 種 (`~/macOS-Ptyxis/macos-port/patches/`) を出発点にする。各パッチを次の 3 つに分けて表にする:
  そのまま使う / 10.11 向けに直す / 使わない (Apple Silicon や Homebrew の前提のもの)。
- 10.11・clang 8 で通らない所は、新しいパッチで直す (diff -u で作る)。
- 版はコードに書かない (`macos-port/VERSION` と同じく、リポジトリの VERSION ファイルから読む)。

### 4.4 .app と .dmg
- macOS 版の relocate の仕組み (`patch-src_main_c-macos-relocate` 等) を使い、.app をどこに置いても動くようにする。
- ライブラリは `make-rpath-bundle.sh` で @rpath にした写しを `Contents/Frameworks` (または `Contents/Resources/lib`) に入れる。
  gdk-pixbuf の loaders.cache、GSettings のスキーマ、アイコンは、起動時に .app 内の場所を指すように設定する。
- launcher は macOS 版の `launcher.sh` から Homebrew の確認とインストールを取り除いた物にする。
- .dmg には `Read Me.txt` (日本語・英語) と、同梱ライブラリのライセンスと入手先 (URL・SHA-256・当てたパッチ) を入れる。

### 4.4.1 公開と配布 (2026-12-20 Lead 決定)
- **土台も公開する**: oldmac-build の 10.11 向けパッチ (GTK 0001〜0010 ほか)・recipes・ビルドのスクリプト・検査、
  oldmac_compat を、このリポジトリに写して公開する。誰でも GTK 一式から作り直せるようにする。
  - 写すときは元の場所と commit を記録し、元は変えない。元が更新されたら写しを更新する (どちらが正本かは README に書く)。
  - 写した物のライセンスは、最初に公開する前に Lead に確かめる (姉妹 port にも LICENSE は無い。2026-12-20 確認)。
  - 写す物に、非公開の情報 (機械の名前・IP アドレス・個人のパス) が無いかを公開前に調べる。
- **配布**: GitHub の Release に .dmg を置き、同梱した全ライブラリのソースの tarball とパッチを同じ Release に添付する。
  check-dmg は、Release に添付するソースの一覧が .dmg 内のライセンス表記と一致することも確かめる。
- **描画**: GTK の判定 (パッチ 0009: HD Graphics 3000 は cairo、他は GL) に任せる。Read Me に
  「確認済みは MacBookAir4,1 (HD Graphics 3000) のみ」と書き、問題があれば `GSK_RENDERER=cairo` で回避する方法も書く。

### 4.5 アイコン (こちらの判断、2026-12-20)
oldmac-build の配布用の写しは hicolor だけを持つ (`records/2026-12-14-rpath-bundle.md`)。
Ptyxis と libadwaita が使う symbolic アイコンが足りるかを、最初に .app を起動した時点で撮影して確かめる。
欠けていれば、足りない物を含む Adwaita アイコンテーマを同梱し、ライセンスの表記に加える。置き場所は oldmac-build と決める。

### 4.6 10.11 の Mac の共用 (こちらの判断、2026-12-20)
10.11 の Mac は BlinkGTK-OldMac と oldmac-build も使っている。GUI セッションを使う検査 (check-window・check-session) と
長いビルドの前に、他のセッションが検査を動かしていないかを確かめる。GPU のハング (gpu-guard の rc=97) を起こした場合は
自分で再起動せず、Lead と他のセッションに知らせる。空きが 11 GiB なので、ビルドツリーはビルド後に消す (ログは残す)。

## 5. 検査 (改修に入る前に用意する)

| 検査 | 内容 | どこで |
|---|---|---|
| check-weak | .app 内の全 Mach-O の弱参照が 10.11 で解決できる (`weakcheck.py`) | 10.11 の Mac |
| check-deps | .app 内の Mach-O が .app の外 (/usr/local、/opt、pkgs/) を参照していない。参照してよいのは /usr/lib と /System だけ | 10.11 の Mac (Linux のビルド機でも可) |
| check-window | .dmg からコピーした .app でウィンドウが出る (`gate-window.sh`) | 10.11 の Mac の GUI セッション |
| check-session | シェルが 6 秒動き続け、最初と最後の `stty size` が `0 0` でない (OpenBSD 版の `tests/check-session.sh` の形) | 10.11 の Mac |
| check-dmg | .dmg の中身 (.app の構成、Info.plist の LSMinimumSystemVersion が 10.11、Read Me とライセンスがある)。macOS 版の `check-dmg.sh` を流用 | 10.11 の Mac |
| check-vte-cross | Linux のビルド機で作った VTE を 10.11 の Mac で読み込み、端末を出して文字が出る (小さな C のプログラム) | 10.11 の Mac |

各検査は、先にわざと壊した物 (外部参照を 1 つ残した .app、ウィンドウを出さないアプリ など) で FAIL することを確かめる。
画面がロック中など測れないときは「前提条件エラー」で終え、PASS にしない (gate-window の方式)。

## 6. 進め方の順序
1. リポジトリと検査の骨組み (上の表。対象が無い間は前提条件エラーで終わる形)
2. 10.11 の Mac で C のライブラリ (lz4、JSON-GLib、libadwaita)
3. Linux のビルド機で 10.11 向け libc++ と VTE、check-vte-cross
4. Ptyxis 本体のパッチとビルド (10.11 の Mac)、check-session
5. .app と .dmg、check-weak・check-deps・check-window・check-dmg
6. README (版の表は測定日つき)、公開リポジトリの作成とプッシュ (それぞれ事前に Lead の許可を得る)

## 7. 決まっていること・ビルダーに任せること

決まっていること: 4 章の分担、.dmg で配る、公開リポジトリ、4.4.1 (土台の公開、Release にソースを添付、描画は GTK の判定)、macOS 版のパッチを出発点にする、
検査を先に作る、コミットは Sasaki Kenji 名義で AI の痕跡なし、push と GitHub への作成は事前に許可を得る。

ビルダーに任せること: スクリプトの細かな作り、cross file の中身、.app 内のディレクトリの名前、
libc++ の LLVM の版 (Linux のビルド機の clang 23 に合わせるのが自然)、パッチの名前の付け方 (macOS 版にそろえる)。
