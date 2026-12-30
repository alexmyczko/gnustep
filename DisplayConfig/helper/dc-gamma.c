/* dc-gamma - software brightness / contrast / gamma / colour temperature
 * for Wayland compositors.  Part of DisplayConfig.app.
 *
 *   dc-gamma NAME=B,C,G[,R,G,B] ...   set (B brightness, C contrast,
 *                                     G gamma, R,G,B channel gains)
 *   dc-gamma --query                  print current settings
 *   dc-gamma --stop                   restore everything
 *   dc-gamma --list                   outputs and supported protocols
 *   dc-gamma --foreground ...         don't fork (debugging)
 *
 * The compositor drops the settings when the client disconnects, so the
 * first call stays in the background as a daemon listening on
 * $XDG_RUNTIME_DIR/dc-gamma-$WAYLAND_DISPLAY.sock; later calls hand their
 * arguments to it (no flicker).  The daemon exits when every output is
 * back to neutral (1,1,1,1,1,1).
 *
 * Methods: wlr-gamma-control-unstable-v1 ramps (sway, river, wayfire,
 * labwc, ...): everything works.  If the compositor refuses (Hyprland
 * >= 0.4x) it falls back to hyprland-ctm-control-v1, a 3x3 colour matrix:
 * brightness and the channel gains work, contrast and gamma cannot.
 *
 * Ramp: y = clamp(((x^(1/G) - 0.5) * C + 0.5) * B) * gain[channel]
 * Replies: "ok NAME ramp SIZE" | "ok NAME ctm" | "ok NAME off" | "error: ..."
 */
#define _GNU_SOURCE
#include <errno.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <wayland-client.h>
#include "wlr-gamma-control-unstable-v1-client-protocol.h"
#ifdef HAVE_HYPRLAND_CTM
#include "hyprland-ctm-control-v1-client-protocol.h"
#endif

struct out {
  struct wl_output *wl;
  uint32_t gname;
  char *name, *desc;
  struct zwlr_gamma_control_v1 *gc;
  uint32_t size;
  int failed;          /* gamma control refused */
  int method;          /* 0 off, 1 ramp, 2 ctm */
  double v[6];         /* b c g r g b */
  struct out *next;
};

static struct wl_display *dpy;
static struct wl_registry *reg;
static struct out *outs = NULL;
static struct zwlr_gamma_control_manager_v1 *mgr = NULL;
static uint32_t ctm_name = 0, ctm_ver = 0;
static char sockpath[108];
#ifdef HAVE_HYPRLAND_CTM
static struct hyprland_ctm_control_manager_v1 *ctm = NULL;
static int ctm_blocked = 0;
static void ctm_blocked_ev(void *d, struct hyprland_ctm_control_manager_v1 *m)
{
  ctm_blocked = 1;
}
static const struct hyprland_ctm_control_manager_v1_listener ctm_listener = {
  ctm_blocked_ev
};
#endif

static void o_geometry(void *d, struct wl_output *o, int32_t x, int32_t y,
                       int32_t pw, int32_t ph, int32_t sp, const char *mk,
                       const char *md, int32_t tr) {}
static void o_mode(void *d, struct wl_output *o, uint32_t f, int32_t w,
                   int32_t h, int32_t r) {}
static void o_done(void *d, struct wl_output *o) {}
static void o_scale(void *d, struct wl_output *o, int32_t f) {}
static void o_name(void *d, struct wl_output *o, const char *n)
{
  struct out *x = d;
  free(x->name);
  x->name = strdup(n);
}
static void o_desc(void *d, struct wl_output *o, const char *n)
{
  struct out *x = d;
  free(x->desc);
  x->desc = strdup(n);
}
static const struct wl_output_listener o_listener = {
  o_geometry, o_mode, o_done, o_scale, o_name, o_desc
};

