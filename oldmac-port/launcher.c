/* launcher.c - Contents/MacOS/Ptyxis of the OS X 10.11 Ptyxis.app.
 *
 * The program, the agent, the libraries and their data are in
 * Contents/Resources (make-app.sh).  This points GLib, GTK and gdk-pixbuf
 * at them and then starts Contents/Resources/bin/ptyxis in the same
 * process (execv), so the Dock shows this app for the running Ptyxis.
 *
 * It is a program and not a shell script because open(1) and the Finder
 * on 10.11 refuse an app whose executable is a script (LSOpenURLsWithRole
 * error -10665, 2026-12-20).
 *
 *   GSETTINGS_SCHEMA_DIR   Resources/share/glib-2.0/schemas
 *   XDG_DATA_DIRS          Resources/share, then what was set (or the
 *                          defaults /usr/local/share:/usr/share)
 *   GDK_PIXBUF_MODULE_FILE ~/Library/Caches/Ptyxis-OldMac/loaders.cache
 *
 * gdk-pixbuf needs the absolute paths of its loaders in loaders.cache,
 * and the app can be in any folder, so the cache is written at each start
 * from Resources/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache.in, with
 * @LOADERDIR@ replaced by the loaders' folder.  It is written outside the
 * app so that the app also runs from a read-only place (the .dmg); when
 * the caches folder cannot be written, $TMPDIR is used.
 *
 * macOS adds the argument -psn_<n>_<n> (a process serial number) when a
 * downloaded app is opened for the first time after Gatekeeper's question
 * (seen on 10.13.6 and 10.15.7, not on 11.7.11, 2026-12-25).  Ptyxis would
 * end with "Unknown option", so it is not passed on.
 *
 * Without a GPU (a virtual machine), GTK's OpenGL renderer never finishes
 * its first frame in Apple's software renderer and the window stays empty
 * (10.13.6, 10.15.7, 11.7.11 and 15.8.3, GTK 4.24.2, 2026-12-25).  When no
 * OpenGL renderer of the system is accelerated, GSK_RENDERER=cairo is set,
 * unless the user has set GSK_RENDERER.
 */
#include <OpenGL/OpenGL.h>
#include <errno.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define PIXBUF_DIR "lib/gdk-pixbuf-2.0/2.10.0"
#define PLACEHOLDER "@LOADERDIR@"

static void
die (const char *what, const char *path)
{
  fprintf (stderr, "Ptyxis: %s: %s: %s\n", what, path, strerror (errno));
  exit (1);
}

static char *
read_file (const char *path, size_t *len)
{
  FILE *f = fopen (path, "rb");
  char *buf;
  long n;

  if (f == NULL)
    return NULL;
  if (fseek (f, 0, SEEK_END) != 0 || (n = ftell (f)) < 0 || fseek (f, 0, SEEK_SET) != 0)
    {
      fclose (f);
      return NULL;
    }
  buf = malloc ((size_t) n + 1);
  if (buf == NULL || fread (buf, 1, (size_t) n, f) != (size_t) n)
    {
      free (buf);
      fclose (f);
      return NULL;
    }
  buf[n] = '\0';
  fclose (f);
  *len = (size_t) n;
  return buf;
}

/* The template with every @LOADERDIR@ replaced by dir. */
static char *
fill_template (const char *tmpl, const char *dir)
{
  size_t plen = strlen (PLACEHOLDER), dlen = strlen (dir), count = 0;
  const char *p;
  char *out, *o;

  for (p = tmpl; (p = strstr (p, PLACEHOLDER)) != NULL; p += plen)
    count++;
  out = malloc (strlen (tmpl) + count * dlen + 1);
  if (out == NULL)
    return NULL;
  for (o = out, p = tmpl; ; )
    {
      const char *q = strstr (p, PLACEHOLDER);
      size_t n = q ? (size_t) (q - p) : strlen (p);

      memcpy (o, p, n);
      o += n;
      if (q == NULL)
        break;
      memcpy (o, dir, dlen);
      o += dlen;
      p = q + plen;
    }
  *o = '\0';
  return out;
}

static int
mkdirs (const char *path)
{
  char buf[PATH_MAX];
  char *s;

  if (snprintf (buf, sizeof buf, "%s", path) >= (int) sizeof buf)
    return -1;
  for (s = buf + 1; *s; s++)
    if (*s == '/')
      {
        *s = '\0';
        if (mkdir (buf, 0755) != 0 && errno != EEXIST)
          return -1;
        *s = '/';
      }
  return (mkdir (buf, 0755) == 0 || errno == EEXIST) ? 0 : -1;
}

/* Write content to dir/loaders.cache unless it already holds it.
 * Returns the file's path, or NULL. */
static char *
write_cache (const char *dir, const char *content)
{
  static char path[PATH_MAX];
  char tmp[PATH_MAX];
  size_t len = strlen (content), old_len;
  char *old;
  FILE *f;

  if (mkdirs (dir) != 0)
    return NULL;
  if (snprintf (path, sizeof path, "%s/loaders.cache", dir) >= (int) sizeof path ||
      snprintf (tmp, sizeof tmp, "%s/loaders.cache.%ld", dir, (long) getpid ()) >= (int) sizeof tmp)
    return NULL;
  old = read_file (path, &old_len);
  if (old != NULL && old_len == len && memcmp (old, content, len) == 0)
    {
      free (old);
      return path;
    }
  free (old);
  /* Another copy of the app may be starting: write a new file and
   * rename it over the old one, so nobody reads a half-written cache. */
  f = fopen (tmp, "wb");
  if (f == NULL)
    return NULL;
  if (fwrite (content, 1, len, f) != len || fclose (f) != 0 || rename (tmp, path) != 0)
    {
      unlink (tmp);
      return NULL;
    }
  return path;
}

