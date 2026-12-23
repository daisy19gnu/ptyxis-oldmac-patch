#!/bin/sh
# make-session-app.sh <out.app> drawn|blank|undrawn - an app that satisfies every
# item of tests/check-session.sh about the shell (it runs the command after
# -x on a 24x80 pty with IUTF8, in a UTF-8 locale, and loads one library of
# its own) and shows a window: "drawn" has text in it, "blank" has nothing,
# "undrawn" is transparent and shows only the window's buttons, as when
# GTK's drawing never finishes.  It ends with the command.
set -eu
A=$1; KIND=$2
case $KIND in drawn) DEF=-DWITH_TEXT ;; blank) DEF= ;; undrawn) DEF=-DUNDRAWN ;; *) echo "usage: make-session-app.sh <out.app> drawn|blank|undrawn" >&2; exit 64 ;; esac
F=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$A/Contents/MacOS"
B=$(mktemp -d /tmp/make-session-app.XXXXXX)
trap 'rm -rf "$B"' EXIT
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>fx-session</string><key>CFBundleIdentifier</key><string>local.oldmac.fx-session</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>\n' > "$A/Contents/Info.plist"
printf 'int fx_lib (void) { return 0; }\n' > "$B/lib.c"
cat > "$B/main.c" <<'SRC'
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>
#include <util.h>
int fx_lib (void);
int window_main (void);
static void child_ended (int sig) { (void) sig; _exit (0); }
int
main (int argc, char **argv)
{
  const char *cmd = NULL;
  struct winsize ws = { 24, 80, 0, 0 };
  int fd;
  pid_t pid;
  for (int i = 1; i + 1 < argc; i++)
    if (strcmp (argv[i], "-x") == 0)
      cmd = argv[i + 1];
  if (cmd == NULL)
    return 64;
  signal (SIGCHLD, child_ended);
  pid = forkpty (&fd, NULL, NULL, &ws);
  if (pid < 0)
    return 1;
  if (pid == 0)
    {
      struct termios t;
      tcgetattr (0, &t);
      t.c_iflag |= IUTF8;
      tcsetattr (0, TCSANOW, &t);
      setenv ("LANG", "en_US.UTF-8", 1);
      execl ("/bin/sh", "sh", "-c", cmd, (char *) NULL);
      _exit (127);
    }
  return fx_lib () + window_main ();
}
SRC
cc -dynamiclib -install_name @executable_path/libfx.dylib -o "$A/Contents/MacOS/libfx.dylib" "$B/lib.c"
cc -Wall $DEF -Dmain=window_main -c -o "$B/window.o" "$F/../../oldmac/tests/gate-window/fixtures/window.c"
cc -Wall -o "$A/Contents/MacOS/fx-session" "$B/main.c" "$B/window.o" "$A/Contents/MacOS/libfx.dylib" -framework Cocoa