static void reg_global(void *d, struct wl_registry *r, uint32_t name,
                       const char *iface, uint32_t ver)
{
  if (strcmp(iface, wl_output_interface.name) == 0 && ver >= 4)
    {
      struct out *x = calloc(1, sizeof *x);
      int i;
      for (i = 0; i < 6; i++)
        x->v[i] = 1;
      x->gname = name;
      x->wl = wl_registry_bind(r, name, &wl_output_interface, 4);
      wl_output_add_listener(x->wl, &o_listener, x);
      x->next = outs;
      outs = x;
    }
  else if (strcmp(iface, zwlr_gamma_control_manager_v1_interface.name) == 0)
    mgr = wl_registry_bind(r, name, &zwlr_gamma_control_manager_v1_interface, 1);
  else if (strcmp(iface, "hyprland_ctm_control_manager_v1") == 0)
    {
      ctm_name = name;            /* bound on demand */
      ctm_ver = ver;
    }
}

static void reg_remove(void *d, struct wl_registry *r, uint32_t name)
{
  struct out **p = &outs, *x;
  while ((x = *p) != NULL)
    {
      if (x->gname == name)
        {
          *p = x->next;
          if (x->gc)
            zwlr_gamma_control_v1_destroy(x->gc);
          wl_output_release(x->wl);
          free(x->name);
          free(x->desc);
          free(x);
          return;
        }
      p = &x->next;
    }
}
static const struct wl_registry_listener reg_listener = { reg_global, reg_remove };

static void g_size(void *d, struct zwlr_gamma_control_v1 *g, uint32_t size)
{
  ((struct out *)d)->size = size;
}
static void g_failed(void *d, struct zwlr_gamma_control_v1 *g)
{
  ((struct out *)d)->failed = 1;
}
static const struct zwlr_gamma_control_v1_listener g_listener = { g_size, g_failed };

static int neutral(const double *v)
{
  int i;
  for (i = 0; i < 6; i++)
    if (fabs(v[i] - 1.0) > 0.0005)
      return 0;
  return 1;
}

