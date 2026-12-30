#include "DCXGamma.h"
#include <X11/Xlib.h>
#include <X11/extensions/Xrandr.h>
#include <math.h>
#include <stdio.h>
#include <string.h>

double dc_ramp_value(double x, const double v[6], int ch)
{
  double y = pow(x, 1.0 / (v[2] > 0.05 ? v[2] : 0.05));
  y = ((y - 0.5) * v[1] + 0.5) * v[0];
  if (y < 0) y = 0;
  if (y > 1) y = 1;
  y *= v[3 + ch];
  return y > 1 ? 1 : y;
}

static int xerr;
static int on_error(Display *d, XErrorEvent *e)
{
  xerr = e->error_code;
  return 0;
}

int dc_x11_set_gamma(const char *output, const double v[6], char *err, size_t n)
{
  Display *dpy = XOpenDisplay(NULL);
  XRRScreenResources *res;
  int i, done = 0, (*old)(Display *, XErrorEvent *);
  if (!dpy)
    {
      snprintf(err, n, "cannot open the X display");
      return -1;
    }
  res = XRRGetScreenResourcesCurrent(dpy, DefaultRootWindow(dpy));
  if (!res)
    {
      snprintf(err, n, "RandR is not available");
      XCloseDisplay(dpy);
      return -1;
    }
  xerr = 0;
  old = XSetErrorHandler(on_error);
  for (i = 0; i < res->noutput && !done; i++)
    {
      XRROutputInfo *oi = XRRGetOutputInfo(dpy, res, res->outputs[i]);
      if (oi && strcmp(oi->name, output) == 0)
        {
          if (oi->crtc)
            {
              int size = XRRGetCrtcGammaSize(dpy, oi->crtc), k;
              if (size > 1)
                {
                  XRRCrtcGamma *g = XRRAllocGamma(size);
                  for (k = 0; k < size; k++)
                    {
                      double x = (double)k / (size - 1);
                      g->red[k] = (unsigned short)(dc_ramp_value(x, v, 0) * 65535 + 0.5);
                      g->green[k] = (unsigned short)(dc_ramp_value(x, v, 1) * 65535 + 0.5);
                      g->blue[k] = (unsigned short)(dc_ramp_value(x, v, 2) * 65535 + 0.5);
                    }
                  XRRSetCrtcGamma(dpy, oi->crtc, g);
                  XRRFreeGamma(g);
                  done = 1;
                }
              else
                {
                  snprintf(err, n, "%s has no gamma table", output);
                  done = -1;
                }
            }
          else
            {
              snprintf(err, n, "%s is off", output);
              done = -1;
            }
        }
      if (oi)
        XRRFreeOutputInfo(oi);
    }
  XSync(dpy, False);
  XSetErrorHandler(old);
  XRRFreeScreenResources(res);
  XCloseDisplay(dpy);
  if (done == 0)
    snprintf(err, n, "no output %s", output);
  else if (done == 1 && xerr)
    {
      snprintf(err, n, "the X server refused the gamma ramp (error %d)", xerr);
      done = -1;
    }
  return done == 1 ? 0 : -1;
}
