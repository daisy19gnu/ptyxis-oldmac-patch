/* preedit-harness.c - Japanese input in progress (the preedit) in a VTE
 * terminal on macOS, without a keyboard.
 *
 * XCUITest key presses do not go through the input method, so this
 * program calls the NSTextInputClient methods an input method calls
 * (setMarkedText:selectedRange:replacementRange:, firstRectForCharacter-
 * Range:actualRange:, insertText:replacementRange:) on the GDK view
 * itself.  Outside a key press GDK hands the text to GTK through a
 * synthesized key event (GdkMacosBaseView.c, setMarkedText), so it takes
 * the same path through GtkIMContextQuartz and VTE as typed text.  The
 * values passed (text, selected range) are what this program assumes an
 * input method sends; they are not recorded from one.
 *
 * Steps: prompt only; "にほんご" being typed (cursor at the end);
 * "日本語" converted (one clause, selected); "日本語入力" with the second
 * clause selected; commit.  After each step the terminal is rendered to
 * OUTDIR/<step>.png and checked:
 *   block    the terminal's block cursor (drawn pure red here) must not
 *            be drawn while there is preedit text, as with IM modules
 *            that emit preedit-start (ibus and fcitx5 on Linux)
 *   signals  preedit-start must be emitted when preedit text appears,
 *            and preedit-end when it goes
 *   imrect   firstRectForCharacterRange: (where macOS puts the candidate
 *            window) must give the new position right after the text
 *            changed, not the one from the previous change.  Not fixed
 *            yet: reported as KNOWN, not counted; if it passes it is
 *            reported as FIXED so that the marking can be removed
 *   select   the selected clause (what GTK marks with a double underline)
 *            must have the accent color of the libadwaita theme as its
 *            background, and no other cell may have it, as ibus-mozc
 *            highlights the clause on Linux (it uses a fixed light blue;
 *            here the theme decides).  The character at the preedit
 *            cursor is left out: VTE draws it again with the default
 *            colors and a box (vte.cc, paint_im_preedit_string), on Linux
 *            too, and Mozc puts the cursor at the start of the clause
 * Where the preedit cursor is drawn is printed and saved, not judged.
 * The signals are counted on GtkIMMulticontext, the context VTE uses.
 *
 * Built with -DWITH_PTYXIS_PREEDIT and src/ptyxis-macos-preedit.c from the
 * patched Ptyxis tree, it installs that code first, as Ptyxis does.
 *
 * Usage: preedit-harness OUTDIR
 * Exit:  0 = all checks pass, 1 = a check failed, 3 = could not run
 */
#include <string.h>
#include <gtk/gtk.h>
#include <adwaita.h>
#include <vte/vte.h>
#include <objc/message.h>
#include <objc/runtime.h>

#ifdef GDK_WINDOWING_MACOS
#include <gdk/macos/gdkmacos.h>
#endif

#ifdef WITH_PTYXIS_PREEDIT
#include "ptyxis-macos-preedit.h"
#endif

typedef struct { unsigned long location, length; } Range;
typedef struct { double x, y, w, h; } Rect;
#define NOT_FOUND ((unsigned long) G_MAXLONG)

static const char prompt[] = "user@mac:~$ ";

static GtkWidget *window, *terminal;
static id view;
static const char *outdir;
static int preedit_start, preedit_end, failures, known;
static double base_x = -1;
static GdkRGBA accent;
static Rect at_once;
static int step, wait_frames;

typedef struct {
  const char *name;
  const char *marked;       /* text being composed, or NULL */
  unsigned long sel_loc, sel_len;
  const char *commit;       /* text committed, or NULL */
} Step;

static const Step steps[] = {
  { "0-prompt",    NULL, 0, 0, NULL },
  { "1-composing", "にほんご", 4, 0, NULL },
  { "2-converted", "日本語", 0, 3, NULL },
  { "3-clause2",   "日本語入力", 3, 2, NULL },
  { "4-committed", NULL, 0, 0, "日本語入力" },
};

static void
check (gboolean ok, const char *what)
{
  g_print ("%s %s: %s\n", ok ? "PASS" : "FAIL", steps[step - 1].name, what);
  if (!ok)
    failures++;
}

