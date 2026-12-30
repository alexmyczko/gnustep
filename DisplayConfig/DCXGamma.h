/* DCXGamma - X11 CRTC gamma ramps through libXrandr (plain C: the Xlib
 * headers clash with AppKit names). */
#ifndef DCXGAMMA_H
#define DCXGAMMA_H
#include <stddef.h>
/* v = brightness, contrast, gamma, gain r, g, b.  Returns 0 or -1 with
 * a message in err. */
int dc_x11_set_gamma(const char *output, const double v[6], char *err, size_t errlen);
/* the ramp formula shared with dc-gamma: value for x in [0,1] and channel */
double dc_ramp_value(double x, const double v[6], int channel);
#endif
