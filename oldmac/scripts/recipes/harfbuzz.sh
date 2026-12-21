# __ASSERT_MACROS_DEFINE_VERSIONS_WITHOUT_UNDERSCORES=0: 10.11 の AssertMacros.h は既定で verify() などの
# 下線なしマクロを定義し、hb-buffer.hh:226 の bool verify(...) とぶつかる
# ("too many arguments provided to function-like macro invocation"、2026-12-12)。AssertMacros.h:1235-1283 の正式な切り替え
. "$R/scripts/recipes/_meson.sh"
EXTRA_CPPFLAGS="-D__ASSERT_MACROS_DEFINE_VERSIONS_WITHOUT_UNDERSCORES=0" \
meson_pkg -Dcoretext=enabled -Dglib=enabled -Dgobject=enabled -Dfreetype=disabled -Dcairo=disabled -Dicu=disabled -Dchafa=disabled -Dtests=disabled -Ddocs=disabled -Dintrospection=disabled -Dutilities=disabled -Dbenchmark=disabled