static int make_ramp(struct out *x)
{
  size_t n = x->size, bytes = n * 3 * sizeof(uint16_t), i;
  uint16_t *ramp;
  int fd = memfd_create("dc-gamma", MFD_CLOEXEC), ch;
  if (fd < 0)
    return -1;
  if (ftruncate(fd, bytes) < 0)
    {
      close(fd);
      return -1;
    }
  ramp = mmap(NULL, bytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
  if (ramp == MAP_FAILED)
    {
      close(fd);
      return -1;
    }
  for (i = 0; i < n; i++)
    {
      double v = n > 1 ? (double)i / (n - 1) : 0;
      v = pow(v, 1.0 / x->v[2]);
      v = ((v - 0.5) * x->v[1] + 0.5) * x->v[0];
      if (v < 0) v = 0;
      if (v > 1) v = 1;
      for (ch = 0; ch < 3; ch++)
        {
          double w = v * x->v[3 + ch];
          if (w > 1) w = 1;
          ramp[ch * n + i] = (uint16_t)(w * 65535.0 + 0.5);
        }
    }
  munmap(ramp, bytes);
  return fd;
}

static void say(FILE *f, const char *fmt, ...)
{
  va_list ap;
  va_start(ap, fmt);
  vfprintf(f, fmt, ap);
  va_end(ap);
  fflush(f);
}

static int active_count(void)
{
  struct out *x;
  int n = 0;
  for (x = outs; x; x = x->next)
    if (x->method)
      n++;
  return n;
}

#ifdef HAVE_HYPRLAND_CTM
static int commit_ctm(FILE *rep)
{
  struct out *x;
  if (!ctm)
    {
      ctm = wl_registry_bind(reg, ctm_name, &hyprland_ctm_control_manager_v1_interface,
                             ctm_ver >= 2 ? 2 : 1);
      if (ctm_ver >= 2)
        hyprland_ctm_control_manager_v1_add_listener(ctm, &ctm_listener, NULL);
      wl_display_roundtrip(dpy);
    }
  if (ctm_blocked)
    {
      say(rep, "error: the colour matrix is in use by another program (hyprsunset?)\n");
      return -1;
    }
  for (x = outs; x; x = x->next)
    if (x->method == 2)
      hyprland_ctm_control_manager_v1_set_ctm_for_output(ctm, x->wl,
        wl_fixed_from_double(x->v[0] * x->v[3]), 0, 0,
        0, wl_fixed_from_double(x->v[0] * x->v[4]), 0,
        0, 0, wl_fixed_from_double(x->v[0] * x->v[5]));
  hyprland_ctm_control_manager_v1_commit(ctm);
  if (wl_display_roundtrip(dpy) < 0)
    {
      say(rep, "error: the compositor rejected the colour matrix\n");
      return -1;
    }
  return 0;
}
#endif

/* apply "NAME=..." arguments; returns number of errors */
static int apply(int argc, char **argv, FILE *rep)
{
  struct out *x;
  int i, bad = 0, need_ctm = 0, had_ctm = 0;
  for (x = outs; x; x = x->next)
    had_ctm |= x->method == 2;

  for (i = 0; i < argc; i++)
    {
      char *eq = strchr(argv[i], '=');
      double v[6] = { 1, 1, 1, 1, 1, 1 };
      size_t len;
      int k;
      if (!eq || argv[i][0] == '-')
        continue;
      len = eq - argv[i];
      if (sscanf(eq + 1, "%lf,%lf,%lf,%lf,%lf,%lf",
                 &v[0], &v[1], &v[2], &v[3], &v[4], &v[5]) < 1 || v[2] < 0.05)
        {
          say(rep, "error: bad value %s\n", argv[i]);
          bad++;
          continue;
        }
      for (k = 0; k < 6; k++)
        if (v[k] < 0 || v[k] > 10)
          v[k] = 1;
      for (x = outs; x; x = x->next)
        if (x->name && strlen(x->name) == len && strncmp(x->name, argv[i], len) == 0)
          break;
      if (!x)
        {
          say(rep, "error: no output %.*s\n", (int)len, argv[i]);
          bad++;
          continue;
        }
      memcpy(x->v, v, sizeof v);
      if (neutral(v))
        {
          if (x->gc)
            {
              zwlr_gamma_control_v1_destroy(x->gc);   /* restores the ramp */
              x->gc = NULL;
              x->size = 0;
            }
          x->method = 0;
          say(rep, "ok %s off\n", x->name);
          continue;
        }
      if (!x->gc && !x->failed && mgr)
        {
          x->gc = zwlr_gamma_control_manager_v1_get_gamma_control(mgr, x->wl);
          zwlr_gamma_control_v1_add_listener(x->gc, &g_listener, x);
          wl_display_roundtrip(dpy);
        }
      if (x->gc && (x->failed || x->size == 0))
        {
          zwlr_gamma_control_v1_destroy(x->gc);
          x->gc = NULL;
          x->failed = 1;
        }
      if (x->gc)
        {
          int fd = make_ramp(x);
          if (fd < 0)
            {
              say(rep, "error: %s: %s\n", x->name, strerror(errno));
              bad++;
              continue;
            }
          zwlr_gamma_control_v1_set_gamma(x->gc, fd);
          close(fd);
          wl_display_roundtrip(dpy);
          if (x->failed)
            {
              say(rep, "error: %s: ramp rejected\n", x->name);
              zwlr_gamma_control_v1_destroy(x->gc);
              x->gc = NULL;
              x->method = 0;
              bad++;
              continue;
            }
          x->method = 1;
          say(rep, "ok %s ramp %u\n", x->name, x->size);
          continue;
        }
#ifdef HAVE_HYPRLAND_CTM
      if (ctm_name)
        {
          x->method = 2;
          need_ctm = 1;
          continue;
        }
#endif
      say(rep, "error: %s: the compositor refuses gamma control%s\n", x->name,
          ctm_name ? " (and dc-gamma was built without hyprland-ctm support)" : "");
      bad++;
    }
#ifdef HAVE_HYPRLAND_CTM
  if (need_ctm || had_ctm)
    {
      if (commit_ctm(rep) < 0)
        {
          bad++;
          for (x = outs; x; x = x->next)
            if (x->method == 2)
              x->method = 0;
        }
      else
        for (i = 0; i < argc; i++)
          for (x = outs; x; x = x->next)
            if (x->method == 2 && x->name && strncmp(argv[i], x->name, strlen(x->name)) == 0
                && argv[i][strlen(x->name)] == '=')
              say(rep, "ok %s ctm\n", x->name);
      if (!need_ctm && ctm)
        {
          /* nothing uses the matrix any more: release it (identity) */
          int still = 0;
          for (x = outs; x; x = x->next)
            still |= x->method == 2;
          if (!still)
            {
              hyprland_ctm_control_manager_v1_destroy(ctm);
              ctm = NULL;
              wl_display_roundtrip(dpy);
            }
        }
    }
#else
  (void)need_ctm;
  (void)had_ctm;
#endif
  return bad;
}

static void query(FILE *rep)
{
  struct out *x;
  for (x = outs; x; x = x->next)
    if (x->name)
      say(rep, "%s %g,%g,%g,%g,%g,%g %s\n", x->name, x->v[0], x->v[1], x->v[2],
          x->v[3], x->v[4], x->v[5],
          x->method == 1 ? "ramp" : x->method == 2 ? "ctm" : "off");
}

/* ---- client side: talk to a running daemon ---- */

static int client(int argc, char **argv)
{
  struct sockaddr_un sa;
  int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0), i;
  char buf[4096];
  ssize_t n;
  FILE *w;
  memset(&sa, 0, sizeof sa);
  sa.sun_family = AF_UNIX;
  strcpy(sa.sun_path, sockpath);
  if (fd < 0 || connect(fd, (struct sockaddr *)&sa, sizeof sa) < 0)
    {
      if (fd >= 0)
        close(fd);
      return -1;
    }
  w = fdopen(dup(fd), "w");
  for (i = 0; i < argc; i++)
    fprintf(w, "%s\n", argv[i]);
  fclose(w);
  shutdown(fd, SHUT_WR);
  while ((n = read(fd, buf, sizeof buf)) > 0)
    fwrite(buf, 1, n, stdout);
  close(fd);
  return 0;
}

