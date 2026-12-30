/* svc-client - calls a GNUstep service the way the Services menu does:
 *   svc-client "Filters/Swedish Chef" "some text"
 * Prints the text the service put back on the pasteboard. */
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#include <stdio.h>
#include <unistd.h>

int main(int argc, char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSPasteboard	*pb;
  NSString	*out;
  int		rc = 0;

  if (argc != 3) { fprintf(stderr, "usage: svc-client ITEM TEXT\n"); _exit(2); }
  pb = [NSPasteboard pasteboardWithUniqueName];
  [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
  [pb setString: [NSString stringWithUTF8String: argv[2]]
	forType: NSStringPboardType];
  if (!NSPerformService([NSString stringWithUTF8String: argv[1]], pb))
    { fprintf(stderr, "svc-client: NSPerformService failed\n"); rc = 1; }
  else
    {
      out = [pb stringForType: NSStringPboardType];
      printf("%s\n", out ? [out UTF8String] : "(nil)");
    }
  fflush(stdout);
  [pool release];
  _exit(rc);
}
