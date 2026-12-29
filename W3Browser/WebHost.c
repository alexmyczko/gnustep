/* WebHost.c - WebKitGTK views embedded as X11 children of GNUstep windows. */
#include "WebHost.h"
#include <stdlib.h>
#include <string.h>
#include <gtk/gtk.h>
#include <gtk/gtkx.h>
#include <gdk/gdkx.h>
#include <webkit2/webkit2.h>
#include <X11/Xlib.h>

#define XEMBED_EMBEDDED_NOTIFY   0
#define XEMBED_WINDOW_ACTIVATE   1
#define XEMBED_WINDOW_DEACTIVATE 2
#define XEMBED_FOCUS_IN          4
#define XEMBED_FOCUS_OUT         5

struct WHView {
  GtkWidget     *plug;
  WebKitWebView *web;
  unsigned long  parent;
  WHCallbacks    cb;
  void          *ctx;
  int            mapped;
  char          *last_find;
};

static Display *xdpy(void)
{
  return gdk_x11_display_get_xdisplay(gdk_display_get_default());
}

int wh_init(int *argc, char ***argv)
{
  /* Must be X11: we reparent into GNUstep's (XWayland) windows. */
  setenv("GDK_BACKEND", "x11", 1);
  /* DMA-BUF rendering into a foreign-parented plug is unreliable. */
  if (!getenv("WEBKIT_DISABLE_DMABUF_RENDERER"))
    setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1", 0);
  return gtk_init_check(argc, argv) ? 1 : 0;
}

void wh_pump(void)
{
  int n = 0;
  while (n++ < 64 && g_main_context_iteration(NULL, FALSE))
    ;
}

static void send_xembed(WHView *v, long msg, long detail)
{
  GdkWindow *gw = gtk_widget_get_window(v->plug);
  if (!gw) return;
  Display *d = xdpy();
  XEvent ev;
  memset(&ev, 0, sizeof ev);
  ev.xclient.type = ClientMessage;
  ev.xclient.window = GDK_WINDOW_XID(gw);
  ev.xclient.message_type = XInternAtom(d, "_XEMBED", False);
  ev.xclient.format = 32;
  ev.xclient.data.l[0] = CurrentTime;
  ev.xclient.data.l[1] = msg;
  ev.xclient.data.l[2] = detail;
  ev.xclient.data.l[3] = (long)v->parent;
  ev.xclient.data.l[4] = 0;
  XSendEvent(d, ev.xclient.window, False, NoEventMask, &ev);
  XFlush(d);
}

/* ---- signal handlers ---- */

static void on_title(GObject *o, GParamSpec *p, gpointer data)
{
  WHView *v = data;
  if (v->cb.title_changed) v->cb.title_changed(v->ctx, webkit_web_view_get_title(v->web));
}

static void on_uri(GObject *o, GParamSpec *p, gpointer data)
{
  WHView *v = data;
  if (v->cb.uri_changed) v->cb.uri_changed(v->ctx, webkit_web_view_get_uri(v->web));
}

static void on_progress(GObject *o, GParamSpec *p, gpointer data)
{
  WHView *v = data;
  if (v->cb.progress)
    v->cb.progress(v->ctx, webkit_web_view_get_estimated_load_progress(v->web),
                   webkit_web_view_is_loading(v->web));
}

static void on_mouse_target(WebKitWebView *w, WebKitHitTestResult *hit,
                            guint mods, gpointer data)
{
  WHView *v = data;
  if (!v->cb.hover_link) return;
  v->cb.hover_link(v->ctx, webkit_hit_test_result_context_is_link(hit)
                   ? webkit_hit_test_result_get_link_uri(hit) : NULL);
}

static gboolean on_button(GtkWidget *w, GdkEventButton *e, gpointer data)
{
  WHView *v = data;
  if (v->cb.clicked) v->cb.clicked(v->ctx);
  return FALSE;
}

static gboolean on_key(GtkWidget *w, GdkEventKey *e, gpointer data)
{
  WHView *v = data;
  /* GNUstep's Command modifier is Alt (Mod1) by default: route those keys
   * to the GNUstep main menu so shortcuts work while the page has focus. */
  if ((e->state & GDK_MOD1_MASK) && v->cb.key_equivalent) {
    guint32 uc = gdk_keyval_to_unicode(gdk_keyval_to_lower(e->keyval));
    if (uc && v->cb.key_equivalent(v->ctx, uc, (e->state & GDK_SHIFT_MASK) != 0))
      return TRUE;
  }
  return FALSE;
}

static GtkWidget *on_create(WebKitWebView *w, WebKitNavigationAction *a, gpointer data)
{
  WHView *v = data;
  if (!v->cb.create_window) return NULL;
  WHView *nv = v->cb.create_window(v->ctx, v);
  return nv ? GTK_WIDGET(nv->web) : NULL;
}

static void on_close(WebKitWebView *w, gpointer data)
{
  WHView *v = data;
  if (v->cb.close_requested) v->cb.close_requested(v->ctx);
}

