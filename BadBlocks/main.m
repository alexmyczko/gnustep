#import <AppKit/AppKit.h>
#import "AppController.h"
#include <signal.h>

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  /* writing the stop request to a child that already exited must not kill us */
  signal(SIGPIPE, SIG_IGN);
  NSApplication *app = [NSApplication sharedApplication];
  AppController *ctl = [AppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
