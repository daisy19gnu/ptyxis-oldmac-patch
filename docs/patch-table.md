# Ptyxis 本体のパッチの分類 (OS X 10.11 版)

macOS 版 (ptyxis-macos-patch) の 23 種を出発点にし、OS X 10.11 で使えるかを 1 つずつ判断した。
macOS 版の Homebrew や Apple Silicon の前提は、パッチではなく、アプリを作るスクリプト
(ランチャー、make-app.sh) の側にある。そのため、23 種のパッチ自体はすべてそのまま使える。
10.11 で起きる問題のためのパッチ (7 種) は、この表の後に分けて書く。

判断の根拠は、各パッチの内容と、10.11.6 の Mac での実際のビルドと実行の結果。

## macOS 版から写したもの (23 種)

| パッチ | 分類 | 根拠 |
|--------|------|------|
| patch-agent_ptyxis-agent_c-exit-on-close | そのまま | D-Bus の接続が閉じたら agent を終える。OS の新しい API は使わない |
| patch-agent_ptyxis-process-impl_c | そのまま | proc_pidinfo と sysctl でプロセスの情報を取る。どちらも 10.11 にある |
| patch-agent_ptyxis-unix-fd-map_c-pipe2 | そのまま | meson で pipe2 の有無を調べる。10.11 には無いので、上流の代わりの実装が使われる |
| patch-src_main_c-macos-relocate | そのまま | 翻訳の場所を実行ファイルからの相対で探す |
| patch-src_main_c-security-toctou | そのまま | OS に依存しない |
| patch-src_meson_build-macos-objc | そのまま | macOS のときに libobjc をリンクし、macOS 用のファイルを加える |
| patch-src_org_gnome_Ptyxis_gschema_xml_in-macos-defaults | そのまま | ショートカットとフォントの既定値。OS の版に依存しない |
| patch-src_ptyxis-application_c-macos | そのまま | app.quit、Super+M、フォントの既定値。GTK の API だけを使う |
| patch-src_ptyxis-client_c-macos-relocate | そのまま | agent の場所を実行ファイルからの相対で探す |
| patch-src_ptyxis-client_c-security-dbus-auth | そのまま | OS に依存しない |
| patch-src_ptyxis-custom-link_c-security-null | そのまま | OS に依存しない |
| patch-src_ptyxis-macos-preedit_c | そのまま | 変換中の文字列の表示。GTK と libadwaita の API だけを使う。10.11 にはシステムのアクセントカラーが無いので、選択中の文節の色は libadwaita の既定の青になる |
| patch-src_ptyxis-macos-pty-size_c | そのまま | 端末が 0 列になったら大きさを設定し直す。10.11 でもシェルが始まった時点の大きさは 0 列 0 行 (2026-12-20、VTE の検査用プログラムの子で stty size が "0 0")。パッチを当てた Ptyxis では、シェルから見える大きさが 6 秒間 24 行 80 列のまま (2026-12-20、tests/check-session.sh) |
| patch-src_ptyxis-macos-relocate_c | そのまま | 実行ファイルの場所から prefix を求める |
| patch-src_ptyxis-palette_c-perf-hashtable | そのまま | OS に依存しない |
| patch-src_ptyxis-tab_c-perf-freeze-notify | そのまま | OS に依存しない |
| patch-src_ptyxis-tab_c-perf-notify-batch | そのまま | OS に依存しない |
| patch-src_ptyxis-terminal_c-perf-list-append | そのまま | OS に依存しない |
| patch-src_ptyxis-terminal_c-preedit-macos | そのまま | 上の preedit のファイルを端末に組み込む |
| patch-src_ptyxis-terminal_c-pty-size-macos | そのまま | 上の pty-size のファイルを端末に組み込む |
| patch-src_ptyxis-terminal_c-security-regex-assert | そのまま | OS に依存しない |
| patch-src_ptyxis-terminal_c-super-keys-macos | そのまま | objc_msgSend で [NSApp sendEvent:] を呼ぶ。10.11 にある |
| patch-src_ptyxis-util_c-null | そのまま | OS に依存しない |

「使わない」に分けたものは無い。

## 10.11 のために足したもの (7 種)

