#!/bin/sh
# test_launcher.sh - run on the 10.11 Mac (no GUI session needed).
# Builds oldmac-port/launcher.c into a small .app whose bin/ptyxis writes
# down its arguments, and checks what the program receives:
#   - the process serial number (-psn_<n>_<n>) that macOS up to 10.15 adds
#     when an app is opened for the first time after Gatekeeper's question
#     is not passed on (Ptyxis ends with "Unknown option");
#   - every other argument is, unchanged and in order.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
W=$(mktemp -d /tmp/launcher.XXXXXX)
trap 'rm -rf "$W"' EXIT
C=$W/X.app/Contents
mkdir -p "$C/MacOS" "$C/Resources/bin" "$C/Resources/lib/gdk-pixbuf-2.0/2.10.0"
printf '"@LOADERDIR@/x.so"\n' > "$C/Resources/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache.in"
cc -Wall -Werror -mmacosx-version-min=10.11 -o "$C/MacOS/ptyxis" "$T/../oldmac-port/launcher.c" || precond "the launcher does not build"
cat > "$C/Resources/bin/ptyxis" <<'RUN'
#!/bin/sh
for a in "$@"; do printf '[%s]' "$a"; done
RUN
chmod +x "$C/Resources/bin/ptyxis"
# gets <description> <arguments the program must get> <arguments given...>
# (HOME is the work folder: loaders.cache is not written to the user's)
gets () {
	what=$1; want=$2; shift 2
	got=$(HOME=$W "$C/MacOS/ptyxis" "$@" 2>&1)
	[ "$got" = "$want" ] && pass "$what" || fail "$what: got $got, want $want"
}
gets "no arguments" ""
gets "the process serial number alone is dropped" "" -psn_0_151589
gets "the arguments after it stay" "[--standalone][-x][sh a b]" -psn_0_151589 --standalone -x "sh a b"
gets "only the first argument is looked at" "[-x][-psn_0_1]" -x -psn_0_1
gets "another option that begins alike stays" "[-psn_x]" -psn_x
gets "a number with something after it stays" "[-psn_0_1a]" -psn_0_1a
finish
