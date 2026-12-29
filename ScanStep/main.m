#import <AppKit/AppKit.h>
#import "SSAppController.h"
#include <signal.h>
#include <execinfo.h>
#include <unistd.h>

/* debugging aid (SS_TRACE=1): print a backtrace on a crash */
static void crashed(int sig)
{
  void *frames[64];
  int n = backtrace(frames, 64);
  write(2, "SS_CRASH\n", 9);
  backtrace_symbols_fd(frames, n, 2);
  _exit(128 + sig);
}

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSApplication *app;
  SSAppController *ctl;

  /* unpaper may exit while we still write to it */
  signal(SIGPIPE, SIG_IGN);
  if (getenv("SS_TRACE"))
    {
      signal(SIGSEGV, crashed);
      signal(SIGBUS, crashed);
    }
  app = [NSApplication sharedApplication];
  ctl = [SSAppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
