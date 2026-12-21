/* adw-harness.c - an AdwApplicationWindow with an AdwHeaderBar (title and a
 * menu button with an icon) and an AdwToastOverlay with a label and a toast.
 * Used with check-window.sh to see that libadwaita draws on OS X 10.11. */
#include <adwaita.h>

static void
activate (GtkApplication *app, gpointer data)
{
  GtkWidget *win = adw_application_window_new (app);
  GtkWidget *box = gtk_box_new (GTK_ORIENTATION_VERTICAL, 0);
  GtkWidget *header = adw_header_bar_new ();
  GtkWidget *menu = gtk_menu_button_new ();
  GtkWidget *overlay = adw_toast_overlay_new ();
  GtkWidget *label = gtk_label_new ("libadwaita on OS X 10.11");

  gtk_menu_button_set_icon_name (GTK_MENU_BUTTON (menu), "open-menu-symbolic");
  adw_header_bar_pack_end (ADW_HEADER_BAR (header), menu);
  gtk_widget_set_vexpand (label, TRUE);
  adw_toast_overlay_set_child (ADW_TOAST_OVERLAY (overlay), label);
  gtk_box_append (GTK_BOX (box), header);
  gtk_box_append (GTK_BOX (box), overlay);
  adw_application_window_set_content (ADW_APPLICATION_WINDOW (win), box);
  gtk_window_set_title (GTK_WINDOW (win), "adw-harness");
  gtk_window_set_default_size (GTK_WINDOW (win), 640, 400);
  gtk_window_present (GTK_WINDOW (win));
  adw_toast_overlay_add_toast (ADW_TOAST_OVERLAY (overlay), adw_toast_new ("toast"));
}

int
main (int argc, char **argv)
{
  AdwApplication *app = adw_application_new ("local.oldmac.AdwHarness", G_APPLICATION_NON_UNIQUE);
  g_signal_connect (app, "activate", G_CALLBACK (activate), NULL);
  return g_application_run (G_APPLICATION (app), argc, argv);
}
