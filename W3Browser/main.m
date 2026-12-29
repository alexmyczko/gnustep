/* main.m - Tentacle */
#import <AppKit/AppKit.h>
#import "W3Controller.h"
#include "WebHost.h"

int main(int argc, char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  W3Controller *controller;

  if (!wh_init(&argc, &argv))
    {
      fprintf(stderr, "Tentacle: cannot open an X11 display for GTK "
                      "(is XWayland/DISPLAY available?)\n");
      return 1;
    }

  [NSApplication sharedApplication];
  controller = [W3Controller new];
  [NSApp setDelegate: controller];
  [NSApp run];

  RELEASE(controller);
  RELEASE(pool);
  return 0;
}
