/* winstate-harness.m - a window built like Ptyxis's (AdwApplicationWindow,
 * AdwHeaderBar, content below) goes through
 *     normal -> maximized -> normal -> fullscreen -> normal
 * and at each step, once the sizes have stopped changing, prints the
 * geometry seen by AppKit and by GTK and takes a screenshot.
 *
 * Usage: winstate-harness <folder for the PNGs>
 * Built with -DWINSTATE_INJECT -dynamiclib it is a library to load into
 * Ptyxis (DYLD_INSERT_LIBRARIES; WINSTATE_OUT = folder for the PNGs): it
 * waits for Ptyxis's first window, takes its header bar (style class
 * main-header-bar) and terminal (VteTerminal), and runs the same steps on
 * that window.
 * WINSTATE_VIA=appkit makes the steps go through AppKit ([NSWindow
 * performZoom:], toggleFullScreen:), as the window's buttons do.
 * Output: one "stage=..." line per step with the measurements, then
 *   PASS/FAIL lines:
 *   - maximized: the NSWindow frame is the screen's visible frame
 *   - fullscreen: the frame is the screen less its top safe area inset
 *     (the camera housing; 0 where NSScreen has no safeAreaInsets); the
 *     height within 1 point, as AppKit drops the inset's fraction
 *   - every step: GTK's surface has the size of the NSWindow content view
 *   - every step: the header bar's top is the top of the drawn window
 *     (surface transform + header y == 0 without shadow, or == the
 *     shadow's top when not maximized/fullscreen)
 *   - after unmaximize / unfullscreen: the frame of the first step again
 *   - fullscreen: AppKit's own title is not shown together with the
 *     app's header bar (two titles)
 * Exit: 0 all PASS, 1 a FAIL, 3 a precondition failure: the run stops
 *   there and gives no result when the steps did not finish (timeout), when a click posted on the
 *   normal window's header bar does not reach GTK (events are not
 *   delivered), when a capture of the normal window shows no pixel, or when
 *   CGWindowListCreateImage cannot be found (looked up at run time: it is
 *   marked obsolete in newer SDKs).
 * The sizes are sampled every 100 ms; a step is measured when 5 samples
 * in a row are the same (no fixed wait for the animations), and the
 * fullscreen steps only after AppKit has said the change is done. */
#import <AppKit/AppKit.h>
#include <adwaita.h>
#include <gdk/macos/gdkmacos.h>
#include <dlfcn.h>
#include <math.h>

typedef struct {
  NSRect frame, content, layout, screen, visible;
  unsigned long style;
  int zoomed, title_visible, transparent, buttons_visible;
  int surf_w, surf_h, win_w, win_h;
  double tx, ty;
  graphene_rect_t header, body;
  int maximized, fullscreen;
  int nwindows, header_mapped, clicks;
  int overlay_drawn;  /* another window of the app draws over the top of the screen */
  double inset_top;   /* the screen's top safe area inset (camera housing) */
} Sample;

static GtkWindow *win;
static GtkWidget *header, *body;
static int header_clicks, clicks_before_fullscreen;
static const char *outdir;
static int step, stable, fails;
static Sample last, first;
static guint poll_id;
/* WINSTATE_VIA=appkit: the steps go through AppKit (as the window buttons
 * do) instead of gtk_window_maximize() and gtk_window_fullscreen() */
static int via_appkit;
/* Set by AppKit's DidEnter/DidExitFullScreen notification: the fullscreen
 * steps are measured only after it (GTK changes its state when the
 * animation starts, AppKit ends it later) */
static int transition_done;
/* WINSTATE_BREAK=input|capture|capture-api: break one thing on purpose, to
 * check that the harness then stops with a precondition failure instead of
 * judging (input: no event is posted; capture: every captured image is
 * empty; capture-api: the capture function is taken as missing) */
static const char *break_what;
#define BROKEN(what) (g_strcmp0 (break_what, what) == 0)

/* Whether a window puts any visible pixel on screen: its own image (just
 * that window, as the window server composes it) has a pixel with alpha
 * above 8/255 */