static void quit(int sig)
{
  unlink(sockpath);
  _exit(0);
}

static void serve(int lfd)
{
  for (;;)
    {
      struct pollfd p[2];
      while (wl_display_prepare_read(dpy) != 0)
        wl_display_dispatch_pending(dpy);
      wl_display_flush(dpy);
      p[0].fd = wl_display_get_fd(dpy);
      p[0].events = POLLIN;
      p[1].fd = lfd;
      p[1].events = POLLIN;
      if (poll(p, 2, -1) < 0)
        {
          wl_display_cancel_read(dpy);
          if (errno == EINTR)
            continue;
          break;
        }
      if (p[0].revents & POLLIN)
        {
          if (wl_display_read_events(dpy) < 0)
            break;
        }
      else
        wl_display_cancel_read(dpy);
      if (wl_display_dispatch_pending(dpy) < 0)
        break;
      if (p[0].revents & (POLLHUP | POLLERR))
        break;
      if (p[1].revents & POLLIN)
        {
          int c = accept4(lfd, NULL, NULL, SOCK_CLOEXEC);
          FILE *in, *rep;
          char *args[64], line[512];
          int n = 0, stop = 0, i;
          if (c < 0)
            continue;
          in = fdopen(c, "r");
          rep = fdopen(dup(c), "w");
          while (n < 64 && fgets(line, sizeof line, in))
            {
              line[strcspn(line, "\n")] = 0;
              if (strcmp(line, "--stop") == 0)
                stop = 1;
              else if (strcmp(line, "--query") == 0)
                query(rep);
              else if (line[0] && line[0] != '-')
                args[n++] = strdup(line);
            }
          if (n)
            apply(n, args, rep);
          for (i = 0; i < n; i++)
            free(args[i]);
          if (stop)
            say(rep, "ok stopped\n");
          fclose(rep);
          fclose(in);
          if (stop || active_count() == 0)
            break;
        }
    }
  unlink(sockpath);
}

