#include <glib.h>
int main (void) { g_print ("glib-hello %s\n", glib_check_version (2, 0, 0) == NULL ? "ok" : "old"); return 0; }
