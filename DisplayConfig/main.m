/* DisplayConfig - monitor arrangement, resolution and brightness for
 * GNUstep.  Wayland (wlr-randr) and X11 (xrandr). */
#import <AppKit/AppKit.h>
#import "DCAppController.h"
#include <signal.h>
#include <execinfo.h>
#include <unistd.h>

static void crashed(int sig)
{
  void *frames[64];
  int n = backtrace(frames, 64);
  write(2, "DC_CRASH\n", 9);
  backtrace_symbols_fd(frames, n, 2);
  _exit(128 + sig);
}

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSApplication *app;
  DCAppController *ctl;

  signal(SIGPIPE, SIG_IGN);
  if (getenv("DC_TRACE"))
    {
      signal(SIGSEGV, crashed);
      signal(SIGBUS, crashed);
    }
  app = [NSApplication sharedApplication];
  ctl = [DCAppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
