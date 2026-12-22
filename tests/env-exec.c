/* env-exec.c - env-exec VAR=value... -- program [args]: set the variables
 * and exec the program.  Used instead of /usr/bin/env, which OS X 10.11
 * protects (SIP): DYLD_* variables are removed when it runs. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int
main (int argc, char **argv)
{
	int i;
	for (i = 1; i < argc && strcmp (argv[i], "--") != 0; i++)
		if (putenv (argv[i]) != 0)
			return 127;
	if (i + 1 >= argc) {
		fprintf (stderr, "usage: env-exec VAR=value... -- program [args]\n");
		return 127;
	}
	execv (argv[i + 1], argv + i + 1);
	perror (argv[i + 1]);
	return 127;
}
