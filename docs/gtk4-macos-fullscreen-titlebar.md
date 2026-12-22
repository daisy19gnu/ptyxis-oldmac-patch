# GTK4 の macOS バックエンド: フルスクリーンで AppKit のタイトルバーがヘッダーバーに重なる

GTK4 を macOS で使うプロジェクト (BlinkGTK-macOS、BlinkGTK-OldMac、macOS-Ptyxis など) と共有するための記録。
2026-12-22 に OldMac-Ptyxis で測った。

## 採取条件

- MacBookAir4,1、OS X 10.11.6、画面 1366x768 (scale 1)
- GTK 4.24.2 (oldmac-build のビルド)、libadwaita 1.10.0、Ptyxis 50.1
- 対象: クライアント側で枠を描くウィンドウ (AdwApplicationWindow + AdwHeaderBar。NSWindow の styleMask に
  FullSizeContentView が付く)
- macOS 27.3 でも同じことが起きる (下の「macOS 27.3 での結果」)。10.11 と 27.3 の間の版は **未確認**

## 症状

- **最大化**: 問題なし。GTK の経路 (gtk_window_maximize) でも AppKit の経路 (performZoom:) でも、frame が
  visibleFrame と一致し、surface の大きさと contentView の大きさも一致した。元に戻すと元の大きさに戻った。
- **フルスクリーン**: 大きさは正しい (frame = 画面)。ただし AppKit のタイトルバーが出る。
  - 測定値: `titleVisibility=visible`、`titlebarAppearsTransparent=NO`、3 つのボタンが表示
  - AppKit はフルスクリーンのタイトルバーを別のウィンドウ `NSToolbarFullScreenWindow` (1366x38) に移す。
    ポインタが画面の上端に来ると、そのウィンドウが上から 22〜60 ピクセルの位置に滑り込み、
    ヘッダーバー (0〜46) に重なる。タイトルが 2 つ見え、ヘッダーバーが下にずれて見える
  - 重なった部分 (y=35) のクリックは GTK に届かない。通常のウィンドウの同じ位置のクリックは届く (対照)
  - フルスクリーンを抜けるアニメーションの間も、不透明なタイトルバーが見える

## 原因

GTK の `-[GdkMacosWindow updateToolbarAppearence]`
(素の gtk-4.24.2 の tarball の gdk/macos/GdkMacosWindow.c:781-814。行番号はツリーで変わる。
oldmac-build のパッチを当てたツリーでは :820-853):

```objc
BOOL is_fullscreen = (style_mask & NSWindowStyleMaskFullScreen) != 0;
BOOL is_csd = !is_fullscreen && (style_mask & NSWindowStyleMaskFullSizeContentView) != 0;
...
[self setTitleVisibility:is_csd ? NSWindowTitleHidden : NSWindowTitleVisible];
[self setTitlebarAppearsTransparent:is_csd];
```

フルスクリーンでは `is_csd` が偽になるので、クライアント側で枠を描くウィンドウにも AppKit のタイトルを出し、
不透明にし、ボタンを出す。この関数は windowDidEnterFullScreen: (同:689)・windowDidExitFullScreen: (同:704)、
setDecorated: (同:751)・setShowStandardWindowButtons: (同:771) から呼ばれる。
遷移中 (`inFullscreenTransition`) は何もしない (同:791)。行番号は 2026-12-22 に素の tarball で確かめた。

## 直し方 (OldMac-Ptyxis r2)

`oldmac-port/patches/patch-src_ptyxis-macos-fullscreen_c` (アプリ側のパッチ。GTK は変えていない):

1. `method_setImplementation` で `updateToolbarAppearence` を包み、GTK の処理の後に、
   遷移中でなく、フルスクリーンで FullSizeContentView のときだけ:
   `setTitleVisibility:NSWindowTitleHidden`・`setTitlebarAppearsTransparent:YES`・3 つのボタンを `setHidden:YES`
2. タイトルバーのウィンドウ (`[[self standardWindowButton:NSWindowCloseButton] window]` が self でないとき) の
   `contentView` を隠し、`setIgnoresMouseEvents:YES` にする
3. AppKit は滑り込ませるたびに中身を出し直すので、`NSWindowDidMoveNotification` (object=nil) を受け、
   動いたのがフルスクリーンの GdkMacosWindow のタイトルバーのウィンドウなら、2 をやり直す