/* save_env <name>: keep the value <name> had before the launcher, as
 * PTYXIS_OLDMAC_SAVED_<name> = "set:<value>" or "unset".  The agent puts it
 * back before it starts shells (patch-agent_ptyxis-agent_c-oldmac-env), so
 * that programs run in the terminal do not read the app's schemas, data and
 * image loaders. */
static void
save_env (const char *name)
{
  char key[64];
  const char *v = getenv (name);
  char *val;

  snprintf (key, sizeof key, "PTYXIS_OLDMAC_SAVED_%s", name);
  if (v == NULL)
    {
      setenv (key, "unset", 1);
      return;
    }
  val = malloc (strlen (v) + 5);
  if (val == NULL)
    exit (1);
  sprintf (val, "set:%s", v);
  setenv (key, val, 1);
  free (val);
}

/* Whether arg is -psn_<digits>_<digits>. */
static int
is_serial_number (const char *arg)
{
  static const char digits[] = "0123456789";
  size_t n;

  if (strncmp (arg, "-psn_", 5) != 0)
    return 0;
  arg += 5;
  n = strspn (arg, digits);
  if (n == 0 || arg[n] != '_')
    return 0;
  arg += n + 1;
  n = strspn (arg, digits);
  return n > 0 && arg[n] == '\0';
}

/* Whether the system has OpenGL renderers and none of them is a GPU's.
 * (No OpenGL context is made.) */
static int
only_software_gl (void)
{
  CGLRendererInfoObj info;
  GLint i, n = 0, accelerated = 0;

  if (CGLQueryRendererInfo (0xffffffff, &info, &n) != kCGLNoError)
    return 0;
  for (i = 0; i < n && !accelerated; i++)
    if (CGLDescribeRenderer (info, i, kCGLRPAccelerated, &accelerated) != kCGLNoError)
      accelerated = 1;
  CGLDestroyRendererInfo (info);
  return n > 0 && !accelerated;
}

int
main (int argc, char *argv[])
{
  char exe[PATH_MAX], real[PATH_MAX], res[PATH_MAX], buf[PATH_MAX], loaders[PATH_MAX];
  uint32_t size = sizeof exe;
  const char *home = getenv ("HOME");
  const char *data_dirs = getenv ("XDG_DATA_DIRS");
  const char *renderer = getenv ("GSK_RENDERER");
  char *tmpl, *content, *cache = NULL, *s, *xdg;
  size_t len;

  if (_NSGetExecutablePath (exe, &size) != 0)
    {
      fprintf (stderr, "Ptyxis: the path of the launcher is too long\n");
      return 1;
    }
  if (realpath (exe, real) == NULL)
    die ("cannot resolve", exe);
  /* real is .../Ptyxis.app/Contents/MacOS/Ptyxis */
  if ((s = strrchr (real, '/')) == NULL)
    return 1;
  *s = '\0';
  if ((s = strrchr (real, '/')) == NULL)
    return 1;
  *s = '\0';
  if (snprintf (res, sizeof res, "%s/Resources", real) >= (int) sizeof res)
    return 1;

  save_env ("GSETTINGS_SCHEMA_DIR");
  save_env ("XDG_DATA_DIRS");
  save_env ("GDK_PIXBUF_MODULE_FILE");

  snprintf (buf, sizeof buf, "%s/share/glib-2.0/schemas", res);
  setenv ("GSETTINGS_SCHEMA_DIR", buf, 1);

  if (data_dirs == NULL || data_dirs[0] == '\0')
    data_dirs = "/usr/local/share:/usr/share";
  xdg = malloc (strlen (res) + strlen (data_dirs) + 16);
  if (xdg == NULL)
    return 1;
  sprintf (xdg, "%s/share:%s", res, data_dirs);
  setenv ("XDG_DATA_DIRS", xdg, 1);
  free (xdg);

  snprintf (loaders, sizeof loaders, "%s/" PIXBUF_DIR "/loaders", res);
  snprintf (buf, sizeof buf, "%s/" PIXBUF_DIR "/loaders.cache.in", res);
  tmpl = read_file (buf, &len);
  if (tmpl == NULL)
    die ("cannot read", buf);
  content = fill_template (tmpl, loaders);
  free (tmpl);
  if (content == NULL)
    return 1;
  if (home != NULL && home[0] == '/')
    {
      snprintf (buf, sizeof buf, "%s/Library/Caches/Ptyxis-OldMac", home);
      cache = write_cache (buf, content);
    }
  if (cache == NULL)
    {
      const char *t = getenv ("TMPDIR");

      snprintf (buf, sizeof buf, "%s/Ptyxis-OldMac", (t != NULL && t[0] == '/') ? t : "/tmp");
      cache = write_cache (buf, content);
    }
  free (content);
  if (cache != NULL)
    setenv ("GDK_PIXBUF_MODULE_FILE", cache, 1);
  else
    fprintf (stderr, "Ptyxis: cannot write loaders.cache; images may not load\n");

  if ((renderer == NULL || renderer[0] == '\0') && only_software_gl ())
    {
      save_env ("GSK_RENDERER");
      setenv ("GSK_RENDERER", "cairo", 1);
    }

  snprintf (buf, sizeof buf, "%s/bin/ptyxis", res);
  /* (argv ends with NULL, which moves too) */
  if (argc > 1 && is_serial_number (argv[1]))
    memmove (&argv[1], &argv[2], (size_t) (argc - 1) * sizeof argv[0]);
  argv[0] = buf;
  execv (buf, argv);
  die ("cannot start", buf);
  return 1;
}
