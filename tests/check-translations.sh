#!/bin/sh
# check-translations.sh <.app> - Ptyxis's own messages are Japanese with
#   LANG=ja_JP.UTF-8: Contents/Resources/bin/ptyxis --help (no window
#   needed) must differ from LANG=C and hold non-ASCII text.  This shows
#   that the app's libintl translates at all (oldmac-build's proxy-libintl
#   is built with STUB_ONLY and never does; the app has the intl-shim) and
#   that Ptyxis finds its translations inside the app.
#   Not covered: GLib and GTK are built with -Dnls=disabled in oldmac-build
#   (their messages, such as "Usage:", stay English), and libadwaita and
#   VTE look for theirs at the absolute path of their build.
# Run on the 10.11 Mac.  Exit 0 / 1 / 3.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
APP=${1:?usage: check-translations.sh <.app>}
X="$APP/Contents/Resources/bin/ptyxis"
[ -x "$X" ] || precond "no $X"
c=$(env -i HOME="$HOME" LANG=C "$X" --help 2>/dev/null)
ja=$(env -i HOME="$HOME" LANG=ja_JP.UTF-8 "$X" --help 2>/dev/null)
[ -n "$c" ] || precond "ptyxis --help printed nothing"
usage_ja=$(printf '%s\n' "$ja" | sed -n '1,3p' | grep -v '^$' | head -1)
if [ "$c" != "$ja" ] && printf '%s' "$ja" | LC_ALL=C grep -q '[^ -~[:space:]]'; then
	pass "ptyxis --help is translated with LANG=ja_JP.UTF-8 (\"$usage_ja\")"
else
	fail "ptyxis --help is the same in Japanese as in C (\"$usage_ja\")"
fi
finish
