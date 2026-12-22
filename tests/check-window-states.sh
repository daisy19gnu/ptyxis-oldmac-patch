#!/bin/sh
# check-window-states.sh [Ptyxis.app] - windows go through maximize and
#   fullscreen and back (tests/winstate-harness.m; see it for the
#   measurements and the checks), in two runs:
#     harness  a window built like Ptyxis's (GTK and libadwaita only).
#              The control: expected to FAIL (GTK shows AppKit's title bar
#              over the header bar in fullscreen); if it passes, GTK has
#              changed
#     *-appkit the same, the steps going through AppKit as the window's
#              buttons do (WINSTATE_VIA=appkit)
#     ptyxis   Ptyxis's own window (must PASS: src/ptyxis-macos-fullscreen.c): the harness, built as a library, is
#              loaded into the app given (DYLD_INSERT_LIBRARIES through
#              tests/env-exec.c), with GSETTINGS_BACKEND=memory so that no
#              setting of the user changes
#   Each runs as an .app started with open (tests/run-and-record.c keeps
#   its output and exit code).  The PNGs of each step are kept in
#   tests/out/winstate-<run>/.
#   WINSTATE_RUNS="a b"  run only these (harness harness-appkit ptyxis ptyxis-appkit)
#   WINSTATE_BREAK=input|capture|capture-api  break one thing on purpose
#                     (each run must then stop with a precondition failure)
#   WINSTATE_VIEWS=1  also print the views of AppKit's other windows (all runs)
#   OLDMAC_PREFIXES  pkg-config directories (default: ~/OldMac-Ptyxis/oldmac/prefix
#                    and ~/oldmac-build/prefix)
# Run on the 10.11 Mac in the GUI session; the window takes the screen
# (fullscreen) for a few seconds.  Exit 0 / 1 / 3 (cannot build or run).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
PREFIXES=${OLDMAC_PREFIXES:-$HOME/OldMac-Ptyxis/oldmac/prefix $HOME/oldmac-build/prefix}
PKG_CONFIG_PATH=""
for p in $PREFIXES; do PKG_CONFIG_PATH=$PKG_CONFIG_PATH${PKG_CONFIG_PATH:+:}$p/lib/pkgconfig; done
export PKG_CONFIG_PATH
PC=$(command -v pkg-config || echo "$HOME/oldmac-build/prefix/bin/pkg-config")
pgrep -x winstate-harness > /dev/null && precond "a winstate-harness is already running"
W=$(mktemp -d /tmp/check-winstate.XXXXXX)
trap 'rm -rf "$W"' EXIT
FLAGS=$("$PC" --cflags --libs gtk4 libadwaita-1 2> "$W/pc.err") || { cat "$W/pc.err"; precond "pkg-config cannot find gtk4 and libadwaita-1"; }
echo "  GTK $("$PC" --modversion gtk4), libadwaita $("$PC" --modversion libadwaita-1)"
PTYXIS_APP=${1:-}
[ -z "$PTYXIS_APP" ] || [ -x "$PTYXIS_APP/Contents/MacOS/ptyxis" ] || precond "no Ptyxis in $PTYXIS_APP"
# absolute: the .app started with open runs in /
[ -z "$PTYXIS_APP" ] || PTYXIS_APP=$(cd "$PTYXIS_APP" && pwd -P)
A=$W/Winstate.app
mkdir -p "$A/Contents/MacOS"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>run-and-record</string><key>CFBundleIdentifier</key><string>local.oldmac.winstate</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' > "$A/Contents/Info.plist"
cc -Wall -o "$A/Contents/MacOS/run-and-record" "$T/run-and-record.c" 2> "$W/cc.err" || { cat "$W/cc.err"; precond "run-and-record does not build"; }
cc -Wall -o "$W/winstate-harness" "$T/winstate-harness.m" $FLAGS -framework AppKit 2> "$W/cc.err" || { cat "$W/cc.err"; precond "the harness does not build"; }
cc -Wall -o "$W/env-exec" "$T/env-exec.c" 2> "$W/cc.err" || { cat "$W/cc.err"; precond "env-exec does not build"; }
runs="harness harness-appkit"
if [ -n "$PTYXIS_APP" ]; then
	# Not linked to GTK: the library uses the GTK the app has loaded
	cc -Wall -dynamiclib -DWINSTATE_INJECT -o "$W/winstate-inject.dylib" "$T/winstate-harness.m" \
		$("$PC" --cflags gtk4 libadwaita-1) -framework AppKit -Wl,-undefined,dynamic_lookup 2> "$W/cc.err" \
		|| { cat "$W/cc.err"; precond "the library does not build"; }
	runs="harness harness-appkit ptyxis ptyxis-appkit"
fi
for run in ${WINSTATE_RUNS:-$runs}; do
	O=$T/out/winstate-$run
	rm -rf "$O"; mkdir -p "$O"
	case $run in *-appkit) via=appkit ;; *) via=gtk ;; esac
	case $run in
	harness*) open -W -n "$A" --args "$W/$run.log" "$W/env-exec" "WINSTATE_VIA=$via" \
		${WINSTATE_VIEWS:+WINSTATE_VIEWS=1} ${WINSTATE_BREAK:+WINSTATE_BREAK=$WINSTATE_BREAK} -- \
		"$W/winstate-harness" "$O" || precond "open failed ($run)" ;;
	ptyxis*) open -W -n "$A" --args "$W/$run.log" "$W/env-exec" "DYLD_INSERT_LIBRARIES=$W/winstate-inject.dylib" \
		"WINSTATE_OUT=$O" "WINSTATE_VIA=$via" GSETTINGS_BACKEND=memory ${WINSTATE_VIEWS:+WINSTATE_VIEWS=1} ${WINSTATE_BREAK:+WINSTATE_BREAK=$WINSTATE_BREAK} -- "$PTYXIS_APP/Contents/MacOS/ptyxis" || precond "open failed ($run)" ;;
	esac
	echo "  === $run ==="
	grep -E '^(steps|control|transient|note |  +view |  nswindow|stage=|PASS|FAIL|NOTE|PRECONDITION|found|rc=)' "$W/$run.log" | sed 's/^/    /'
	r=$(sed -n 's/^rc=//p' "$W/$run.log" 2>/dev/null | head -1)
	case "$run:$r" in
	harness*:1) pass "$run (control, GTK only) fails as expected: the checks detect the problem" ;;
	harness*:0) pass "$run (control) passes: GTK now does this without the Ptyxis patch (NOTE)" ;;
	ptyxis*:0) pass "$run: maximize and fullscreen keep the window's size and show one title" ;;
	ptyxis*:1) fail "$run: maximize or fullscreen (see the FAIL lines above)" ;;
	*) precond "$run: the steps could not finish (rc=$r)" ;;
	esac
done
finish
