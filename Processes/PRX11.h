/* Top-level X11 windows for the Applications tab (plain C: Xlib and
   Objective-C headers clash on names such as Cursor/Status). */
#ifndef PRX11_H
#define PRX11_H

typedef struct {
  unsigned long wid;
  int pid;          /* _NET_WM_PID, or 0 */
  int iconic;
  char title[512];
} PRXWin;

int  prx_open(void);
int  prx_list(PRXWin *out, int max);
void prx_activate(unsigned long wid);
void prx_close(unsigned long wid);
void prx_minimize(unsigned long wid);
void prx_maximize(unsigned long wid);
int  prx_has_wm(void);

#endif
