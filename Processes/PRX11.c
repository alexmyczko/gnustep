#include "PRX11.h"
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <string.h>
#include <stdlib.h>
#include <dlfcn.h>

/* X-Resource extension, loaded at run time (only libXRes.so.1 is needed,
   not its -dev package). Gives the PID of the client that owns a window,
   for programs (GNUstep, for one) that do not set _NET_WM_PID. */
typedef struct { XID client; unsigned int mask; } XResClientIdSpec;
typedef struct { XResClientIdSpec spec; long length; void *value; } XResClientIdValue;
#define XRES_CLIENT_ID_PID_MASK (1 << 1)
static Status (*xresQuery)(Display *, long, XResClientIdSpec *, long *,
                           XResClientIdValue **);
static int (*xresPid)(XResClientIdValue *);
static void (*xresFree)(long, XResClientIdValue *);

static void loadXRes(void)
{
  void *h = dlopen("libXRes.so.1", RTLD_LAZY);
  if (!h)
    return;
  xresQuery = dlsym(h, "XResQueryClientIds");
  xresPid = dlsym(h, "XResGetClientPid");
  xresFree = dlsym(h, "XResClientIdsDestroy");
  if (!xresQuery || !xresPid || !xresFree)
    xresQuery = NULL;
}

static Display *dpy;
static Atom A_CLIENT_LIST, A_WM_NAME, A_UTF8, A_PID, A_TYPE, A_TYPE_NORMAL,
  A_TYPE_DIALOG, A_STATE, A_SKIP_TASKBAR, A_HIDDEN, A_ACTIVE, A_CLOSE,
  A_PROTOCOLS, A_DELETE, A_MAX_V, A_MAX_H, A_WM_STATE, A_CHECK, A_GSATTR;

static int ignore(Display *d, XErrorEvent *e) { (void)d; (void)e; return 0; }

int prx_open(void)
{
  if (dpy)
    return 1;
  dpy = XOpenDisplay(NULL);
  if (!dpy)
    return 0;
#define I(v, n) v = XInternAtom(dpy, n, False)
  I(A_CLIENT_LIST, "_NET_CLIENT_LIST");
  I(A_WM_NAME, "_NET_WM_NAME");
  I(A_UTF8, "UTF8_STRING");
  I(A_PID, "_NET_WM_PID");
  I(A_TYPE, "_NET_WM_WINDOW_TYPE");
  I(A_TYPE_NORMAL, "_NET_WM_WINDOW_TYPE_NORMAL");
  I(A_TYPE_DIALOG, "_NET_WM_WINDOW_TYPE_DIALOG");
  I(A_STATE, "_NET_WM_STATE");
  I(A_SKIP_TASKBAR, "_NET_WM_STATE_SKIP_TASKBAR");
  I(A_HIDDEN, "_NET_WM_STATE_HIDDEN");
  I(A_ACTIVE, "_NET_ACTIVE_WINDOW");
  I(A_CLOSE, "_NET_CLOSE_WINDOW");
  I(A_PROTOCOLS, "WM_PROTOCOLS");
  I(A_DELETE, "WM_DELETE_WINDOW");
  I(A_MAX_V, "_NET_WM_STATE_MAXIMIZED_VERT");
  I(A_MAX_H, "_NET_WM_STATE_MAXIMIZED_HORZ");
  I(A_WM_STATE, "WM_STATE");
  I(A_CHECK, "_NET_SUPPORTING_WM_CHECK");
  I(A_GSATTR, "_GNUSTEP_WM_ATTR");
#undef I
  loadXRes();
  return 1;
}

static unsigned char *prop(Window w, Atom a, Atom type, unsigned long *n)
{
  Atom rt;
  int fmt;
  unsigned long after;
  unsigned char *data = NULL;
  *n = 0;
  if (XGetWindowProperty(dpy, w, a, 0, 65536, False, type, &rt, &fmt, n,
                         &after, &data) != Success || rt == None)
    {
      if (data)
        XFree(data);
      *n = 0;
      return NULL;
    }
  return data;
}

int prx_has_wm(void)
{
  unsigned long n;
  unsigned char *d;
  if (!prx_open())
    return 0;
  d = prop(DefaultRootWindow(dpy), A_CHECK, XA_WINDOW, &n);
  if (d)
    XFree(d);
  return n > 0;
}

