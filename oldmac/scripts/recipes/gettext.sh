# gettext: Ptyxis のビルドに msgfmt が要る (翻訳と .desktop・metainfo の生成)。ビルドの道具としてだけ使い、
# アプリには入れない。libintl.h が proxy-libintl のものと重なるので、NO_LINK=1 で作り prefix/ には入れない
# (oldmac-port/build-on-mac.sh が pkgs/gettext-*/bin を PATH に足す)。
# --disable-nls: 道具自身の翻訳は要らず、libintl にも依存させない。静的にして dylib を残さない
$S configure-$NV ./configure --prefix="$PKG" --disable-shared --enable-static --disable-nls \
  --disable-java --disable-csharp --disable-openmp --disable-curses --disable-libasprintf \
  --without-emacs --without-git --without-cvs --without-bzip2 --without-xz
$S make-$NV make -j"$JOBS"
$S install-$NV make install
# Java の .class (文書の例と share/gettext/javaversion.class) は先頭が CAFEBABE で、universal の Mach-O と同じ。
# weakcheck が読めずに止まる。Java は使わない (--disable-java) ので、.class と文書は入れない
rm -rf "$PKG/share/doc"
find "$PKG" -name '*.class' -delete
$S version-$NV "$PKG/bin/msgfmt" --version