static gboolean on_load_failed(WebKitWebView *w, WebKitLoadEvent ev, gchar *uri,
                               GError *err, gpointer data)
{
  if (g_error_matches(err, WEBKIT_NETWORK_ERROR, WEBKIT_NETWORK_ERROR_CANCELLED))
    return FALSE;
  if (err->domain == WEBKIT_POLICY_ERROR) return FALSE;
  gchar *esc_u = g_markup_escape_text(uri ? uri : "", -1);
  gchar *esc_m = g_markup_escape_text(err->message, -1);
  gchar *html = g_strdup_printf(
    "<html><head><title>Cannot load document</title></head>"
    "<body style='font-family:serif'><h1>Cannot load document</h1>"
    "<p>The document <tt>%s</tt> could not be retrieved:</p>"
    "<address>%s</address></body></html>", esc_u, esc_m);
  webkit_web_view_load_alternate_html(w, html, uri, NULL);
  g_free(html); g_free(esc_u); g_free(esc_m);
  return TRUE;
}

/* ---- view lifecycle ---- */

WHView *wh_view_new(unsigned long parent_xid, WHView *related,
                    const WHCallbacks *cb, void *ctx)
{
  WHView *v = calloc(1, sizeof *v);
  v->parent = parent_xid;
  if (cb) v->cb = *cb;
  v->ctx = ctx;

  v->plug = gtk_plug_new((Window)parent_xid);
  if (related)
    v->web = WEBKIT_WEB_VIEW(webkit_web_view_new_with_related_view(related->web));
  else
    v->web = WEBKIT_WEB_VIEW(webkit_web_view_new());

  WebKitSettings *s = webkit_web_view_get_settings(v->web);
  webkit_settings_set_enable_developer_extras(s, TRUE);
  webkit_settings_set_javascript_can_open_windows_automatically(s, FALSE);

  gtk_container_add(GTK_CONTAINER(v->plug), GTK_WIDGET(v->web));

  g_signal_connect(v->web, "notify::title", G_CALLBACK(on_title), v);
  g_signal_connect(v->web, "notify::uri", G_CALLBACK(on_uri), v);
  g_signal_connect(v->web, "notify::estimated-load-progress", G_CALLBACK(on_progress), v);
  g_signal_connect(v->web, "notify::is-loading", G_CALLBACK(on_progress), v);
  g_signal_connect(v->web, "mouse-target-changed", G_CALLBACK(on_mouse_target), v);
  g_signal_connect(v->web, "button-press-event", G_CALLBACK(on_button), v);
  g_signal_connect(v->web, "key-press-event", G_CALLBACK(on_key), v);
  g_signal_connect(v->web, "create", G_CALLBACK(on_create), v);
  g_signal_connect(v->web, "close", G_CALLBACK(on_close), v);
  g_signal_connect(v->web, "load-failed", G_CALLBACK(on_load_failed), v);

  gtk_widget_show_all(v->plug);
  gtk_widget_realize(v->plug);

  /* No real XEmbed socket on the other side: act as the embedder ourselves. */
  GdkWindow *gw = gtk_widget_get_window(v->plug);
  if (gw) {
    send_xembed(v, XEMBED_EMBEDDED_NOTIFY, 0);
    XMapWindow(xdpy(), GDK_WINDOW_XID(gw));
    XFlush(xdpy());
    v->mapped = 1;
  }
  return v;
}

void wh_view_destroy(WHView *v)
{
  if (!v) return;
  v->cb.title_changed = NULL; v->cb.uri_changed = NULL; v->cb.hover_link = NULL;
  v->cb.progress = NULL; v->cb.clicked = NULL; v->cb.key_equivalent = NULL;
  v->cb.create_window = NULL; v->cb.close_requested = NULL;
  g_signal_handlers_disconnect_by_data(v->web, v);
  webkit_web_view_stop_loading(v->web);
  gtk_widget_destroy(v->plug);
  g_free(v->last_find);
  free(v);
}

void wh_view_set_geometry(WHView *v, int x, int y, int w, int h)
{
  GdkWindow *gw = gtk_widget_get_window(v->plug);
  if (!gw) return;
  if (w < 1) w = 1;
  if (h < 1) h = 1;
  XMoveResizeWindow(xdpy(), GDK_WINDOW_XID(gw), x, y, w, h);
  XFlush(xdpy());
}

void wh_view_set_visible(WHView *v, int visible)
{
  GdkWindow *gw = gtk_widget_get_window(v->plug);
  if (!gw || (visible ? 1 : 0) == v->mapped) return;
  if (visible) XMapRaised(xdpy(), GDK_WINDOW_XID(gw));
  else         XUnmapWindow(xdpy(), GDK_WINDOW_XID(gw));
  XFlush(xdpy());
  v->mapped = visible ? 1 : 0;
}

/* ---- navigation ---- */

