#!/bin/sh
# check-session.sh <.app> - start the app the way Finder does (open, no LANG
#   in the environment) with "--standalone -x /bin/sh <script>".  The script
#   writes "locale charmap" once and "stty size" once a second for 6 seconds,
#   then "done", and stays until the window has been captured.  Checks:
#   - the script ran to the end: the shell was not ended early;
#   - the first and the last "stty size" are not "0 0";
#   - the shell's character set is UTF-8 (Japanese file names are shown);
#   - IUTF8 is already set on the terminal when the shell starts: on OS X
#     10.11 a later tcsetattr() on the pty master (VTE sets IUTF8 if it is
#     not set) discards what the shell has written, e.g. its prompt;
#   - every .dylib/.so the app's processes have mapped is inside the app,
#     /usr/lib or /System (lsof);
#   - the window is drawn: it is not a single colour (the shell runs even
#     when the app's drawing never finishes).  The picture is kept in
#     tests/out/session-<app>.png;
#   - no new crash report for ptyxis appeared.
#   ALLOW_ABSOLUTE=1  accept libraries outside the app (before bundling)
# Exit 0 / 1 / 3 (the app is already running, open fails, or nothing failed
# but the window cannot be captured, e.g. the screen is locked).
T=$(cd "$(dirname "$0")" && pwd)
. "$T/lib.sh"
APP=${1:?usage: check-session.sh <.app>}
# The path as the filesystem returns it, which is how lsof and ps show it:
# links resolved (/tmp is /private/tmp) and names as HFS+ stores them
# (decomposed: "プ" is "フ" + U+309A).  The shell's own pwd keeps the
# spelling it was given, and then no library matches.
APP=$(cd "$APP" 2>/dev/null && /bin/pwd -P) || precond "no such app: $1"
EXE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist" 2>/dev/null) || precond "no CFBundleExecutable"
pgrep -x "$EXE" > /dev/null && precond "$EXE is already running"
need_gatehelper
SHOT=$T/out/session-$(basename "$APP" .app).png
mkdir -p "$T/out" && rm -f "$SHOT" "$SHOT.txt"
W=$(mktemp -d /tmp/check-session.XXXXXX)
REPORTS=$HOME/Library/Logs/DiagnosticReports
crashes () { ls "$REPORTS" 2>/dev/null | grep -i -c -E '^(ptyxis|ptyxis-agent)_'; }
before=$(crashes)
cat > "$W/run.sh" <<RUN
# grep -E with anchors: on 10.11, grep -x with two -e patterns matches only the first
echo "iutf8 \$(stty -a | tr ' ' '\\n' | grep -E '^-?iutf8\$')" >> "$W/out.txt"
echo "env LANG=\${LANG-} LC_ALL=\${LC_ALL-} LC_CTYPE=\${LC_CTYPE-}" >> "$W/out.txt"
echo "charmap \$(locale charmap)" >> "$W/out.txt"
# The launcher points these into the app for Ptyxis; the shell must get the
# values from before the launcher, or a GLib program run in the terminal
# (Homebrew's, MacPorts') reads the app's schemas and loaders
for v in GSETTINGS_SCHEMA_DIR XDG_DATA_DIRS GDK_PIXBUF_MODULE_FILE GSK_RENDERER; do
	eval "echo \"appenv \$v=\\\${\$v-}\"" >> "$W/out.txt"
done
for i in 1 2 3 4 5 6; do
	echo "\$i \$(stty size)" >> "$W/out.txt"
	sleep 1
done
echo done >> "$W/out.txt"
i=0
while [ ! -e "$W/captured" ]; do
	[ \$i -ge 120 ] && { touch "$W/expired"; break; }
	sleep 0.5; i=\$((i + 1))
done
RUN
pids=""
cleanup () { for p in $pids; do kill "$p" 2>/dev/null; done; rm -rf "$W"; }
trap cleanup EXIT
open -n "$APP" --args --standalone -x "/bin/sh $W/run.sh" || precond "open failed"
# Wait for the script to finish (at most 30 s), recording the libraries of
# the app's processes while they run.
i=0
while [ $i -lt 60 ]; do
	# (by name too: open starts an app in /private/tmp as /tmp/...)
	pids=$({ pgrep -f "$APP/"; pgrep -x "$EXE"; } | sort -u | tr '\n' ' ')
	# lsof writes bytes outside ASCII as the text \xNN: turn them back
	for p in $pids; do lsof -p "$p" -Fn 2>/dev/null | sed -n 's/^n//p' \
		| /usr/bin/perl -pe 's/\\x([0-9a-fA-F]{2})/chr(hex($1))/ge' >> "$W/maps"; done
	grep -q '^done$' "$W/out.txt" 2>/dev/null && break
	sleep 0.5; i=$((i + 1))
