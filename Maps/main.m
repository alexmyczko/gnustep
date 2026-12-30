#import <AppKit/AppKit.h>
#import "MPAppController.h"
#import "MPGlyphs.h"
#include <time.h>

/* Some gnustep-base builds cannot parse current (slim, TZif v4) tzdata files: the
   local zone falls back to UTC (with a long warning) and named zones log "Failed to
   determine offsets". Unless TZ or the "Local Time Zone" default is set, use libc's
   current UTC offset for the session. */
static void fixTimeZone(void)
{
  if (getenv("TZ") || [[NSUserDefaults standardUserDefaults] objectForKey:@"Local Time Zone"]) return;
  time_t now = time(NULL); struct tm lt;
  localtime_r(&now, &lt);
  [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:lt.tm_gmtoff]];
}

int main(int argc, const char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  fixTimeZone();
  NSApplication *app = [NSApplication sharedApplication];
  NSString *iconPath = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPWriteIcon"];
  if (iconPath)
    {
      NSData *d = [[MPGlyphs appIconOfSize:128] TIFFRepresentation];
      [d writeToFile:iconPath atomically:YES];
      printf("wrote %s\n", [iconPath UTF8String]);
      exit(0);
    }
  MPAppController *c = [MPAppController new];
  [app setDelegate:c];
  [app run];
  [pool release];
  return 0;
}
