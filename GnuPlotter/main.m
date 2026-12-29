#import <AppKit/AppKit.h>
#import "AppController.h"
#include <signal.h>

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSApplication *app;
  AppController *ctl;
  signal(SIGPIPE, SIG_IGN);   /* gnuplot may exit while we write to it */
  app = [NSApplication sharedApplication];
  ctl = [AppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
