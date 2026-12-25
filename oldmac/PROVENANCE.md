# 写しの出所

この `oldmac/` は、OS X 10.11 向けに GTK4 一式をソースからビルドする仕組みの写しです。
元のリポジトリは非公開です。写しは元を変えずに作り、写しで変えた所は下の表に 1 件ずつ書きます。
元が更新されたときは、この表の commit からの差分を見て写しを更新します。正本は元のリポジトリです。

| 写した物 | 元 | 版 | 写した日 |
|---|---|---|---|
| `scripts/`、`patches/`、`sources.tsv`、`compat/`、`tools/`、`tests/gate-window/`、`tests/gate-window.sh` | oldmac-build | commit 608fd7b77df7ce89c758d8784eaafd13c3b06780 | 2026-12-20 |
| `oldmac_compat/` | BlinkGTK-OldMac の oldmac_compat (git の管理外。下の SHA-256 で特定する) | 下の表 | 2026-12-20 |

`oldmac_compat/` の各ファイル (写した時点):

| ファイル | SHA-256 |
|---|---|
| `oldmac_compat.c` | `6c0a5e3cb5fe4f7b6a1ef6f7add8978552b3001fff0b76fbf9fef6ccc7b1d09f` |
| `oldmac_compat.h` | `4a29ac28712b7f13752de1d67305c827f1a4d50f8e9228bcbac9866ef7a5d807` |
| `test_oldmac_compat.c` | `839e290c43bbe1cc9e0b1775a5e69814d89cf4e579590ad2ad6bd56f582c70f7` |
| `run-tests.sh` | `b5e9ff7b71bec75bdd3d721588b9d1b7ce89b66f1b9f27ae577c2efb22d53fb9` |

## 写しで変えた所

| ファイル | 変えた内容 | 理由 |
|---|---|---|
| `scripts/build.sh`、`scripts/weakcheck.py`、`tests/gate-window.sh`、`tests/gate-window/Makefile` | コメントの機械の名前を「10.11 の Mac」にした | 公開しない情報 (機械の名前) を除くため |
| `scripts/fetch.sh` | コメントの機械の名前を書き換えた。送り先の既定値を外し、`OLDMAC_HOST` の指定を必須にした | 同上 |
| `scripts/make-rpath-bundle.sh` | コメントの例のパスを `/Users/<user>/...` にし、機械の名前を除いた | 個人のパスを除くため |
| `patches/*/*.patch` (8 個) | パッチの説明 (差分より前の部分) の機械の名前を「10.11 の実機」にした。差分は変えていない | 機械の名前を除くため |
| `oldmac_compat/run-tests.sh` | 接続先の名前の制限を外した。Chromium のツリーの既定のパスを外し、`CHROMIUM_SRC` の指定を必須にした。表示の機械の名前を「build」にした | 機械の名前と個人のパスを除くため |
| `scripts/build.sh`、`scripts/recipes/_meson.sh` | `OLDMAC_BASE_PREFIX` を足した。指定すると、既にある prefix を道具 (PATH)・pkg-config・-I/-L/rpath の検索に加え、ここに sysroot/toolbin が無ければその prefix の隣のものを使う。未指定なら元と同じ | GTK 一式を作り直さずに、その上へ Ptyxis の依存だけを足すため |
| `scripts/fetch.sh` | `OLDMAC_SOURCES` (使う sources.tsv) と `OLDMAC_REMOTE_DIR` (送り先) を足した。未指定なら元と同じ | Ptyxis の依存を別の一覧と置き場所で扱うため |
| (配置) | BlinkGTK-OldMac の oldmac_compat を `compat/` から `oldmac_compat/` に移した | oldmac-build の `compat/` と名前が重なるため |
| `scripts/recipes/_meson.sh` | `MESON_LIBRARY` を足した (既定 shared。未指定なら元と同じ) | libadwaita が静的に取り込む ministream を、静的ライブラリとして作るため |
| `tests/gate-window/gatehelper.c`、`tests/gate-window/fixtures/window.c`、`window-png.c` (追加) | 画面収録の許可が無いときは判定しない。左上のウィンドウのボタンを画素から探し、タイトルバーの下の横線 1 本とともに判定から除く。その見本 (`-DUNDRAWN`) を足した | 中身が描かれないウィンドウを `tests/check-session.sh` で見つけるため |