static id
nsstring (const char *s)
{
  return ((id (*)(id, SEL, const char *)) objc_msgSend)
    ((id) objc_getClass ("NSString"), sel_registerName ("stringWithUTF8String:"), s);
}

static void
set_marked (const char *text, unsigned long sel_loc, unsigned long sel_len)
{
  Range sel = { sel_loc, sel_len }, rep = { NOT_FOUND, 0 };
  ((void (*)(id, SEL, id, Range, Range)) objc_msgSend)
    (view, sel_registerName ("setMarkedText:selectedRange:replacementRange:"),
     nsstring (text), sel, rep);
}

static void
insert_text (const char *text)
{
  Range rep = { NOT_FOUND, 0 };
  ((void (*)(id, SEL, id, Range)) objc_msgSend)
    (view, sel_registerName ("insertText:replacementRange:"), nsstring (text), rep);
}

static Rect
first_rect (void)
{
  Range r = { 0, 0 };
#if defined(__x86_64__)
  /* OldMac: on x86_64 a struct this large (32 bytes) is returned through a
   * hidden pointer, which objc_msgSend_stret passes; with objc_msgSend the
   * arguments are off by one and it crashes (arm64 has no _stret) */
  Rect out;
  ((void (*)(Rect *, id, SEL, Range, Range *)) objc_msgSend_stret)
    (&out, view, sel_registerName ("firstRectForCharacterRange:actualRange:"), r, NULL);
  return out;
#else
  return ((Rect (*)(id, SEL, Range, Range *)) objc_msgSend)
    (view, sel_registerName ("firstRectForCharacterRange:actualRange:"), r, NULL);
#endif
}

static void
check_known (gboolean ok, const char *what)
{
  g_print ("%s %s: %s\n", ok ? "FIXED" : "KNOWN", steps[step - 1].name, what);
  if (!ok)
    known++;
}

static double
rect_column (Rect r)
{
  return (r.x - base_x) / vte_terminal_get_char_width (VTE_TERMINAL (terminal));
}

static gboolean
near (int a, double b)
{
  return ABS (a - (int) (b * 255 + 0.5)) <= 24;
}

/* Columns of the first row where at least half the cell is pure red
 * (block cursor), and where at least a quarter is the accent color (bits
 * in *accent_cols, one per column; the text drawn over the background
 * covers much of a cell). */
static int
block_columns (const char *name, GString *cols, guint64 *accent_cols)
{
  GdkPaintable *paintable = gtk_widget_paintable_new (terminal);
  GtkSnapshot *snapshot = gtk_snapshot_new ();
  int w = gtk_widget_get_width (terminal), h = gtk_widget_get_height (terminal);
  long cw = vte_terminal_get_char_width (VTE_TERMINAL (terminal));
  long ch = vte_terminal_get_char_height (VTE_TERMINAL (terminal));
  GskRenderer *renderer = gtk_native_get_renderer (GTK_NATIVE (window));
  GskRenderNode *node;
  GdkTexture *texture;
  guchar *data;
  gsize stride;
  char *path;
  int found = 0;

  gdk_paintable_snapshot (paintable, snapshot, w, h);
  node = gtk_snapshot_free_to_node (snapshot);
  texture = gsk_renderer_render_texture (renderer, node, &GRAPHENE_RECT_INIT (0, 0, w, h));
  path = g_strdup_printf ("%s/%s.png", outdir, name);
  gdk_texture_save_to_png (texture, path);

  w = gdk_texture_get_width (texture);
  h = gdk_texture_get_height (texture);
  stride = (gsize) w * 4;
  data = g_malloc (stride * h);
  gdk_texture_download (texture, data, stride);   /* B G R A */

  *accent_cols = 0;
  for (long col = 0; col * cw < w; col++)
    {
      long n = 0, nred = 0, nacc = 0;
      for (long y = 0; y < ch && y < h; y++)
        for (long x = col * cw; x < (col + 1) * cw && x < w; x++)
          {
            const guchar *p = data + y * stride + x * 4;
            n++;
            if (p[2] > 200 && p[1] < 60 && p[0] < 60)
              nred++;
            if (near (p[2], accent.red) && near (p[1], accent.green) && near (p[0], accent.blue))
              nacc++;
          }
      if (n && nacc * 4 >= n && col < 64)
        *accent_cols |= G_GUINT64_CONSTANT (1) << col;
      if (n && nred * 2 >= n)
        {
          g_string_append_printf (cols, " %ld", col);
          found++;
        }
    }

  g_print ("  png %s\n", path);
  g_free (data);
  g_free (path);
  g_object_unref (texture);
  gsk_render_node_unref (node);
  g_object_unref (paintable);
  return found;
}

