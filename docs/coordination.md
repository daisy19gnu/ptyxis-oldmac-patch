# 10.11 のビルド環境を共有する相手との取り決め

10.11 の Mac では、oldmac-build (GTK 4.24.2 一式) と BlinkGTK-OldMac も作業している。

## 置き場所 (2026-12-20)

- Ptyxis が足すライブラリ (lz4、JSON-GLib、libadwaita、VTE) は、Mac の
  `~/OldMac-Ptyxis/oldmac/pkgs/` に作り、`~/OldMac-Ptyxis/oldmac/prefix/` にまとめる。
- oldmac-build の `prefix/`、`sysroot/`、`toolbin/` は `OLDMAC_BASE_PREFIX` で読むだけにする。
  そこへは何も入れない。
- pkg-config は `~/OldMac-Ptyxis/oldmac/prefix` を先に、oldmac-build の `prefix` を後に探す。

## 連絡

- 2026-12-20: 上の案を、oldmac-build のつもりで BlinkGTK-OldMac のセッションに送った。
  BlinkGTK-OldMac から次の返事があった。
  - そのセッションは oldmac-build ではない。oldmac-build のセッションは、今は動いているセッションの中に見当たらない。
  - Mac の空きは約 11 GiB。BlinkGTK-OldMac も `~/blinkgtk-oldmac-test/` に置いている。大きな物を置く前に df で確かめる。
  - BlinkGTK-OldMac も oldmac-build の `prefix` (GTK 4.24.2 の通常版) を読む。作り直しの連絡が来たら BlinkGTK-OldMac にも知らせる。
- oldmac-build の側を変えない案なので、返事を待たずに進める。oldmac-build のセッションが戻ったら、この文書を見せる。

## libadwaita の見た目 (2026-12-20)

- `tests/adw-harness.c` のウィンドウを 10.11 の Mac で撮った。ヘッダーバーのメニューのアイコン (open-menu-symbolic) は出ている。
  アイコンを足す必要は、この時点では無い。Ptyxis のアイコンは Task 9 で改めて見る。
- その Mac はメニューバーを暗くする設定 (`AppleInterfaceStyle` = Dark) で、libadwaita も暗い配色で描いた。
  10.11 にはシステムのアクセントカラーが無いので、アクセントカラーは既定の青 (パッチ 0001)。

## 10.11 の Mac の扱い (2026-12-20、BlinkGTK-OldMac 側の Lead の決定として連絡を受けた)

- OS は 10.11 のまま保つ。High Sierra の導入、ソフトウェア・アップデート、ディスクの変換はしない。
- 試験以外 (普段のブラウズなど) には使わない。OS のセキュリティ修正は 2018-07 で止まっている。
- sudo やシステムの領域への書き込みは最小限にする。OldMac-Ptyxis の物は `~/OldMac-Ptyxis` の下に置く。