10.11 で **解消しなかった** 方法 (画素の検査で FAIL):

- タイトルバーのウィンドウの `setAlphaValue:0` — 値は 1.00 のまま測れた
- 中の `NSTitlebarContainerView` を隠す、または alphaValue を 0 にする — 灰色の帯が残った
- ウィンドウを `setOpaque:NO` + `clearColor` の背景にし、contentView を 1 回だけ隠す — 滑り込んだ後に測ると contentView の hidden が 0 に戻っていた

残る制限: ポインタが上端にある間は、macOS のメニューバー (0〜22) がヘッダーバーの上部に重なる。
macOS のフルスクリーンの通常の動作。

## 測り方 (tests/check-window-states.sh、tests/winstate-harness.m)

- 状態は normal → maximized → unmaximized → fullscreen → fullscreen-top (ポインタを上端へ) →
  fullscreen-click (y=35 をクリック) → unfullscreened の順
- 100 ms ごとに測り、5 回同じ値が続いたら確定 (上端とクリックの段は 20 回)。フルスクリーンの出入りは、
  GTK の状態ではなく **AppKit の DidEnter/DidExitFullScreen の通知を待つ**。GTK の状態はアニメーションの
  始めに変わるので、それで測ると遷移中の値を拾い、偽の FAIL になった
- 重なりは、タイトルバーのウィンドウ単体の描画結果を `CGWindowListCreateImage` で取り、
  alpha > 8/255 の画素があれば「描いている」と判定する (alphaValue や hidden の値では判定できなかった)
- クリックは `CGEventPost`。10.11 ではアクセシビリティの許可なしで送れた (osascript の System Events は不可)
- 測れないときは、合否を出さずに前提条件エラー (終了コード 3) で止まる: 通常のウィンドウへのクリックが
  2 秒以内に GTK に届かない、通常のウィンドウを撮っても画素が無い、`CGWindowListCreateImage` が見つからない
  (新しい SDK では廃止の扱いなので、実行時に dlsym で探す)。止まらずに判定を続けると、撮影できない環境で
  重なりの項目が誤って PASS する。`WINSTATE_BREAK=input|capture|capture-api` でわざと壊し、止まることを確かめられる
- フルスクリーンの大きさは、画面から `safeAreaInsets` の上端 (カメラ部分。10.11 には無いので 0) を引いて比べる。
  高さは 1 ポイント未満の差を許す (27.3 の実測: 画面の高さ 1107、上端 33.5、frame の高さ 1073)
- 対照: GTK だけの見本ウィンドウ (直していない) でタイトル・ボタン・重なり・クリックの項目が FAIL すること、
  通常のウィンドウのクリックが届くことを毎回確かめる
- アプリへの組み込み: `-Wl,-undefined,dynamic_lookup` で作った dylib を DYLD_INSERT_LIBRARIES で入れ、
  アプリが読み込んだ GTK をそのまま使う。`/usr/bin/env` は SIP で DYLD_* を消すので、tests/env-exec.c を使う

結果 (10.11): パッチを当てた Ptyxis で全項目 PASS (GTK の経路・AppKit の経路の両方)、GTK だけの見本は想定どおり FAIL。

## macOS 27.3 での結果 (2026-12-23、BlinkGTK-macOS の測定)

- 条件: macOS 27.3 (26C62)、Apple M3 の MacBook Air、画面 1710x1107 (カメラ部分あり)、Homebrew の GTK 4.24.2 と
  libadwaita 1.10.0
- GTK だけの見本 (直していない) で、10.11 と同じくタイトル・ボタン・重なり・クリックの項目が FAIL した。
  重なったのは `NSToolbarFullScreenWindow` (0,1041 1710x32)。最大化と、元に戻した後の項目は PASS
- 上の「直し方」と同じ回避を当てた GTK だけの見本では、これらの項目が PASS した (BlinkGTK-OldMac の検査を使用)
- リモートログインから起動したプロセスの `CGEventPost` は、許可が無いと届かなかった。システム設定の
  「システムとアプリの保護の上書き」で、検査用のアプリの制御を許可すると届いた
- パッチを当てた Ptyxis そのものは、27.3 では **未確認**