void wh_view_load_uri(WHView *v, const char *uri) { webkit_web_view_load_uri(v->web, uri); }
void wh_view_load_html(WHView *v, const char *html, const char *base)
{ webkit_web_view_load_html(v->web, html, base); }
void wh_view_go_back(WHView *v)    { webkit_web_view_go_back(v->web); }
void wh_view_go_forward(WHView *v) { webkit_web_view_go_forward(v->web); }
int  wh_view_can_go_back(WHView *v)    { return webkit_web_view_can_go_back(v->web); }
int  wh_view_can_go_forward(WHView *v) { return webkit_web_view_can_go_forward(v->web); }
void wh_view_reload(WHView *v) { webkit_web_view_reload(v->web); }
void wh_view_stop(WHView *v)   { webkit_web_view_stop_loading(v->web); }
const char *wh_view_uri(WHView *v)   { return webkit_web_view_get_uri(v->web); }
const char *wh_view_title(WHView *v) { return webkit_web_view_get_title(v->web); }

void   wh_view_set_zoom(WHView *v, double z) { webkit_web_view_set_zoom_level(v->web, z); }
double wh_view_zoom(WHView *v) { return webkit_web_view_get_zoom_level(v->web); }
void   wh_view_set_editable(WHView *v, int e) { webkit_web_view_set_editable(v->web, e); }
int    wh_view_editable(WHView *v) { return webkit_web_view_is_editable(v->web); }

void wh_view_editing_command(WHView *v, const char *cmd)
{
  webkit_web_view_execute_editing_command(v->web, cmd);
}

/* ---- JavaScript ---- */

typedef struct { WHStringResult cb; void *ctx; } JSReq;

static void js_done(GObject *src, GAsyncResult *res, gpointer data)
{
  JSReq *r = data;
  GError *err = NULL;
  JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, &err);
  char *s = NULL;
  if (val) {
    if (!jsc_value_is_undefined(val) && !jsc_value_is_null(val))
      s = jsc_value_to_string(val);
    g_object_unref(val);
  } else {
    g_warning("JavaScript error: %s", err ? err->message : "?");
    g_clear_error(&err);
  }
  if (r->cb) r->cb(r->ctx, s);
  g_free(s);
  g_free(r);
}

void wh_view_run_js(WHView *v, const char *script, WHStringResult cb, void *ctx)
{
  JSReq *r = g_new0(JSReq, 1);
  r->cb = cb; r->ctx = ctx;
  webkit_web_view_evaluate_javascript(v->web, script, -1, NULL, NULL, NULL, js_done, r);
}

/* ---- find ---- */

void wh_view_find(WHView *v, const char *text, int backwards, int ignore_case)
{
  WebKitFindController *fc = webkit_web_view_get_find_controller(v->web);
  guint opts = WEBKIT_FIND_OPTIONS_WRAP_AROUND;
  if (backwards) opts |= WEBKIT_FIND_OPTIONS_BACKWARDS;
  if (ignore_case) opts |= WEBKIT_FIND_OPTIONS_CASE_INSENSITIVE;
  g_free(v->last_find);
  v->last_find = g_strdup(text);
  webkit_find_controller_search(fc, text, opts, G_MAXUINT);
}

void wh_view_find_next(WHView *v)
{ webkit_find_controller_search_next(webkit_web_view_get_find_controller(v->web)); }
void wh_view_find_previous(WHView *v)
{ webkit_find_controller_search_previous(webkit_web_view_get_find_controller(v->web)); }
void wh_view_find_finish(WHView *v)
{ webkit_find_controller_search_finish(webkit_web_view_get_find_controller(v->web)); }

/* ---- print ---- */

void wh_view_print(WHView *v)
{
  WebKitPrintOperation *op = webkit_print_operation_new(v->web);
  webkit_print_operation_run_dialog(op, NULL);
  g_object_unref(op);
}

/* ---- focus: hand X keyboard focus to/from the embedded page ---- */

void wh_view_focus(WHView *v, int focused, unsigned long gnustep_xid)
{
  GdkWindow *gw = gtk_widget_get_window(v->plug);
  if (!gw) return;
  GdkDisplay *gd = gdk_display_get_default();
  gdk_x11_display_error_trap_push(gd);
  if (focused) {
    XSetInputFocus(xdpy(), GDK_WINDOW_XID(gw), RevertToParent, CurrentTime);
    send_xembed(v, XEMBED_WINDOW_ACTIVATE, 0);
    send_xembed(v, XEMBED_FOCUS_IN, 0);
    gtk_widget_grab_focus(GTK_WIDGET(v->web));
  } else {
    send_xembed(v, XEMBED_FOCUS_OUT, 0);
    send_xembed(v, XEMBED_WINDOW_DEACTIVATE, 0);
    if (gnustep_xid)
      XSetInputFocus(xdpy(), (Window)gnustep_xid, RevertToParent, CurrentTime);
  }
  XFlush(xdpy());
  gdk_x11_display_error_trap_pop_ignored(gd);
}
