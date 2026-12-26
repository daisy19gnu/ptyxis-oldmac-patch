#!/bin/sh
# test_launcher.sh - run on the 10.11 Mac (no GUI session needed).
# Builds oldmac-port/launcher.c into a small .app whose bin/ptyxis writes
# down its arguments, and checks what the program receives:
#   - the process serial number (-psn_<n>_<n>) that macOS up to 10.15 adds
#     when an app is opened for the first time after Gatekeeper's question
#     is not passed on (Ptyxis ends with "Unknown option");
#   - every other argument is, unchanged and in order.
# and which renderer it chooses, with the system's list of OpenGL renderers
# replaced by a made-up one (DYLD_INSERT_LIBRARIES):
#   - without a GPU, GSK_RENDERER=cairo, and the earlier value is kept for
#     the agent to give back to the shells;
#   - with a GPU, or when the list cannot be read, or when the user has set
#     GSK_RENDERER, nothing is changed.
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
W=$(mktemp -d /tmp/launcher.XXXXXX)
trap 'rm -rf "$W"' EXIT
C=$W/X.app/Contents
mkdir -p "$C/MacOS" "$C/Resources/bin" "$C/Resources/lib/gdk-pixbuf-2.0/2.10.0"
printf '"@LOADERDIR@/x.so"\n' > "$C/Resources/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache.in"
cc -Wall -Werror -mmacosx-version-min=10.11 -o "$C/MacOS/ptyxis" "$T/../oldmac-port/launcher.c" -framework OpenGL || precond "the launcher does not build"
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

cat > "$W/fake.c" <<'FAKE'
#include <OpenGL/OpenGL.h>
#include <stdlib.h>
/* FAKE_GPU: 0 = only the software renderer, 1 = a GPU after it, error */
static CGLError query (GLuint mask, CGLRendererInfoObj *info, GLint *n)
{
  const char *f = getenv ("FAKE_GPU");
  *info = NULL; *n = 0;
  if (f[0] == 'e') return kCGLBadDisplay;
  *info = (CGLRendererInfoObj) &query; *n = f[0] == '1' ? 2 : 1;
  return kCGLNoError;
}
static CGLError describe (CGLRendererInfoObj info, GLint i, CGLRendererProperty p, GLint *v)
{ *v = p == kCGLRPAccelerated && i == 1; return kCGLNoError; }
static CGLError destroy (CGLRendererInfoObj info) { return kCGLNoError; }
__attribute__ ((used, section ("__DATA,__interpose"))) static struct { const void *new_, *old; } t[] = {
  { query, CGLQueryRendererInfo }, { describe, CGLDescribeRenderer }, { destroy, CGLDestroyRendererInfo } };
FAKE
cc -Wall -Wno-deprecated-declarations -mmacosx-version-min=10.11 -dynamiclib -o "$W/fake.dylib" "$W/fake.c" -framework OpenGL \
	|| precond "the made-up renderer list does not build"
cat > "$C/Resources/bin/ptyxis" <<'RUN'
#!/bin/sh
echo "${GSK_RENDERER-(none)} ${PTYXIS_OLDMAC_SAVED_GSK_RENDERER-(none)}"
RUN
# renderer <description> <GSK_RENDERER and its saved value> <FAKE_GPU> [<variable=value>]
renderer () {
	got=$(env -u GSK_RENDERER ${4+"$4"} HOME="$W" FAKE_GPU="$3" DYLD_INSERT_LIBRARIES="$W/fake.dylib" "$C/MacOS/ptyxis" 2>&1)
	[ "$got" = "$2" ] && pass "$1" || fail "$1: got $got, want $2"
}
renderer "without a GPU, cairo" "cairo unset" 0
renderer "without a GPU, an empty value counts as not set" "cairo set:" 0 GSK_RENDERER=
renderer "without a GPU, the user's choice stays" "gl (none)" 0 GSK_RENDERER=gl
renderer "with a GPU, GTK chooses" "(none) (none)" 1
renderer "with a GPU, the user's choice stays" "gl (none)" 1 GSK_RENDERER=gl
renderer "when the list cannot be read, GTK chooses" "(none) (none)" e
finish