static void
evaluate (const Step *s)
{
  GString *cols = g_string_new (NULL);
  guint64 accent_cols, want = 0;
  int block = block_columns (s->name, cols, &accent_cols);
  Rect settled = first_rect ();

  g_print ("  block cursor columns:%s; preedit-start %d, preedit-end %d\n",
           block ? cols->str : " none", preedit_start, preedit_end);
  g_print ("  accent background columns:");
  for (int c = 0; c < 64; c++)
    if (accent_cols & (G_GUINT64_CONSTANT (1) << c))
      g_print (" %d", c);
  g_print ("%s\n", accent_cols ? "" : " none");

  if (base_x < 0)
    {
      /* No preedit yet: the IM cursor is at the end of the prompt. */
      base_x = settled.x;
      g_print ("  candidate rect x=%.0f y=%.0f (column %zu, the prompt end)\n",
               settled.x, settled.y, strlen (prompt));
      g_string_free (cols, TRUE);
      return;
    }

  g_print ("  candidate rect: column %+.1f from the prompt end right after the change, "
           "%+.1f after the next frames\n", rect_column (at_once), rect_column (settled));

  if (s->marked)
    {
      check (block == 0, "block cursor hidden while composing");
      check (preedit_start == 1, "preedit-start emitted once");
      /* The test text is all double-width: 2 columns a character.  The
       * preedit cursor (GTK: the start of the selection) is drawn boxed
       * with the default colors. */
      for (unsigned long i = s->sel_loc; i < s->sel_loc + s->sel_len; i++)
        if (i != s->sel_loc)
          want |= G_GUINT64_CONSTANT (3) << (strlen (prompt) + 2 * i);
      check (accent_cols == want, s->sel_len
             ? "selected clause, and only it, has the accent background"
             : "no accent background while nothing is selected");
      check_known (at_once.x == settled.x && at_once.y == settled.y,
             "candidate rect up to date right after the change");
    }
  else
    {
      check (block > 0, "block cursor back after the commit");
      check (preedit_end == 1, "preedit-end emitted once");
      check (accent_cols == 0, "no accent background after the commit");
    }
  g_string_free (cols, TRUE);
}

static gboolean
count_signal (GSignalInvocationHint *hint, guint n, const GValue *values, gpointer counter)
{
  if (GTK_IS_IM_MULTICONTEXT (g_value_get_object (&values[0])))
    (*(int *) counter)++;
  return TRUE;
}

static gboolean
tick (GtkWidget *widget, GdkFrameClock *clock, gpointer data)
{
  if (wait_frames-- > 0)
    return G_SOURCE_CONTINUE;

  if (step > 0)
    evaluate (&steps[step - 1]);

  if (step == G_N_ELEMENTS (steps))
    {
      gtk_window_destroy (GTK_WINDOW (window));
      return G_SOURCE_REMOVE;
    }

  g_print ("STEP %s\n", steps[step].name);
  if (steps[step].marked)
    set_marked (steps[step].marked, steps[step].sel_loc, steps[step].sel_len);
  else if (steps[step].commit)
    insert_text (steps[step].commit);
  at_once = first_rect ();

  step++;
  wait_frames = 10;
  return G_SOURCE_CONTINUE;
}

