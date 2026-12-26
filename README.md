# Ptyxis for OS X 10.11

OS X 10.11 (El Capitan) の Intel Mac 向けの [Ptyxis](https://gitlab.gnome.org/chergert/ptyxis) のパッチとビルド手順です。
Ptyxis は GTK4/libadwaita ベースの GNOME ターミナルエミュレータです。

古い Mac では Homebrew が新しい GTK4・libadwaita・VTE を提供しないため、この版はライブラリをすべてソースから
10.11 向けにビルドし、Ptyxis.app の中に入れて `.dmg` で配ります。利用者は何もインストールせずに使えます。

姉妹 port: [ptyxis-macos-patch](https://github.com/daisy19gnu/ptyxis-macos-patch) (Apple Silicon) /
[ptyxis-openbsd-patch](https://github.com/daisy19gnu/ptyxis-openbsd-patch)

## 現在のバージョン (2026-12-22 実測)

| 項目 | バージョン |
|------|-----------|
| Ptyxis | **50.1** (`oldmac-port/VERSION`) |
| パッチリビジョン | r4 (`oldmac-port/REVISION`) |
| 確認した Mac | MacBookAir4,1 (Intel HD Graphics 3000)、OS X 10.11.6 |
| Mac のコンパイラ | Xcode 8.2 (Apple LLVM 8.0.0) |
| クロスビルドのコンパイラ | VTE は clang 23.1.8 (Fedora、meson のログで確認)。libc++ は 2026-12-20 に LLVM 23.1.6 のソースから作った物 |

実行時の GTK と VTE の版は `Ptyxis.app/Contents/Resources/bin/ptyxis --version` で確かめられます
(実行時の版とビルド時の版を両方表示します)。

## 同梱しているパッケージ (2026-12-22 のビルド)

`build-dmg.sh` が書く `dist/packages.txt` (Ptyxis.app に入った物) と同じ一覧です。
ビルドし直したら `tests/check-readme-versions.sh` を流し、合わなければこの表を直します。
ライセンス・当てたパッチ・入手先は、.dmg の `Licenses/packages.tsv` にあります。

<!-- packages.txt -->
| パッケージ | 版 | ビルドした所 |
|-----------|----|-------------|
| ptyxis | 50.1 | 10.11 の Mac (`oldmac-port/build-on-mac.sh`) |
| vte | 0.84.3 | Linux からクロスビルド (`cross/build-vte.sh`) |
| libadwaita | 1.10.0 | 10.11 の Mac (`oldmac/scripts/recipes`)。ministream 0.99.1 を中に含む |
| json-glib | 1.10.8 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| lz4 | 1.11.1 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| gnutls | 3.8.14 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| nettle | 4.0 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| gmp | 6.3.0 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| libtasn1 | 4.21.0 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| adwaita-icon-theme | 51.0 | 10.11 の Mac (`oldmac/scripts/recipes`) |
| intl-shim | 1.0 | 10.11 の Mac (`oldmac/tools/intl-shim`)。gettext 1.0 の libintl を中に含む |
| gtk | 4.24.2 | 土台 (下の「土台のビルド」) |
| glib | 2.90.0 | 土台 |
| pango | 1.58.3 | 土台 |
| cairo | 1.18.2 | 土台 |
| harfbuzz | 14.4.0 | 土台 |
| fribidi | 1.0.16 | 土台 |
| pixman | 0.43.4 | 土台 |
| graphene | f89522c | 土台 |
| libepoxy | 2df68f8 | 土台 |
| gdk-pixbuf | 2.43.3 | 土台 |
| librsvg | 2.40.21 | 土台 |
| libcroco | 0.6.13 | 土台 |
| libxml2 | 2.15.4 | 土台 |
| libpng | 1.6.49 | 土台 |
| libjpeg-turbo | 3.1.1 | 土台 |
| libtiff | 4.7.0 | 土台 |
| pcre2 | 10.46 | 土台 |
| libffi | 3.5.2 | 土台 |

VTE には libc++ (LLVM 23.1.6) を静的にリンクしています。

## 土台のビルド

GTK・GLib などは、OS X 10.11 向けに GTK4 一式をソースからビルドする仕組みで作った物を使います。
その仕組みのスクリプトとパッチの写しが `oldmac/` にあります。出所と、写しで変えた所は
`oldmac/PROVENANCE.md` に書いています。正本は元のリポジトリで、写しは元の更新に合わせて直します。

## リポジトリ構成

```
├── build-ptyxis.sh        # Linux から: ツリーを Mac に送り、Ptyxis をビルドして stage/ に入れる
├── build-dmg.sh           # Linux から: .app と .dmg を作り、dist/ に取り戻す
├── sources.tsv            # この repo で足したソースの URL と SHA-256
├── oldmac-port/
│   ├── VERSION、REVISION  # 上流の版とパッチリビジョン。スクリプトはここから読む
│   ├── patches/           # Ptyxis へのパッチ (30 種、docs/patch-table.md)
│   ├── build-on-mac.sh    # Mac で: パッチを当てて meson でビルド
│   ├── make-app.sh        # Mac で: ライブラリをすべて入れた Ptyxis.app を作る
│   ├── list-packages.sh   # .app に入った物のパッケージの一覧 (分からない物があれば止める)
│   ├── launcher.c         # Ptyxis.app の起動用プログラム (設定とアイコンの場所を .app の中に向け、macOS が初回に付ける引数を除き、GPU が無ければ cairo で描かせる)
│   ├── make-licenses.sh   # Linux で: .dmg の Licenses フォルダを作る
│   ├── licenses.tsv       # meson.build にライセンスが書かれていないパッケージのライセンスと根拠
│   ├── static-parts.tsv   # 静的にリンクして中に入っている物
│   ├── make-dmg.sh        # Mac で: .dmg を作る
│   └── dmg-readme.txt     # .dmg に入れる説明 (Read Me.txt)
├── release/
│   └── collect-sources.sh # Linux で: Release に添付するソースを集め、一覧を作る
├── cross/                 # Linux での VTE のクロスビルド (libc++、meson の cross file)
├── oldmac/                # 土台のビルドの仕組みの写しと、この repo で足した recipe
├── tests/                 # 検査 (下の「検査」)
└── docs/                  # 設計書、実装計画、パッチの一覧
```

## パッチ

`oldmac-port/patches/` の 30 種は、macOS 版のパッチ 23 種 (macOS-Ptyxis a98fe9f の物をそのまま) と、
10.11 のために足した 7 種です。1 件ずつの説明は `docs/patch-table.md` にあります。

| 足したパッチ | 内容 |
|-------------|------|
| patch-agent_ptyxis-agent_c-oldmac-env | 起動用プログラムが .app の中に向けた環境変数と、GPU が無いときの `GSK_RENDERER` を、シェルには元の値で渡す (端末で動かす Homebrew などのプログラムが .app のファイルを読まないように) |
| patch-agent_ptyxis-run-context_c-iutf8-oldmac | シェルを起動する前に、子の側で端末に IUTF8 を設定する (10.11 では master 側で termios を設定すると、まだ読んでいない子の出力が消える) |
| patch-src_main_c-oldmac-locale | Finder から起動したとき、システムの言語の設定から LANG を決める |
| patch-src_meson_build-oldmac-locale | 上のために CoreFoundation をリンクする |
| patch-src_ptyxis-macos-fullscreen_c | フルスクリーンで、AppKit のタイトルバー (タイトルと 3 つのボタン) が Ptyxis のヘッダーバーに重なって出ないようにする (r2) |
| patch-src_ptyxis-application_c-macos-fullscreen | 上の処理を起動時に組み込む (r2) |
| patch-src_meson_build-z-macos-fullscreen | 上のファイルをビルドに加える (r2) |

## ビルド

Linux のビルド機と、10.11 の Mac を使います。Mac には土台のビルド (`~/oldmac-build/prefix`) が要ります。
ソースは Linux で取得し、SHA-256 を照合してから Mac へ送ります (10.11 の curl は GitHub と gnome.org の証明書を検証できません)。

```sh
export OLDMAC_HOST=<10.11 の Mac への ssh の接続先>

# 1. この repo で足したライブラリ (Mac で。oldmac/scripts/build.sh <名前-版>)
#    lz4、json-glib、ministream、libadwaita、gmp、nettle、libtasn1、gnutls、adwaita-icon-theme、intl-shim
#    gettext (msgfmt) はビルドにだけ使う: NO_LINK=1 oldmac/scripts/build.sh gettext-1.0
# 2. VTE (Linux で)
cross/setup.sh          # Mac の OS のヘッダとライブラリ、土台のビルドを cross/sysroot/ へ写す
cross/build-libcxx.sh   # 10.11 向けの libc++ (静的)
cross/build-vte.sh      # VTE をクロスビルドし、Mac へ送る
# 3. Ptyxis と .dmg (Linux で)
./build-ptyxis.sh
./build-dmg.sh          # dist/Ptyxis-<版>-<rN>-x86_64-10.11.dmg
```

## 検査

Mac で動かす検査は `tests/on-mac.sh <コマンド>` で、ツリーを送ってから実行できます。
GUI を使う検査は、Mac にログインし、画面がロックされていない状態で流します。

| 検査 | 確かめること |
|------|-------------|
| `check-dmg.sh <.dmg> [release/sources-manifest.txt]` | .dmg の中身、ライセンスの一覧と Release のソースの一致、マウントした .dmg からと `~/アプリ/My Apps/` へコピーしてからの起動。イメージを取り外せないときは、消さずに場所を表示する |
| `check-deps.sh <.app>` | .app の中の Mach-O が .app の外のライブラリを参照しない |
| `check-weak.sh <.app>` | 弱参照のシンボルが 10.11 で解決できる |
| `check-window.sh <.app>` | ウィンドウが出て、中身が描かれる |
| `check-session.sh <.app>` | シェルが動き続け、大きさが 0 でなく、UTF-8 と IUTF8 が設定され、起動用プログラムの環境変数を受け取らず、ライブラリをすべて .app の中から読む。ウィンドウの中身が描かれている (撮影できないときは終了コード 3) |
| `check-icons.sh <.app> <Ptyxis のソース>` | Ptyxis が使うアイコンがすべて見つかる |
| `check-translations.sh <.app>` | Ptyxis の文字がシステムの言語 (日本語) で出る |
| `check-preedit.sh` | 日本語入力の変換中の表示 (macOS 版の検査をそのまま、x86_64 向けに 1 か所直して使う) |
| `check-window-states.sh [<.app>]` | 最大化とフルスクリーンで、ウィンドウの大きさが画面と合い、タイトルが 1 つだけ出て、ヘッダーバーのクリックが届く。GTK だけの見本 (直していない状態) が FAIL することも確かめる。クリックが届かない、または撮影できないときは、合否を出さずに終了コード 3 で止まる |
| `check-vte-cross.sh <VTE>` | クロスビルドした VTE で端末が動く |
| `check-build-paths.sh <フォルダ>` | ビルド機のホームフォルダへのパス (アカウント名を含む) がどのファイルにも無い。make-app.sh と check-dmg.sh がこれを使う |
| `check-private.sh` | 機械の名前や個人のパスが repo に入っていない (Linux で。機械の名前の一覧は repo に置かず、`~/.config/ptyxis-oldmac/private-hosts` か `PRIVATE_HOSTS_FILE` から読む。一覧が無ければ前提条件エラー) |
| `check-readme-versions.sh` | この README の同梱パッケージの表が最後のビルドと合う (Linux で) |

検査そのものは `tests/test_static_checks.sh`・`tests/test_runtime_checks.sh`・`tests/test_window_judge.sh`・`tests/test_check_private.sh` で、
壊した見本を見分けられることを確かめています。起動用プログラムが渡す引数と描画方式の選び方は `tests/test_launcher.sh` (Mac で) で確かめます。パッケージの一覧とライセンスの集め方は
`tests/test_list_packages.sh`・`tests/test_make_licenses.sh` (Linux で) で、パスの検査は `tests/test_check_build_paths.sh` (Linux と Mac で) で確かめます。

## 動作確認状況 (2026-12-26、MacBookAir4,1、OS X 10.11.6)

`dist/Ptyxis-50.1-r4-x86_64-10.11.dmg` で、上の検査はすべて PASS しました。

- マウントした .dmg から、また `~/アプリ/My Apps/` へコピーして起動でき、読み込むライブラリ 33 個はすべて .app の中の物
- ウィンドウ、新しいタブとメニューのアイコン、日本語のタイトルを、スクリーンショットで確かめた
- 日本語入力: 変換中はブロックカーソルを隠し、選んだ文節をテーマの強調色で示す。候補ウィンドウの位置を、文字が変わった直後には前の位置で返すのは、macOS 版と同じ既知の問題

## 既知の制限

- 確認した実機の Mac は MacBookAir4,1 だけです。描画は HD Graphics 3000 と、GPU の無い仮想マシンでは cairo、
  それ以外では OpenGL を使います。表示が崩れるときは、ターミナルから
  `GSK_RENDERER=cairo /Applications/Ptyxis.app/Contents/MacOS/ptyxis` で起動すると cairo で描きます。
- GPU の無い仮想マシンの macOS 10.13.6、10.15.7、11.7.11 で、r4 の表示、入力、フルスクリーンが正常なことを確かめました (2026-12-26)。
  r3 までは、`GSK_RENDERER=cairo` を付けないとウィンドウの中身が表示されませんでした。r4 では起動用プログラムが、
  macOS の OpenGL の描画装置に GPU の物が 1 つも無いことを調べて、自動で付けます (`GSK_RENDERER` を自分で設定しているときは変えません)。
  15.8.3 では、cairo なら正常なことを r2 で確かめましたが、r4 は確認していません。GPU のある Mac の 10.12 以降でも確認していません。
- GLib・GTK・libadwaita・VTE の文字は英語のままです。GLib は土台のビルドで翻訳を無効にしており、
  ほかの 3 つはビルド時に決まった場所 (.app では、どこにも無い `/var/empty` の下のパスに置き換えています) で翻訳を探すため、.app の中の翻訳を読みません。Ptyxis の文字は翻訳されます。
- シェルが起動した直後のごく短い間、端末の大きさが 0 と見えることがあります。10.11 ではまれですが
  (2026-12-22 の測定で約 45 回に 1 回)、仮想マシンの 10.15.7 では、起動してすぐに大きさを調べる
  `check-session.sh` で毎回 (6 回中 6 回) 見え、この項目が FAIL になります。11.7.11 でも見えることがあります。
  どちらも 1 秒後には正しい大きさでした (2026-12-25)。
  10.11 では、pty の slave が開かれる前に設定した大きさが失われるためです。
- フルスクリーンでポインタを画面の上端に置くと、macOS のメニューバー (高さ 22 ピクセル) が
  ヘッダーバーの上部に重なります。macOS のフルスクリーンの動作で、ポインタを下へ動かすとメニューバーは消えます。
- .dmg は署名していません。初回は Control キーを押しながらクリックして「開く」を選びます。
  macOS 10.15 では、1 回目の画面に「開く」がありません。「キャンセル」を押して同じ操作をもう一度すると出ます。
  macOS 15 では、この操作では開けません。「システム設定」の「プライバシーとセキュリティ」で許可します (この手順は確認していません)。
- r2 までは、10.13 と 10.15 で「開く」を選んだ最初の 1 回だけ、ウィンドウが出ずに終わりました。
  macOS がそのときだけ付ける引数 `-psn_...` を Ptyxis が受け付けないためで、r3 で直しました。

## ライセンス

このリポジトリのパッチ・スクリプト・検査は GPL-3.0-or-later です (`LICENSE`。パッチを当てる Ptyxis と同じ)。
.dmg に入れた各パッケージのライセンスは、.dmg の `Licenses` フォルダにあります。
