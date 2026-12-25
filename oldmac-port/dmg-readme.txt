Ptyxis for OS X 10.11
=====================

Ptyxis は GNOME の端末アプリです。この版は OS X 10.11 (El Capitan) の
Intel Mac 向けで、GTK・libadwaita・VTE などのライブラリをすべて
Ptyxis.app の中に入れています。Homebrew などを入れる必要はありません。

インストール
------------
1. Ptyxis.app を「Applications」フォルダにドラッグします。
2. 初めて開くときは、Control キーを押しながら Ptyxis.app をクリックし、
   「開く」を選びます。「開発元が未確認」と表示されたら、もう一度
   「開く」を押します。この版は署名していません。
   macOS 10.15 では、1 回目の画面に「開く」がありません。「キャンセル」
   を押し、同じ操作をもう一度すると「開く」が出ます。

確認した機種
------------
動作を確認したのは MacBookAir4,1 (Intel HD Graphics 3000) だけです。
画面の描画には、HD Graphics 3000 では cairo を、それ以外では OpenGL を
使います。ほかの機種で表示が崩れるときは、「ターミナル」から次のように
起動すると cairo で描画します。

  GSK_RENDERER=cairo /Applications/Ptyxis.app/Contents/MacOS/ptyxis

GPU の無い仮想マシンの macOS 10.13、10.15、11、15 では、このように
起動しないとウィンドウの中身が表示されません。

既知の制限
----------
- Ptyxis のメニューと設定は、システムの言語で表示されます。GTK と
  libadwaita が出す文字 (ファイルの選択など) は英語のままです。

ライセンスとソース
------------------
Licenses フォルダに、同梱したライブラリのライセンス、版、当てたパッチ、
ソースの入手先を入れています。ソースの tarball とパッチは、この .dmg を
置いた GitHub の Release にあります。

ソースとパッチ: https://github.com/daisy19gnu/ptyxis-oldmac-patch


Ptyxis for OS X 10.11
=====================

Ptyxis is a terminal for GNOME. This build is for Intel Macs with OS X
10.11 (El Capitan). GTK, libadwaita, VTE and the other libraries it uses
are all inside Ptyxis.app; you do not need Homebrew or anything else.

Install
-------
1. Drag Ptyxis.app to the Applications folder.
2. The first time, hold Control, click Ptyxis.app and choose "Open". If
   OS X says the developer cannot be identified, click "Open" again.
   This build is not signed.
   On macOS 10.15 the first dialog has no "Open" button: click "Cancel"
   and do the same again, and the second one has it.

Tested machines
---------------
It has been tested only on a MacBookAir4,1 (Intel HD Graphics 3000).
Ptyxis draws with cairo on HD Graphics 3000 and with OpenGL on other
graphics. If the window does not draw correctly on another Mac, start it
from Terminal like this to draw with cairo:

  GSK_RENDERER=cairo /Applications/Ptyxis.app/Contents/MacOS/ptyxis

In a virtual machine without a GPU (macOS 10.13, 10.15, 11 and 15) the
window stays empty unless it is started like this.

Known limits
------------
- Ptyxis's menus and settings follow the system language. Text that
  GTK and libadwaita show (such as the file chooser) stays in English.

Licenses and source
-------------------
The Licenses folder holds the licenses of the bundled libraries, their
versions, the patches applied, and where their source comes from. The
source tarballs and the patches are in the GitHub Release that holds
this .dmg.

Source and patches: https://github.com/daisy19gnu/ptyxis-oldmac-patch