static int describe(Window w, PRXWin *o, int strict)
{
  unsigned long n, i;
  unsigned char *d;
  char *name = NULL;

  memset(o, 0, sizeof *o);
  o->wid = w;
  if ((d = prop(w, A_TYPE, XA_ATOM, &n)))
    {
      int ok = 0;
      for (i = 0; i < n; i++)
        if (((Atom *)d)[i] == A_TYPE_NORMAL || ((Atom *)d)[i] == A_TYPE_DIALOG)
          ok = 1;
      XFree(d);
      if (!ok)
        return 0;
    }
  if ((d = prop(w, A_STATE, XA_ATOM, &n)))
    {
      for (i = 0; i < n; i++)
        {
          if (((Atom *)d)[i] == A_SKIP_TASKBAR)
            {
              XFree(d);
              return 0;
            }
          if (((Atom *)d)[i] == A_HIDDEN)
            o->iconic = 1;
        }
      XFree(d);
    }
  if ((d = prop(w, A_WM_NAME, A_UTF8, &n)) && n)
    {
      strncpy(o->title, (char *)d, sizeof o->title - 1);
      XFree(d);
    }
  else
    {
      if (d)
        XFree(d);
      if (XFetchName(dpy, w, &name) && name)
        {
          strncpy(o->title, name, sizeof o->title - 1);
          XFree(name);
        }
    }
  if (!o->title[0])
    return 0;
  if ((d = prop(w, A_PID, XA_CARDINAL, &n)) && n)
    o->pid = (int)((unsigned long *)d)[0];
  if (d)
    XFree(d);
  if (!o->pid && xresQuery)
    {
      XResClientIdSpec spec;
      XResClientIdValue *ids = NULL;
      long nids = 0, j;
      spec.client = w;
      spec.mask = XRES_CLIENT_ID_PID_MASK;
      if (xresQuery(dpy, 1, &spec, &nids, &ids) == Success)
        {
          for (j = 0; j < nids; j++)
            if (ids[j].spec.mask & XRES_CLIENT_ID_PID_MASK)
              o->pid = xresPid(&ids[j]);
          xresFree(nids, ids);
        }
      if (o->pid < 0)
        o->pid = 0;
    }
  if (strict)
    {
      /* GNUstep: flags, style mask, level...; menus and app icons are
         untitled (style bit 0 clear) */
      if ((d = prop(w, A_GSATTR, A_GSATTR, &n)))
        {
          unsigned long *a = (unsigned long *)d;
          int skip = n >= 2 && (a[0] & 1) && !(a[1] & 1);
          XFree(d);
          if (skip)
            return 0;
        }
      /* no window manager: only managed-looking, viewable windows */
      XWindowAttributes wa;
      XWMHints *h;
      if (!XGetWindowAttributes(dpy, w, &wa) || wa.override_redirect
          || wa.map_state != IsViewable)
        return 0;
      if (wa.width < 64 || wa.height < 64)
        return 0;   /* skips GNUstep app icons and similar */
      if ((h = XGetWMHints(dpy, w)))
        {
          if ((h->flags & StateHint) && h->initial_state == WithdrawnState)
            {
              XFree(h);
              return 0;
            }
          XFree(h);
        }
    }
  return 1;
}

int prx_list(PRXWin *out, int max)
{
  Window root, *list = NULL, r2, par;
  unsigned long n, i;
  unsigned int nc, k;
  unsigned char *d;
  int count = 0;
  int (*old)(Display *, XErrorEvent *);

  if (!prx_open())
    return 0;
  old = XSetErrorHandler(ignore);
  root = DefaultRootWindow(dpy);
  if ((d = prop(root, A_CLIENT_LIST, XA_WINDOW, &n)) && n)
    {
      for (i = 0; i < n && count < max; i++)
        if (describe(((Window *)d)[i], &out[count], 0))
          count++;
      XFree(d);
    }
  else
    {
      if (d)
        XFree(d);
      if (XQueryTree(dpy, root, &r2, &par, &list, &nc))
        {
          for (k = 0; k < nc && count < max; k++)
            if (describe(list[k], &out[count], 1))
              count++;
          if (list)
            XFree(list);
        }
    }
  XSync(dpy, False);
  XSetErrorHandler(old);
  return count;
}

static void clientMessage(Window w, Atom type, long d0, long d1, long d2)
{
  XEvent e;
  memset(&e, 0, sizeof e);
  e.xclient.type = ClientMessage;
  e.xclient.window = w;
  e.xclient.message_type = type;
  e.xclient.format = 32;
  e.xclient.data.l[0] = d0;
  e.xclient.data.l[1] = d1;
  e.xclient.data.l[2] = d2;
  XSendEvent(dpy, DefaultRootWindow(dpy), False,
             SubstructureRedirectMask | SubstructureNotifyMask, &e);
}

void prx_activate(unsigned long wid)
{
  int (*old)(Display *, XErrorEvent *);
  if (!prx_open())
    return;
  old = XSetErrorHandler(ignore);
  if (prx_has_wm())
    clientMessage(wid, A_ACTIVE, 2, CurrentTime, 0);
  else
    {
      XMapRaised(dpy, wid);
      XSetInputFocus(dpy, wid, RevertToParent, CurrentTime);
    }
  XSync(dpy, False);
  XSetErrorHandler(old);
}

void prx_close(unsigned long wid)
{
  XEvent e;
  int (*old)(Display *, XErrorEvent *);
  if (!prx_open())
    return;
  old = XSetErrorHandler(ignore);
  if (prx_has_wm())
    clientMessage(wid, A_CLOSE, CurrentTime, 2, 0);
  else
    {
      memset(&e, 0, sizeof e);
      e.xclient.type = ClientMessage;
      e.xclient.window = wid;
      e.xclient.message_type = A_PROTOCOLS;
      e.xclient.format = 32;
      e.xclient.data.l[0] = A_DELETE;
      e.xclient.data.l[1] = CurrentTime;
      XSendEvent(dpy, wid, False, NoEventMask, &e);
    }
  XSync(dpy, False);
  XSetErrorHandler(old);
}

void prx_minimize(unsigned long wid)
{
  int (*old)(Display *, XErrorEvent *);
  if (!prx_open())
    return;
  old = XSetErrorHandler(ignore);
  XIconifyWindow(dpy, wid, DefaultScreen(dpy));
  XSync(dpy, False);
  XSetErrorHandler(old);
}

void prx_maximize(unsigned long wid)
{
  int (*old)(Display *, XErrorEvent *);
  if (!prx_open())
    return;
  old = XSetErrorHandler(ignore);
  clientMessage(wid, A_STATE, 1, A_MAX_V, A_MAX_H);
  XSync(dpy, False);
  XSetErrorHandler(old);
}
