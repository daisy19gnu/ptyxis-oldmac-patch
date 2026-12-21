/* icon-harness.c <result file> <names file> <data dir> - with <data dir>
 * (an app's Contents/Resources/share) first in XDG_DATA_DIRS, as the
 * launcher sets it, ask GTK's icon theme for every icon name in <names
 * file> (one per line).  libadwaita is initialised first, so its built-in
 * icons count, as they do in Ptyxis.  Writes "rc=0" or "rc=1 missing: ..."
 * to <result file>.  Built and run by check-icons.sh, inside an .app
 * started with open. */
#include <adwaita.h>
#include <stdio.h>
#include <string.h>

int
main (int argc, char **argv)
{
  char line[256], missing[4096] = "";
  int n = 0, bad = 0;
  GtkIconTheme *theme;
  FILE *in, *out;

  if (argc < 4)
    return 2;
  g_setenv ("XDG_DATA_DIRS", g_strconcat (argv[3], ":/usr/local/share:/usr/share", NULL), TRUE);
  out = fopen (argv[1], "w");
  if (out == NULL)
    return 2;
  adw_init ();
  theme = gtk_icon_theme_get_for_display (gdk_display_get_default ());
  in = fopen (argv[2], "r");
  if (in == NULL)
    {
      fprintf (out, "rc=1 cannot read %s\n", argv[2]);
      return 1;
    }
  while (fgets (line, sizeof line, in))
    {
      line[strcspn (line, "\r\n")] = '\0';
      if (line[0] == '\0' || line[0] == '#')
        continue;
      n++;
      if (!gtk_icon_theme_has_icon (theme, line))
        {
          bad++;
          if (strlen (missing) + strlen (line) + 2 < sizeof missing)
            {
              strcat (missing, " ");
              strcat (missing, line);
            }
        }
    }
  fclose (in);
  if (bad == 0)
    fprintf (out, "rc=0 %d icons\n", n);
  else
    fprintf (out, "rc=1 %d of %d icons missing:%s\n", bad, n, missing);
  fclose (out);
  return 0;
}
