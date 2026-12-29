#import <AppKit/AppKit.h>
#import "AppController.h"
#include <signal.h>

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSApplication *app;
  AppController *ctl;

  /* writing to the back end after it exited must not kill us */
  signal(SIGPIPE, SIG_IGN);
  app = [NSApplication sharedApplication];
  ctl = [AppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
