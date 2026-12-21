/* run-and-record.c - the executable of a test .app: runs a program with its
 * output going to a file, then appends "rc=<exit code>" to that file.
 * On OS X 10.11, open gives an app's output and exit code to no one (its
 * --stdout and --stderr options came in 10.13), and a GUI program started
 * from a remote shell is outside the GUI session; a child of an app started
 * with open is in it.
 *   run-and-record <file> <program> [arguments...]
 */
#include <fcntl.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

int
main (int argc, char **argv)
{
	int fd, status;
	pid_t pid;
	FILE *f;

	if (argc < 3) {
		fprintf (stderr, "usage: run-and-record <file> <program> [arguments...]\n");
		return 64;
	}
	fd = open (argv[1], O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (fd < 0)
		return 3;
	pid = fork ();
	if (pid < 0)
		return 3;
	if (pid == 0) {
		dup2 (fd, 1);
		dup2 (fd, 2);
		close (fd);
		execv (argv[2], argv + 2);
		_exit (127);
	}
	close (fd);
	if (waitpid (pid, &status, 0) < 0)
		return 3;
	f = fopen (argv[1], "a");
	if (f == NULL)
		return 3;
	if (WIFEXITED (status))
		fprintf (f, "rc=%d\n", WEXITSTATUS (status));
	else
		fprintf (f, "rc=signal %d\n", WIFSIGNALED (status) ? WTERMSIG (status) : -1);
	fclose (f);
	return 0;
}