done
# The window, while the script keeps the app open
shot=""
main=$(pgrep -nx "$EXE")
if [ -n "$main" ]; then
	# (1 second: open fails with -10810 when the helper ends at once)
	t0=$(date +%s)
	open -W -n "$HELPER" --args "$main" 1 "$SHOT" 2> "$W/open.err"
	i=0
	while [ ! -s "$SHOT.txt" ] && [ $i -lt 20 ]; do sleep 0.5; i=$((i + 1)); done
	[ -s "$SHOT.txt" ] || cat "$W/open.err"
	t1=$(($(date +%s) - t0))
	shot=$(cat "$SHOT.txt" 2>/dev/null)
	# the app was allowed to end before the picture: it says nothing
	[ -e "$W/expired" ] && shot="the capture took $t1 s and the app had ended"
fi
touch "$W/captured"
sleep 1
echo "  the script wrote:"; sed 's/^/    /' "$W/out.txt" 2>/dev/null
grep -q '^done$' "$W/out.txt" 2>/dev/null && pass "the shell ran for 6 seconds" \
	|| fail "the shell ended after $(grep -c '^[0-9]' "$W/out.txt" 2>/dev/null || echo 0) of 6 seconds"
first=$(sed -n 's/^1 //p' "$W/out.txt" 2>/dev/null)
last=$(grep '^[0-9]' "$W/out.txt" 2>/dev/null | tail -1 | cut -d' ' -f2-)
case "$first" in ''|'0 0') fail "the first stty size is '$first'" ;; *) pass "the first stty size is $first" ;; esac
case "$last" in ''|'0 0') fail "the last stty size is '$last'" ;; *) pass "the last stty size is $last" ;; esac
cs=$(sed -n 's/^charmap //p' "$W/out.txt" 2>/dev/null)
[ "$cs" = UTF-8 ] && pass "the shell's character set is UTF-8" || fail "the shell's character set is '$cs', not UTF-8"
leak=$(grep '^appenv ' "$W/out.txt" 2>/dev/null | grep -E '/Contents/Resources/|/Ptyxis-OldMac/' | sed 's/^appenv //')
# (GSK_RENDERER=cairo is the launcher's too, unless the session has it)
gsk=$(sed -n 's/^appenv GSK_RENDERER=//p' "$W/out.txt" 2>/dev/null)
[ "$gsk" = "$(launchctl getenv GSK_RENDERER)" ] || leak="$leak GSK_RENDERER=$gsk"
if ! grep -q '^appenv ' "$W/out.txt" 2>/dev/null; then
	fail "the shell's environment was not recorded"
elif [ -n "$leak" ]; then
	fail "the shell got the launcher's variables: $(echo $leak)"
else
	pass "the shell does not get the launcher's variables"
fi
iu=$(sed -n 's/^iutf8 //p' "$W/out.txt" 2>/dev/null)
[ "$iu" = iutf8 ] && pass "IUTF8 is set when the shell starts" || fail "IUTF8 is '${iu:-unknown}' when the shell starts (its first output can be lost)"
libs=$(sort -u "$W/maps" 2>/dev/null | grep -E '\.(dylib|so)$')
if [ -z "$libs" ]; then
	fail "no library of the app was seen (the app did not run)"
else
	bad=$(printf '%s\n' "$libs" | grep -v -E "^($APP/|/usr/lib/|/System/)")
	if [ -n "$bad" ] && [ "${ALLOW_ABSOLUTE:-0}" != 1 ]; then
		printf '%s\n' "$bad" | sed 's/^/    /'
		fail "libraries from outside the app were loaded"
	else
		pass "$(printf '%s\n' "$libs" | wc -l | tr -d ' ') libraries loaded, none from outside the app${bad:+ (outside accepted: ALLOW_ABSOLUTE)}"
	fi
fi
unmeasured=""
case "$main:$shot" in
:*) fail "no window: $EXE was not running after the script" ;;
*:rc=0\ *) pass "the window is drawn" ;;
*:rc=1[012]\ *) fail "the window is not drawn: ${shot#* }" ;;
*) unmeasured=${shot:-gatehelper gave no result} ;;
esac
after=$(crashes)
[ "$after" -le "$before" ] && pass "no new crash report" || fail "$((after - before)) new crash report(s) in $REPORTS"
[ -n "$unmeasured" ] && [ "$_fails" -eq 0 ] && precond "the window could not be judged: $unmeasured"
[ -n "$unmeasured" ] && echo "NOTE the window could not be judged: $unmeasured"
finish
