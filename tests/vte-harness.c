/* vte-harness.c <result file> [shell command] - a window with a VteTerminal
 * that runs
 *   /bin/echo vte-harness-<pid>
 * (or the shell command, with the text in $VTE_HARNESS_MARKER) and checks
 * that the text appears in the terminal, and that VTE has not written its
 * warning that GnuTLS is not enabled (the scrollback would then be written
 * to disk unencrypted).  Writes "rc=0" (text seen, no warning) or
 * "rc=1 <why>" to the file given as the first argument, then quits.
 * Built and run by check-vte-cross.sh, inside an .app started with open. */
#include <gtk/gtk.h>
#include <vte/vte.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static const char *result_path;
static const char *command;
static char marker[64];
static GtkApplication *app;
static VteTerminal *term;
static int child_status = -1;

static void
finish (const char *result)
{
  FILE *f = fopen (result_path, "w");
  if (f)
    {
      fprintf (f, "%s\n", result);
      fclose (f);
    }
  g_application_quit (G_APPLICATION (app));
}

static gboolean
timeout_cb (gpointer data)
{
  /* Say what was seen, for diagnosis */
  char buf[1024];
  char *text = vte_terminal_get_text_format (term, VTE_FORMAT_TEXT);
  char *flat = g_strescape (text ? text : "(null)", NULL);
  snprintf (buf, sizeof buf,
            "rc=1 timeout: the text did not appear in 15 s (size %ldx%ld, child status %d, text \"%.300s\")",
            vte_terminal_get_column_count (term), vte_terminal_get_row_count (term), child_status, flat);
  g_free (flat);
  g_free (text);
  finish (buf);
  return G_SOURCE_REMOVE;
}

static void
child_exited_cb (VteTerminal *t, int status, gpointer data)
{
  child_status = status;
}

static gboolean
look_cb (gpointer data)
{
  VteTerminal *t = data;
  char *text = vte_terminal_get_text_format (t, VTE_FORMAT_TEXT);
  gboolean seen = text && strstr (text, marker);
  gboolean no_gnutls = text && strstr (text, "GnuTLS not enabled");
  g_free (text);
  if (seen)
    {
      finish (no_gnutls ? "rc=1 VTE warns that GnuTLS is not enabled (the scrollback is written to disk unencrypted)"
                        : "rc=0");
      return G_SOURCE_REMOVE;
    }
  return G_SOURCE_CONTINUE;
}

static void
spawned_cb (VteTerminal *t, GPid pid, GError *error, gpointer data)
{
  if (error)
    {
      char buf[512];
      snprintf (buf, sizeof buf, "rc=1 spawn failed: %s", error->message);
      finish (buf);
    }
}

static void
activate (GtkApplication *a, gpointer data)
{
  GtkWidget *w = gtk_application_window_new (a);
  GtkWidget *t = vte_terminal_new ();

  term = VTE_TERMINAL (t);
  g_signal_connect (t, "child-exited", G_CALLBACK (child_exited_cb), NULL);
  char *echo_argv[] = { "/bin/echo", marker, NULL };
  char *sh_argv[] = { "/bin/sh", "-c", (char *) command, NULL };
  char **envv = g_environ_setenv (g_get_environ (), "VTE_HARNESS_MARKER", marker, TRUE);

  gtk_window_set_default_size (GTK_WINDOW (w), 640, 400);
  gtk_window_set_child (GTK_WINDOW (w), t);
  gtk_window_present (GTK_WINDOW (w));
  vte_terminal_spawn_async (VTE_TERMINAL (t), VTE_PTY_DEFAULT, NULL, command ? sh_argv : echo_argv, envv,
                            G_SPAWN_DEFAULT, NULL, NULL, NULL, -1, NULL, spawned_cb, NULL);
  g_timeout_add (200, look_cb, t);
  g_timeout_add_seconds (15, timeout_cb, NULL);
}

int
main (int argc, char **argv)
{
  if (argc < 2)
    return 2;
  result_path = argv[1];
  command = argc > 2 ? argv[2] : NULL;
  snprintf (marker, sizeof marker, "vte-harness-%ld", (long) getpid ());
  app = gtk_application_new ("local.oldmac.VteHarness", G_APPLICATION_NON_UNIQUE);
  g_signal_connect (app, "activate", G_CALLBACK (activate), NULL);
  return g_application_run (G_APPLICATION (app), 1, argv);
}
