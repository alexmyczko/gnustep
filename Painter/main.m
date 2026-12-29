#import <AppKit/AppKit.h>
#import "PTAppController.h"
#include <execinfo.h>
#include <signal.h>
#include <unistd.h>

/* debugging aid (PT_TRACE=1): kill -USR1 <pid> prints the stack */
static void dumpStack(int sig)
{
  void *frames[64];
  int n = backtrace(frames, 64);
  write(2, "PT_STACK\n", 9);
  backtrace_symbols_fd(frames, n, 2);
}

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  if (getenv("PT_TRACE"))
    {
      signal(SIGUSR1, dumpStack);
      NSLog(@"TRACE main");
    }
  NSApplication *app = [NSApplication sharedApplication];
  PTAppController *ctl = [PTAppController new];
  [app setDelegate: ctl];
  if (getenv("PT_TRACE")) NSLog(@"TRACE run");
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
