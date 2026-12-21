/* intl-shim.c - a libintl.8.dylib with the interface of proxy-libintl
 * (the g_libintl_* functions that GLib, GTK, libadwaita and the rest call
 * through its libintl.h) that hands every call to GNU libintl, linked in
 * statically.
 *
 * Why: oldmac-build's proxy-libintl is built with -DSTUB_ONLY
 * (proxy-libintl-0.5/meson.build), so it never translates and the 10.11
 * Ptyxis showed English with LANG=ja_JP.UTF-8 (tests/check-translations.sh,
 * 2026-12-22).  The app's copy of libintl.8.dylib is replaced with this
 * file (oldmac-port/make-app.sh); the libraries are not rebuilt.
 */
extern char *libintl_gettext (const char *msgid);
extern char *libintl_dgettext (const char *domain, const char *msgid);
extern char *libintl_dcgettext (const char *domain, const char *msgid, int category);
extern char *libintl_ngettext (const char *msgid, const char *plural, unsigned long n);
extern char *libintl_dngettext (const char *domain, const char *msgid, const char *plural, unsigned long n);
extern char *libintl_dcngettext (const char *domain, const char *msgid, const char *plural, unsigned long n, int category);
extern char *libintl_textdomain (const char *domain);
extern char *libintl_bindtextdomain (const char *domain, const char *dir);
extern char *libintl_bind_textdomain_codeset (const char *domain, const char *codeset);

#define EXPORT __attribute__ ((visibility ("default")))

EXPORT char *g_libintl_gettext (const char *msgid) { return libintl_gettext (msgid); }
EXPORT char *g_libintl_dgettext (const char *domain, const char *msgid) { return libintl_dgettext (domain, msgid); }
EXPORT char *g_libintl_dcgettext (const char *domain, const char *msgid, int category) { return libintl_dcgettext (domain, msgid, category); }
EXPORT char *g_libintl_ngettext (const char *msgid, const char *plural, unsigned long n) { return libintl_ngettext (msgid, plural, n); }
EXPORT char *g_libintl_dngettext (const char *domain, const char *msgid, const char *plural, unsigned long n) { return libintl_dngettext (domain, msgid, plural, n); }
EXPORT char *g_libintl_dcngettext (const char *domain, const char *msgid, const char *plural, unsigned long n, int category) { return libintl_dcngettext (domain, msgid, plural, n, category); }
EXPORT char *g_libintl_textdomain (const char *domain) { return libintl_textdomain (domain); }
EXPORT char *g_libintl_bindtextdomain (const char *domain, const char *dir) { return libintl_bindtextdomain (domain, dir); }
EXPORT char *g_libintl_bind_textdomain_codeset (const char *domain, const char *codeset) { return libintl_bind_textdomain_codeset (domain, codeset); }
/* proxy-libintl frees its current domain here; GNU libintl needs nothing */
EXPORT void _proxy_libintl_deinit (void) { }
