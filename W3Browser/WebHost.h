/* WebHost.h - tiny C bridge between GNUstep (ObjC) and WebKitGTK.
 * All GTK/WebKit/X11 code lives in WebHost.c so the Objective-C side never
 * has to include GTK headers. */
#ifndef WEBHOST_H
#define WEBHOST_H

typedef struct WHView WHView;

typedef struct WHCallbacks {
  void (*title_changed)(void *ctx, const char *title);
  void (*uri_changed)(void *ctx, const char *uri);
  void (*hover_link)(void *ctx, const char *uri);          /* NULL = none */
  void (*progress)(void *ctx, double fraction, int loading);
  void (*clicked)(void *ctx);                               /* web area got a click */
  int  (*key_equivalent)(void *ctx, unsigned int unichar, int shift);
  WHView *(*create_window)(void *ctx, WHView *related);     /* target=_blank etc. */
  void (*close_requested)(void *ctx);
} WHCallbacks;

typedef void (*WHStringResult)(void *ctx, const char *result); /* result may be NULL */

int     wh_init(int *argc, char ***argv);
void    wh_pump(void);

WHView *wh_view_new(unsigned long parent_xid, WHView *related,
                    const WHCallbacks *cb, void *ctx);
void    wh_view_destroy(WHView *v);
void    wh_view_set_geometry(WHView *v, int x, int y, int w, int h);
void    wh_view_set_visible(WHView *v, int visible);           /* map/unmap (tabs) */

void    wh_view_load_uri(WHView *v, const char *uri);
void    wh_view_load_html(WHView *v, const char *html, const char *base);
void    wh_view_go_back(WHView *v);
void    wh_view_go_forward(WHView *v);
int     wh_view_can_go_back(WHView *v);
int     wh_view_can_go_forward(WHView *v);
void    wh_view_reload(WHView *v);
void    wh_view_stop(WHView *v);
const char *wh_view_uri(WHView *v);
const char *wh_view_title(WHView *v);

void    wh_view_set_zoom(WHView *v, double z);
double  wh_view_zoom(WHView *v);
void    wh_view_set_editable(WHView *v, int e);
int     wh_view_editable(WHView *v);
void    wh_view_editing_command(WHView *v, const char *cmd); /* Copy, Paste, ... */
void    wh_view_run_js(WHView *v, const char *script, WHStringResult cb, void *ctx);

void    wh_view_find(WHView *v, const char *text, int backwards, int ignore_case);
void    wh_view_find_next(WHView *v);
void    wh_view_find_previous(WHView *v);
void    wh_view_find_finish(WHView *v);

void    wh_view_print(WHView *v);
void    wh_view_focus(WHView *v, int focused, unsigned long gnustep_xid);

#endif