typedef CGImageRef (*CreateImageFn) (CGRect, CGWindowListOption, CGWindowID, CGWindowImageOption);
static CreateImageFn create_image;

static void
precondition (const char *why)
{
  printf ("PRECONDITION %s\nrc=3\n", why);
  fflush (stdout);
  exit (3);
}

/* CGWindowListCreateImage is looked up at run time: newer SDKs mark it
 * obsolete, so a direct call would not build there */
static void
find_capture (void)
{
  if (!BROKEN ("capture-api"))
    create_image = (CreateImageFn)dlsym (RTLD_DEFAULT, "CGWindowListCreateImage");
  if (create_image == NULL)
    precondition ("CGWindowListCreateImage is not available: the overlap cannot be measured");
}

/* 1 / 0, or -1 when the window cannot be captured */
static int
window_draws (CGWindowID id)
{
  CGImageRef img = create_image (CGRectNull, kCGWindowListOptionIncludingWindow, id,
                                 kCGWindowImageBoundsIgnoreFraming);
  if (img == NULL)
    return -1;
  if (BROKEN ("capture"))
    {
      CGImageRelease (img);
      return 0;
    }
  size_t w = CGImageGetWidth (img), h = CGImageGetHeight (img);
  unsigned char *px = calloc (w * h, 4);
  CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB ();
  CGContextRef ctx = CGBitmapContextCreate (px, w, h, 8, w * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  int drawn = ctx == NULL ? -1 : 0;
  if (ctx != NULL)
    {
      CGContextDrawImage (ctx, CGRectMake (0, 0, w, h), img);
      for (size_t i = 0; i < w * h && !drawn; i++)
        drawn = px[i * 4 + 3] > 8;
      CGContextRelease (ctx);
    }
  CGColorSpaceRelease (cs);
  CGImageRelease (img);
  free (px);
  return drawn;
}

/* The screen's top safe area inset: macOS 12 and later, 0 before */
static double
top_inset (NSScreen *s)
{
  SEL sel = NSSelectorFromString (@"safeAreaInsets");
  if (s == nil || ![s respondsToSelector:sel])
    return 0;
  NSEdgeInsets (*get) (id, SEL) = (NSEdgeInsets (*) (id, SEL))[s methodForSelector:sel];
  return get (s, sel).top;
}

static NSWindow *
nswindow (void)
{
  GdkSurface *s = gtk_native_get_surface (GTK_NATIVE (win));
  return s ? (NSWindow *)gdk_macos_surface_get_native_window (GDK_MACOS_SURFACE (s)) : nil;
}

static void
sample (Sample *m)
{
  NSWindow *w = nswindow ();
  GdkSurface *s = gtk_native_get_surface (GTK_NATIVE (win));
  memset (m, 0, sizeof *m);
  if (w == nil || s == NULL)
    return;
  m->frame = [w frame];
  m->content = [[w contentView] frame];
  m->layout = [w contentLayoutRect];
  m->screen = [[w screen] frame];
  m->visible = [[w screen] visibleFrame];
  m->inset_top = top_inset ([w screen]);
  m->style = (unsigned long)[w styleMask];
  m->zoomed = [w isZoomed];
  m->title_visible = [w titleVisibility] == NSWindowTitleVisible;
  m->transparent = [w titlebarAppearsTransparent];
  m->buttons_visible = ![[w standardWindowButton:NSWindowCloseButton] isHidden];
  m->surf_w = gdk_surface_get_width (s);
  m->surf_h = gdk_surface_get_height (s);
  m->win_w = gtk_widget_get_width (GTK_WIDGET (win));
  m->win_h = gtk_widget_get_height (GTK_WIDGET (win));
  gtk_native_get_surface_transform (GTK_NATIVE (win), &m->tx, &m->ty);
  if (!gtk_widget_compute_bounds (header, GTK_WIDGET (win), &m->header))
    graphene_rect_init (&m->header, -1, -1, -1, -1);
  if (!gtk_widget_compute_bounds (body, GTK_WIDGET (win), &m->body))
    graphene_rect_init (&m->body, -1, -1, -1, -1);
  m->maximized = gtk_window_is_maximized (win);
  for (NSWindow *o in [NSApp windows])
    if ([o isVisible])
      {
        m->nwindows++;
        /* AppKit's title bar window in fullscreen; the transition overlay
         * (level above normal, only during the animation) is not counted */
        if (o != w && [o level] == NSNormalWindowLevel && [o alphaValue] > 0.01
            && NSIntersectsRect ([o frame], NSMakeRect (0, m->screen.size.height - 80, m->screen.size.width, 80)))
          {
            int d = window_draws ((CGWindowID)[o windowNumber]);
            if (d < 0)
              precondition ("AppKit's other window cannot be captured: the overlap cannot be measured");
            m->overlay_drawn |= d;
          }
      }
  m->header_mapped = gtk_widget_get_mapped (header);
  m->clicks = header_clicks;
  m->fullscreen = gtk_window_is_fullscreen (win);
}

static int
same (const Sample *a, const Sample *b)
{
  return NSEqualRects (a->frame, b->frame) && NSEqualRects (a->content, b->content)
    && a->surf_w == b->surf_w && a->surf_h == b->surf_h
    && a->win_w == b->win_w && a->win_h == b->win_h
    && a->tx == b->tx && a->ty == b->ty
    && a->header.origin.y == b->header.origin.y
    && graphene_rect_equal (&a->body, &b->body)
    && a->maximized == b->maximized && a->fullscreen == b->fullscreen
    && a->title_visible == b->title_visible && a->style == b->style
    && a->buttons_visible == b->buttons_visible && a->clicks == b->clicks
    && a->nwindows == b->nwindows && a->overlay_drawn == b->overlay_drawn && a->header_mapped == b->header_mapped;
}

#define R(r) (int)(r).origin.x, (int)(r).origin.y, (int)(r).size.width, (int)(r).size.height

static void
report (const char *name, const Sample *m)
{
  printf ("stage=%s gtk(max=%d fs=%d) frame=%d,%d %dx%d content=%d,%d %dx%d layout=%d,%d %dx%d "
          "screen=%d,%d %dx%d inset_top=%g visible=%d,%d %dx%d style=0x%lx zoomed=%d title_visible=%d transparent=%d buttons=%d clicks=%d "
          "surface=%dx%d window=%dx%d transform=%g,%g header=%g,%g %gx%g mapped=%d body=%g,%g %gx%g windows=%d\n",
          name, m->maximized, m->fullscreen, R (m->frame), R (m->content), R (m->layout),
          R (m->screen), m->inset_top, R (m->visible), m->style, m->zoomed, m->title_visible, m->transparent, m->buttons_visible, m->clicks,
          m->surf_w, m->surf_h, m->win_w, m->win_h, m->tx, m->ty,
          m->header.origin.x, m->header.origin.y, m->header.size.width, m->header.size.height, m->header_mapped,
          m->body.origin.x, m->body.origin.y, m->body.size.width, m->body.size.height, m->nwindows);
  fflush (stdout);
}


static void
move_pointer (CGPoint p)
{
  if (BROKEN ("input"))
    return;
  CGWarpMouseCursorPosition (p);
  CGEventRef e = CGEventCreateMouseEvent (NULL, kCGEventMouseMoved, p, kCGMouseButtonLeft);
  CGEventPost (kCGHIDEventTap, e);
  CFRelease (e);
}

static void
click_at (CGPoint p)
{
  if (BROKEN ("input"))
    return;
  move_pointer (p);
  for (int i = 0; i < 2; i++)
    {
      CGEventRef e = CGEventCreateMouseEvent (NULL, i == 0 ? kCGEventLeftMouseDown : kCGEventLeftMouseUp,
                                              p, kCGMouseButtonLeft);
      CGEventPost (kCGHIDEventTap, e);
      CFRelease (e);
    }
}

static void
header_pressed (GtkGestureClick *g, int n, double x, double y, gpointer data)
{
  header_clicks++;
}

/* Count the presses that reach the header bar (capture phase: before any
 * button in it takes them) */
static void
watch_header (void)
{
  GtkGesture *g = gtk_gesture_click_new ();
  gtk_event_controller_set_propagation_phase (GTK_EVENT_CONTROLLER (g), GTK_PHASE_CAPTURE);
  g_signal_connect (g, "pressed", G_CALLBACK (header_pressed), NULL);
  gtk_widget_add_controller (header, GTK_EVENT_CONTROLLER (g));
}

static void
dump_views (NSView *v, int depth)
{
  if (v == nil || depth > 4)
    return;
  printf ("  %*sview %s frame=%d,%d %dx%d hidden=%d alpha=%.2f\n", depth * 2, "",
          [NSStringFromClass ([v class]) UTF8String], R ([v frame]), [v isHidden], [v alphaValue]);
  for (NSView *c in [v subviews])
    dump_views (c, depth + 1);
}

/* Every window of the app on screen: the title bar AppKit slides in over a
 * fullscreen window is a window of its own */
static void
list_windows (void)
{
  for (NSWindow *w in [NSApp windows])
    if ([w isVisible])
      printf ("  nswindow %s frame=%d,%d %dx%d level=%ld alpha=%.2f ignores_mouse=%d title=\"%s\"\n",
              [NSStringFromClass ([w class]) UTF8String], R ([w frame]), (long)[w level], [w alphaValue],
              [w ignoresMouseEvents], [[w title] UTF8String] ? [[w title] UTF8String] : "");
  for (NSWindow *w in [NSApp windows])
    if ([w isVisible] && w != nswindow () && [w level] == NSNormalWindowLevel && g_getenv ("WINSTATE_VIEWS"))
      dump_views ([[w contentView] superview], 1);
}


/* What the window looks like when AppKit posts each fullscreen
 * notification, and once more on the next turn of the main loop */
static void
log_note (NSString *name, const char *when)
{
  NSWindow *w = nswindow ();
  printf ("note %s %s: style=0x%lx title_visible=%d transparent=%d\n", [name UTF8String], when,
          (unsigned long)[w styleMask], [w titleVisibility] == NSWindowTitleVisible, [w titlebarAppearsTransparent]);
}

static void
watch_fullscreen_notes (void)
{
  static int done;
  if (done++)
    return;
  for (NSString *n in @[NSWindowWillEnterFullScreenNotification, NSWindowDidEnterFullScreenNotification,
                        NSWindowWillExitFullScreenNotification, NSWindowDidExitFullScreenNotification])
    [[NSNotificationCenter defaultCenter] addObserverForName:n object:nswindow () queue:nil
                                                 usingBlock:^(NSNotification *note) {
      log_note ([note name], "posted");
      if ([[note name] isEqualToString:NSWindowDidEnterFullScreenNotification]
          || [[note name] isEqualToString:NSWindowDidExitFullScreenNotification])
        transition_done = 1;
      dispatch_async (dispatch_get_main_queue (), ^{ log_note ([note name], "after"); });
    }];
  /* Moves of AppKit's other windows (the title bar slid in): class, alpha */
  if (g_getenv ("WINSTATE_VIEWS"))
    [[NSNotificationCenter defaultCenter] addObserverForName:NSWindowDidMoveNotification object:nil queue:nil
                                                 usingBlock:^(NSNotification *note) {
      NSWindow *o = [note object];
      if (o == nswindow ())
        return;
      printf ("note move %s frame=%d,%d %dx%d alpha=%.2f\n", [NSStringFromClass ([o class]) UTF8String],
              R ([o frame]), [o alphaValue]);
      dispatch_async (dispatch_get_main_queue (), ^{
        printf ("note move-after %s alpha=%.2f\n", [NSStringFromClass ([o class]) UTF8String], [o alphaValue]);
      });
    }];
}

static void
expect_that (int ok, const char *what, const char *name)
{
  printf ("%s %s: %s\n", ok ? "PASS" : "FAIL", name, what);
  if (!ok)
    fails++;
}

static void
shot (const char *name)
{
  char *cmd = g_strdup_printf ("/usr/sbin/screencapture -x '%s/%d-%s.png'", outdir, step, name);
  if (system (cmd) != 0)
    printf ("NOTE screenshot failed for %s\n", name);
  g_free (cmd);
}

static const char *names[] = { "normal", "maximized", "unmaximized", "fullscreen", "fullscreen-top",
                               "fullscreen-click", "unfullscreened" };
#define LAST_STEP 6

static void
judge (const char *name, const Sample *m)
{
  int plain = !m->maximized && !m->fullscreen;
  expect_that (m->surf_w == (int)m->content.size.width && m->surf_h == (int)m->content.size.height,
         "GTK's surface has the size of the content view", name);
  /* The drawn window starts at the surface transform (the shadow); its
   * header bar must be at its top. */
  expect_that (m->header.origin.y == 0, "the header bar is at the top of the window", name);
  expect_that (m->body.origin.x >= 0 && m->body.origin.y >= 0
               && m->body.origin.x + m->body.size.width <= m->win_w
               && m->body.origin.y + m->body.size.height <= m->win_h,
               "the content lies inside the window", name);
  if (!plain)
    expect_that (m->tx == 0 && m->ty == 0, "no shadow margin around the window", name);
  if (step == 1)
    expect_that (m->maximized && NSEqualRects (m->frame, m->visible), "the frame is the screen's visible frame", name);
  if (step >= 3 && step <= 5)
    {
      /* AppKit drops the fraction of the inset (seen on macOS 27.3:
       * screen height 1107, inset 33.5, frame height 1073): the height may
       * differ by less than 1 point, the rest must be exact */
      double want_h = m->screen.size.height - m->inset_top;
      expect_that (m->fullscreen && NSEqualPoints (m->frame.origin, m->screen.origin)
                   && m->frame.size.width == m->screen.size.width
                   && fabs (m->frame.size.height - want_h) < 1,
                   "the frame is the whole screen (less the top safe area inset)", name);
      expect_that (!(m->title_visible && gtk_widget_get_mapped (header)),
             "AppKit's title is not shown together with the header bar", name);
      expect_that (!(m->buttons_visible && gtk_widget_get_mapped (header)),
             "AppKit's window buttons are not shown over the header bar", name);
    }
  if (step == 3)
    clicks_before_fullscreen = header_clicks;
  if (step == 4 || step == 5)
    expect_that (!m->overlay_drawn, "AppKit's title bar draws nothing over the header bar", name);
  if (step == 5)
    expect_that (header_clicks > clicks_before_fullscreen, "a click on the header bar under AppKit's title bar reaches GTK", name);
  if (step == 2 || step == LAST_STEP)
    {
      expect_that (NSEqualRects (m->frame, first.frame), "the frame of the first step again", name);
      expect_that (!m->title_visible && m->transparent, "AppKit's title is hidden again", name);
    }
}

static gboolean next_step (gpointer data);

static gboolean
poll_cb (gpointer data)
{
  static int control_wait = -1;
  /* After the control click of the first step: go on once it has reached
   * GTK; after 2 s without it, stop (precondition failure) */
  if (control_wait >= 0)
    {
      if (header_clicks == 0 && ++control_wait < 20)
        return G_SOURCE_CONTINUE;
      if (header_clicks == 0)
        precondition ("a click posted on the header bar of the normal window did not reach GTK in 2 s: "
                      "events are not delivered (the clicks in fullscreen cannot be judged)");
      printf ("control: the click on the normal window's header bar reached GTK\n");
      control_wait = -1;
      poll_id = 0;
      g_idle_add (next_step, NULL);
      return G_SOURCE_REMOVE;
    }
  Sample m;
  sample (&m);
  int want_max = (step == 1), want_fs = (step >= 3 && step <= 5);
  /* While the window changes, note every sample in which GTK and AppKit
   * disagree on the size (seen only during the animations) */
  if (m.surf_w != (int)m.content.size.width || m.surf_h != (int)m.content.size.height)
    printf ("transient %s: surface=%dx%d content=%dx%d frame=%dx%d gtk(max=%d fs=%d)\n", names[step],
            m.surf_w, m.surf_h, (int)m.content.size.width, (int)m.content.size.height,
            (int)m.frame.size.width, (int)m.frame.size.height, m.maximized, m.fullscreen);
  if (step == LAST_STEP && (m.style != last.style || m.title_visible != last.title_visible || m.fullscreen != last.fullscreen))
    printf ("transient %s: style=0x%lx title_visible=%d transparent=%d gtk(fs=%d) frame=%dx%d\n", names[step],
            m.style, m.title_visible, m.transparent, m.fullscreen, (int)m.frame.size.width, (int)m.frame.size.height);
  if (m.maximized != want_max || m.fullscreen != want_fs || !same (&m, &last)
      || ((step == 3 || step == LAST_STEP) && !transition_done))
    {
      last = m;
      stable = 0;
      return G_SOURCE_CONTINUE;
    }
  /* the title bar slides in only after the pointer rests a moment */
  if (++stable < (step == 4 || step == 5 ? 20 : 5))
    return G_SOURCE_CONTINUE;
  report (names[step], &m);
  list_windows ();
  if (step == 0)
    {
      first = m;
      /* The control for the capture: the normal window must show pixels */
      int d = window_draws ((CGWindowID)[nswindow () windowNumber]);
      if (d != 1)
        precondition (d < 0 ? "the normal window cannot be captured: the overlap cannot be measured"
                            : "a capture of the normal window shows no pixel (screen recording not allowed?): "
                              "the overlap cannot be measured");
      printf ("control: a capture of the normal window shows pixels\n");
      watch_header ();
      watch_fullscreen_notes ();
      /* The control for the click in fullscreen: a click on the header bar
       * of the normal window, 35 points below its top, must reach GTK
       * (checked at the next normal step) */
      NSRect f = m.frame;
      click_at (CGPointMake (f.origin.x + f.size.width / 2,
                             m.screen.size.height - (f.origin.y + f.size.height) + 35));
      judge (names[step], &m);
      shot (names[step]);
      control_wait = 0;
      return G_SOURCE_CONTINUE;
    }
  judge (names[step], &m);
  shot (names[step]);
  if (step == 5)
    move_pointer (CGPointMake ([[nswindow () screen] frame].size.width / 2,
                               [[nswindow () screen] frame].size.height / 2));
  poll_id = 0;
  g_idle_add (next_step, NULL);
  return G_SOURCE_REMOVE;
}

static gboolean
next_step (gpointer data)
{
  if (step == LAST_STEP)
    {
      printf ("rc=%d\n", fails ? 1 : 0);
      exit (fails ? 1 : 0);
    }
  step++;
  switch (step)
    {
    case 1: case 2:
      if (via_appkit)
        [nswindow () performZoom:nil];  /* the green button with Option, a double-click on the title */
      else if (step == 1)
        gtk_window_maximize (win);
      else
        gtk_window_unmaximize (win);
      break;
    case 3: case LAST_STEP:
      if (via_appkit)
        [nswindow () toggleFullScreen:nil];  /* the green button */
      else if (step == 3)
        gtk_window_fullscreen (win);
      else
        gtk_window_unfullscreen (win);
      break;
    case 4:
      /* The pointer at the top of the screen: AppKit slides in the title
       * bar, Ptyxis reveals its header bar */
      move_pointer (CGPointMake ([[nswindow () screen] frame].size.width / 2, 0));
      break;
    case 5:
      /* A click 35 points from the top: below the menu bar, on the header
       * bar, where AppKit's title bar lies once it has slid in */
      click_at (CGPointMake ([[nswindow () screen] frame].size.width / 2, 35));
      break;
    default: break;
    }
  stable = 0;
  transition_done = 0;
  memset (&last, 0, sizeof last);
  poll_id = g_timeout_add (100, poll_cb, NULL);
  return G_SOURCE_REMOVE;
}

static gboolean
timeout_cb (gpointer data)
{
  printf ("PRECONDITION the steps did not finish (stuck at %s)\n", names[step]);
  Sample m;
  sample (&m);
  report ("stuck", &m);
  exit (3);
}

#ifndef WINSTATE_INJECT
static void
activate (GtkApplication *app, gpointer data)
{
  GtkWidget *w = adw_application_window_new (app);
  GtkWidget *box = gtk_box_new (GTK_ORIENTATION_VERTICAL, 0);
  GtkWidget *area = gtk_label_new ("winstate-harness");
  header = adw_header_bar_new ();
  body = area;
  gtk_widget_set_vexpand (area, TRUE);
  gtk_box_append (GTK_BOX (box), header);
  gtk_box_append (GTK_BOX (box), area);
  adw_application_window_set_content (ADW_APPLICATION_WINDOW (w), box);
  win = GTK_WINDOW (w);
  gtk_window_set_title (win, "winstate-harness");
  gtk_window_set_default_size (win, 640, 400);
  gtk_window_present (win);
  poll_id = g_timeout_add (100, poll_cb, NULL);
  g_timeout_add_seconds (90, timeout_cb, NULL);
}

int
main (int argc, char **argv)
{
  outdir = argc > 1 ? argv[1] : "/tmp";
  via_appkit = g_strcmp0 (g_getenv ("WINSTATE_VIA"), "appkit") == 0;
  break_what = g_getenv ("WINSTATE_BREAK");
  find_capture ();
  printf ("steps through %s\n", via_appkit ? "AppKit" : "GTK");
  AdwApplication *app = adw_application_new ("local.oldmac.WinstateHarness", G_APPLICATION_NON_UNIQUE);
  g_signal_connect (app, "activate", G_CALLBACK (activate), NULL);
  return g_application_run (G_APPLICATION (app), 1, argv);
}
#else /* WINSTATE_INJECT */

static GtkWidget *
find_widget (GtkWidget *w, const char *type_name, const char *css_class)
{
  if ((type_name && g_type_is_a (G_OBJECT_TYPE (w), g_type_from_name (type_name)) && g_type_from_name (type_name))
      || (css_class && gtk_widget_has_css_class (w, css_class)))
    return w;
  for (GtkWidget *c = gtk_widget_get_first_child (w); c; c = gtk_widget_get_next_sibling (c))
    {
      GtkWidget *f = find_widget (c, type_name, css_class);
      if (f)
        return f;
    }
  return NULL;
}

/* Wait for Ptyxis's window to be mapped with its terminal, then start. */
static gboolean
wait_window (gpointer data)
{
  static int tries;
  if (gtk_is_initialized ())
    {
      GListModel *tl = gtk_window_get_toplevels ();
      for (guint i = 0; i < g_list_model_get_n_items (tl); i++)
        {
          GtkWindow *w = g_list_model_get_item (tl, i);
          g_object_unref (w);
          if (g_strcmp0 (G_OBJECT_TYPE_NAME (w), "PtyxisWindow") != 0 || !gtk_widget_get_mapped (GTK_WIDGET (w)))
            continue;
          header = find_widget (GTK_WIDGET (w), NULL, "main-header-bar");
          body = find_widget (GTK_WIDGET (w), "VteTerminal", NULL);
          if (header == NULL || body == NULL)
            continue;
          win = w;
          printf ("found %s, header %s, terminal %s\n", G_OBJECT_TYPE_NAME (w),
                  G_OBJECT_TYPE_NAME (header), G_OBJECT_TYPE_NAME (body));
          poll_id = g_timeout_add (100, poll_cb, NULL);
          g_timeout_add_seconds (90, timeout_cb, NULL);
          return G_SOURCE_REMOVE;
        }
    }
  if (++tries > 300)
    {
      printf ("PRECONDITION no Ptyxis window with a header bar and a terminal\nrc=3\n");
      exit (3);
    }
  return G_SOURCE_CONTINUE;
}

__attribute__((constructor)) static void
winstate_inject (void)
{
  /* Loaded into the app's launcher too, which has no GLib: do nothing there */
  if (dlsym (RTLD_DEFAULT, "gtk_init") == NULL)
    return;
  outdir = g_getenv ("WINSTATE_OUT") ? g_getenv ("WINSTATE_OUT") : "/tmp";
  setvbuf (stdout, NULL, _IOLBF, 0);
  via_appkit = g_strcmp0 (g_getenv ("WINSTATE_VIA"), "appkit") == 0;
  break_what = g_getenv ("WINSTATE_BREAK");
  find_capture ();
  printf ("steps through %s\n", via_appkit ? "AppKit" : "GTK");
  g_timeout_add (100, wait_window, NULL);
}
#endif
