#!/bin/sh
# hdiutil-busy.sh - stands in for hdiutil (put first in PATH under that
# name) to make the volume hard to detach, as macOS does when it is still
# examining a new image:
#   BUSY_HOLD=<seconds>  after attach, a process stays in the volume
#   BUSY_REFUSE=1        detach always fails
[ "$1" = detach ] && [ -n "${BUSY_REFUSE:-}" ] && exit 1
/usr/bin/hdiutil "$@" || exit
if [ "$1" = attach ] && [ -n "${BUSY_HOLD:-}" ]; then
	while [ $# -gt 1 ] && [ "$1" != -mountpoint ]; do shift; done
	cd "$2" || exit
	sleep "$BUSY_HOLD" > /dev/null 2>&1 &
fi
exit 0