int
main (int argc, char **argv)
{
  GdkRGBA fg, bg, red, black;
  PangoFontDescription *font;
  GdkSurface *surface;
  id nswindow;

  if (argc != 2)
    {
      g_printerr ("usage: %s OUTDIR\n", argv[0]);
      return 3;
    }
  outdir = argv[1];
  gtk_init ();
  adw_init ();
  {
    GdkRGBA *a = adw_style_manager_get_accent_color_rgba (adw_style_manager_get_default ());
    accent = *a;
    gdk_rgba_free (a);
    g_print ("INFO:  libadwaita accent color #%02x%02x%02x\n", (int) (accent.red * 255 + 0.5),
             (int) (accent.green * 255 + 0.5), (int) (accent.blue * 255 + 0.5));
  }

#ifdef WITH_PTYXIS_PREEDIT
  ptyxis_macos_preedit_install ();
  g_print ("INFO:  with src/ptyxis-macos-preedit.c from Ptyxis\n");
#else
  g_print ("INFO:  without the Ptyxis change (GTK and VTE only)\n");
#endif

  window = gtk_window_new ();
  gtk_window_set_default_size (GTK_WINDOW (window), 640, 200);
  terminal = vte_terminal_new ();
  gtk_window_set_child (GTK_WINDOW (window), terminal);

  gdk_rgba_parse (&fg, "#c0c0c0");
  gdk_rgba_parse (&bg, "#000000");
  gdk_rgba_parse (&red, "#ff0000");
  gdk_rgba_parse (&black, "#000000");
  vte_terminal_set_colors (VTE_TERMINAL (terminal), &fg, &bg, NULL, 0);
  vte_terminal_set_color_cursor (VTE_TERMINAL (terminal), &red);
  vte_terminal_set_color_cursor_foreground (VTE_TERMINAL (terminal), &black);
  vte_terminal_set_cursor_blink_mode (VTE_TERMINAL (terminal), VTE_CURSOR_BLINK_OFF);
  font = pango_font_description_from_string ("Menlo 16");
  vte_terminal_set_font (VTE_TERMINAL (terminal), font);
  pango_font_description_free (font);
  vte_terminal_feed (VTE_TERMINAL (terminal), prompt, -1);

  /* VTE's IM context is private; count the signals on every multicontext. */
  g_type_class_ref (GTK_TYPE_IM_CONTEXT);
  g_signal_add_emission_hook (g_signal_lookup ("preedit-start", GTK_TYPE_IM_CONTEXT), 0,
                              count_signal, &preedit_start, NULL);
  g_signal_add_emission_hook (g_signal_lookup ("preedit-end", GTK_TYPE_IM_CONTEXT), 0,
                              count_signal, &preedit_end, NULL);

  gtk_window_present (GTK_WINDOW (window));
  gtk_widget_grab_focus (terminal);
  while (!gtk_widget_get_mapped (window))
    g_main_context_iteration (NULL, TRUE);

#ifdef GDK_WINDOWING_MACOS
  surface = gtk_native_get_surface (GTK_NATIVE (window));
  nswindow = (id) gdk_macos_surface_get_native_window (GDK_MACOS_SURFACE (surface));
#else
  g_printerr ("ERROR: GTK is not the macOS backend\n");
  return 3;
#endif
  view = ((id (*)(id, SEL)) objc_msgSend) (nswindow, sel_registerName ("contentView"));
  if (!((BOOL (*)(id, SEL, SEL)) objc_msgSend)
        (view, sel_registerName ("respondsToSelector:"),
         sel_registerName ("setMarkedText:selectedRange:replacementRange:")))
    {
      g_printerr ("ERROR: the window's content view does not take marked text\n");
      return 3;
    }

  wait_frames = 20;
  gtk_widget_add_tick_callback (terminal, tick, NULL, NULL);
  while (g_list_model_get_n_items (gtk_window_get_toplevels ()) > 0)
    g_main_context_iteration (NULL, TRUE);

  if (step != G_N_ELEMENTS (steps))
    {
      g_printerr ("ERROR: stopped at step %d\n", step);
      return 3;
    }
  g_print ("%s: %d check(s) failed, %d known issue(s)\n",
           failures ? "FAIL" : "PASS", failures, known);
  return failures ? 1 : 0;
}