int main(int argc, char **argv)
{
  int i, list = 0, fg = 0, q = 0, stop = 0, bad, lfd;
  const char *rt = getenv("XDG_RUNTIME_DIR"), *wd = getenv("WAYLAND_DISPLAY");
  char *sets[64];
  int nsets = 0;
  struct sockaddr_un sa;

  for (i = 1; i < argc; i++)
    {
      if (strcmp(argv[i], "--list") == 0) list = 1;
      else if (strcmp(argv[i], "--foreground") == 0) fg = 1;
      else if (strcmp(argv[i], "--query") == 0) q = 1;
      else if (strcmp(argv[i], "--stop") == 0) stop = 1;
      else if (strchr(argv[i], '=') && argv[i][0] != '-' && nsets < 64)
        sets[nsets++] = argv[i];
      else
        {
          fprintf(stderr, "usage: dc-gamma NAME=B,C,G[,R,G,B] ... | --query | "
                  "--stop | --list   [--foreground]\n");
          return 64;
        }
    }
  if (!rt || !*rt)
    rt = "/tmp";
  if (!wd || !*wd)
    wd = "wayland-0";
  snprintf(sockpath, sizeof sockpath, "%s/dc-gamma-%s.sock", rt,
           strrchr(wd, '/') ? strrchr(wd, '/') + 1 : wd);

  if (!list)
    {
      /* a daemon is running: forward */
      char *fw[66];
      int n = 0;
      if (q) fw[n++] = "--query";
      for (i = 0; i < nsets; i++) fw[n++] = sets[i];
      if (stop) fw[n++] = "--stop";
      if (client(n, fw) == 0)
        return 0;
      if (stop)
        {
          printf("ok stopped\n");
          return 0;
        }
    }

  dpy = wl_display_connect(NULL);
  if (!dpy)
    {
      printf("error: cannot connect to the Wayland display\n");
      return 2;
    }
  reg = wl_display_get_registry(dpy);
  wl_registry_add_listener(reg, &reg_listener, NULL);
  wl_display_roundtrip(dpy);
  wl_display_roundtrip(dpy);

  if (list)
    {
      struct out *x;
      for (x = outs; x; x = x->next)
        printf("%s\t%s\n", x->name ? x->name : "?", x->desc ? x->desc : "");
      printf("gamma-control: %s\n", mgr ? "yes" : "no");
      printf("hyprland-ctm: %s\n", ctm_name ? "yes" : "no");
      return 0;
    }
  if (q)
    query(stdout);
  if (nsets == 0)
    return 0;
  if (!mgr && !ctm_name)
    {
      printf("error: the compositor offers neither wlr-gamma-control "
             "nor hyprland-ctm-control\n");
      return 3;
    }

  bad = apply(nsets, sets, stdout);
  if (active_count() == 0)
    return bad ? 1 : 0;

  /* stay: become the daemon */
  memset(&sa, 0, sizeof sa);
  sa.sun_family = AF_UNIX;
  strcpy(sa.sun_path, sockpath);
  unlink(sockpath);
  lfd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  if (lfd < 0 || bind(lfd, (struct sockaddr *)&sa, sizeof sa) < 0
      || listen(lfd, 8) < 0)
    {
      printf("error: cannot listen on %s: %s\n", sockpath, strerror(errno));
      fflush(stdout);
      bad++;
      /* keep holding the settings anyway */
      lfd = -1;
    }
  signal(SIGTERM, quit);
  signal(SIGINT, quit);
  signal(SIGHUP, SIG_IGN);
  signal(SIGPIPE, SIG_IGN);
  fflush(stdout);
  if (!fg)
    {
      pid_t p = fork();
      if (p < 0)
        return 1;
      if (p > 0)
        _exit(bad ? 1 : 0);
      setsid();
      if (!freopen("/dev/null", "r", stdin) || !freopen("/dev/null", "w", stdout)
          || !freopen("/dev/null", "w", stderr))
        ;
    }
  if (lfd >= 0)
    serve(lfd);
  else
    while (wl_display_dispatch(dpy) != -1)
      ;
  return 0;
}
