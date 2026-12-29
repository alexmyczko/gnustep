#import <AppKit/AppKit.h>
#import "BLAppController.h"

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSApplication *app = [NSApplication sharedApplication];
  BLAppController *ctl = [BLAppController new];
  [app setDelegate: ctl];
  [app run];
  [ctl release];
  [pool release];
  return 0;
}
