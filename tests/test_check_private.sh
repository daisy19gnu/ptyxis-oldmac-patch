#!/bin/sh
# test_check_private.sh - check-private.sh must find each kind of private
# detail in a planted file, and pass on a clean directory.
# The machine names come from a list outside the repository; this test
# writes its own list with made-up names, so no real name is in the repo.
T=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
printf 'hosta\nbuildbox9\n\n# a comment line\nmx\n' > "$W/hosts"
PRIVATE_HOSTS_FILE="$W/hosts"; export PRIVATE_HOSTS_FILE
expect () {  # expect <rc> <description> <dir>
	"$T/check-private.sh" "$3" > "$W/out" 2>&1
	rc=$?
	if [ "$rc" -eq "$1" ]; then echo "PASS $2"; else echo "FAIL $2 (rc=$rc, want $1)"; cat "$W/out"; fails=1; fi
}
mkdir "$W/clean"
printf 'echo hello\nR=$(cd "$(dirname "$0")" && pwd)\n' > "$W/clean/a.sh"
expect 0 "clean directory" "$W/clean"
for line in 'ssh hosta true' 'host=buildbox9' 'scp x mx:' 'git@hosta:x' 'http://buildbox9:3000/x' 'ssh mx' \
            'HOST=${OLDMAC_HOST:-hosta}' 'cp a.mx b' 'addr 192.0.2.10' 'cd /Users/someone/work' 'cd /home/someone/x' 'mail someone@example.org'; do
	d="$W/p$(printf '%s' "$line" | cksum | cut -d' ' -f1)"
	mkdir "$d"; printf '%s\n' "$line" > "$d/f.sh"
	expect 1 "finds: $line" "$d"
done
# Author lines of upstream patches are attribution and stay; the same
# address elsewhere is still found.
mkdir "$W/attr"; printf 'From: A B <a@example.org>\nSigned-off-by: C <c@example.org>\nReviewed-by: D <d@example.org>\n' > "$W/attr/0001-x.patch"
expect 0 "author lines in a .patch are allowed" "$W/attr"
mkdir "$W/attr2"; printf 'contact a@example.org\n' > "$W/attr2/0001-x.patch"
expect 1 "other addresses in a .patch are found" "$W/attr2"
mkdir "$W/attr3"; printf 'From: A B <a@example.org>\n' > "$W/attr3/notes.txt"
expect 1 "author-like lines outside a .patch are found" "$W/attr3"
# Words that only contain a machine name as part of a longer word must not match.
mkdir "$W/words"; printf 'hostab buildbox90 mxx parameters html5\n' > "$W/words/f.txt"
expect 0 "no match inside longer words" "$W/words"
# In a git work tree, files git ignores are never published and are skipped;
# files that are tracked or not yet added are checked.
mkdir "$W/repo" && git -C "$W/repo" init -q && printf '/out/\n' > "$W/repo/.gitignore"
mkdir "$W/repo/out"; printf 'ssh hosta\n' > "$W/repo/out/log.txt"
expect 0 "git-ignored files are skipped" "$W/repo"
printf 'ssh hosta\n' > "$W/repo/new.sh"
expect 1 "untracked files that are not ignored are checked" "$W/repo"
# Without the list of machine names the check cannot measure: rc 3, never PASS.
PRIVATE_HOSTS_FILE="$W/no-such-file" expect 3 "missing list of machine names" "$W/clean"
printf '\n# only a comment\n' > "$W/empty"
PRIVATE_HOSTS_FILE="$W/empty" expect 3 "list without names" "$W/clean"
# The check itself and this test must hold no real machine name: the names
# live only in the list outside the repository (read here if present).
REAL="${HOME}/.config/ptyxis-oldmac/private-hosts"
if [ -r "$REAL" ]; then
	if grep -v -E '^[[:space:]]*(#|$)' "$REAL" | grep -q -w -F -f - "$T/check-private.sh" "$T/test_check_private.sh"; then
		echo "FAIL the check or its test names a real machine"; fails=1
	else
		echo "PASS the check and its test name no real machine"
	fi
else
	echo "NOTE $REAL not found; the real names were not compared"
fi
exit $fails