| パッチ | 内容と根拠 |
|--------|------------|
| patch-agent_ptyxis-agent_c-oldmac-env | .app の起動用プログラム (launcher.c) は GSETTINGS_SCHEMA_DIR・XDG_DATA_DIRS・GDK_PIXBUF_MODULE_FILE を .app の中に向けるが、agent は自分の環境をそのままシェルに渡す。そのままでは、端末で動かした Homebrew や MacPorts の GLib・GTK のプログラムが .app のスキーマや画像のローダーを読む。起動用プログラムが元の値を PTYXIS_OLDMAC_SAVED_<名前> に残し、agent が最初に戻す。GPU の無い Mac で起動用プログラムが設定する GSK_RENDERER=cairo も同じように戻す (r4)。agent 自身はこれらを使わない (.app のスキーマに org.gnome.system.proxy は無い)。tests/check-session.sh の環境変数の項目で確かめる (パッチ無しで 3 つとも .app を指し FAIL、ありで PASS。2026-12-22) |
| patch-agent_ptyxis-run-context_c-iutf8-oldmac | agent がシェルを起動する前に、端末に IUTF8 を設定する。10.11 では、擬似端末の親の側で tcsetattr() を呼ぶと、子が書いてまだ読まれていない出力が捨てられる (値を変えなくても起きる)。VTE は端末を受け取ったときに IUTF8 が無ければ親の側から設定するので、シェルのプロンプトが消えることがある。先に子の側で設定しておけば、VTE は tcsetattr() を呼ばない。VTE の側にも同じ理由のパッチがある (oldmac/patches/vte-0.84.3/0001)。tests/check-session.sh の IUTF8 の項目で確かめる (パッチ無しで -iutf8、ありで iutf8。2026-12-20) |
| patch-src_main_c-oldmac-locale | Finder や Dock から起動すると LANG・LC_ALL・LC_CTYPE が無く、シェルが "C" ロケール (US-ASCII) で動き、日本語のファイル名が ? になる。3 つとも無いときは、利用者の言語と地域から <言語>_<地域>.UTF-8 を LANG に設定する (Terminal.app と同じ)。そのロケールが OS に無ければ LC_CTYPE=UTF-8 にする。tests/check-session.sh の文字コードの項目で確かめる (パッチ無しで US-ASCII、ありで UTF-8、LANG=ja_JP.UTF-8。2026-12-20) |
| patch-src_meson_build-oldmac-locale | 上のロケールの処理のため、macOS のときに CoreFoundation をリンクする |
| patch-src_ptyxis-macos-fullscreen_c | GTK の macOS のバックエンド (gdk/macos/GdkMacosWindow.c の updateToolbarAppearence) は、フルスクリーンのとき、クライアント側で枠を描くウィンドウにも AppKit のタイトルバーを出す (タイトルを表示し、不透明にし、3 つのボタンを出す)。フルスクリーンでは AppKit がタイトルバーを別のウィンドウ (NSToolbarFullScreenWindow) に移し、ポインタが画面の上端に来るとヘッダーバーの上 (上から 22〜60 ピクセル) に滑り込ませる。そのためタイトルが 2 つ見え、ヘッダーバーが下にずれて見え、そこへのクリックは GTK に届かない。updateToolbarAppearence を method_setImplementation で包み、GTK の処理の後で、フルスクリーンのときだけタイトルを隠し、透明にし、ボタンを隠す。タイトルバーのウィンドウは、中身のビュー (contentView) を隠し、クリックを通す。AppKit は滑り込ませるたびに中身を出し直すので、そのウィンドウが動くたび (NSWindowDidMoveNotification) にもう一度隠す。10.11 では、ウィンドウの alphaValue を 0 にしても 1 に戻され、タイトルバーの入れ物 (NSTitlebarContainerView) を隠しても灰色が残った (2026-12-22、tests/check-window-states.sh の画素の検査)。tests/check-window-states.sh で確かめる (GTK だけの見本でタイトル・ボタン・重なり・クリックの項目が FAIL、パッチを当てた Ptyxis で PASS。r1 の Ptyxis では、重なりの項目を足す前の測定でタイトル・ボタン・クリックの項目が FAIL。2026-12-22)。最大化は、パッチ無しでも大きさが visibleFrame と合っていた |
| patch-src_ptyxis-application_c-macos-fullscreen | 起動時 (startup) に上の処理を組み込む。macOS のときだけ |
| patch-src_meson_build-z-macos-fullscreen | 上のファイルを macOS のときのソースに加える。名前の z は、meson.build に当たるほかのパッチの後に当てるため |

パッチは名前の順に当てる。新しいパッチは、その前に当たるパッチを当てた状態のファイルとの `diff -u` で作った。

## ビルドの道具

Ptyxis のビルドには msgfmt (翻訳と .desktop・metainfo の生成) が要る。10.11 にも oldmac-build の prefix にも無いので、
gettext をビルドの道具としてだけ作る (oldmac/scripts/recipes/gettext.sh)。アプリには入らない。
meson のインストールの最後に走る update-desktop-database (Linux のデスクトップのキャッシュの更新) は macOS に無いので、
何もしない代わりのスクリプトを oldmac-port/build-on-mac.sh が置く。
