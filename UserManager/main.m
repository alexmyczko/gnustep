/* UserManager - users, groups, passwords and login-related files for
 * GNUstep. */
#import <AppKit/AppKit.h>
#import "UMAppController.h"
#include <signal.h>
#include <execinfo.h>
#include <unistd.h>

static void crashed(int sig)
{
  void *frames[64];
  int n = backtrace(frames, 64);
  write(2, "UM_CRASH\n", 9);
  backtrace_symbols_fd(frames, n, 2);
  _exit(128 + sig);
}

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSApplication *app;
  UMAppController *ctl;

  signal(SIGPIPE, SIG_IGN);
  if (getenv("UM_TRACE"))
    {
      signal(SIGSEGV, crashed);
      signal(SIGBUS, crashed);
    }
  app = [NSApplication sharedApplication];
  ctl = [UMAppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
