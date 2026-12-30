/* main.m - Filters.service: offers the Debian "filters" text filters
 * in the Services menu of every GNUstep application.
 *
 * Copyright (C) 2026 Alex Myczko
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * Normally started by the GNUstep services machinery (via the
 * ServicePath recorded by make_services).  For testing it also accepts:
 *   Filters --list               list available filters
 *   Filters --filter NAME        filter stdin to stdout, as the service does
 *   Filters --self-test          run every filter on sample text
 */

#import "FiltersProvider.h"

#include <stdio.h>
#include <unistd.h>

#define IDLE_EXIT 600.0		/* quit after 10 idle minutes */

/* AppKit/NSApplication.h misspells this as NSUnRegisterServicesProvider;
 * libgnustep-gui exports NSUnregisterServicesProvider. */
extern void NSUnregisterServicesProvider(NSString *name);

@interface IdleWatcher : NSObject
{
  FiltersProvider *provider;
}
- (id) initWithProvider: (FiltersProvider *)p;
- (void) check: (NSTimer *)t;
@end

@implementation IdleWatcher
- (id) initWithProvider: (FiltersProvider *)p
{
  if ((self = [super init]) != nil)
    provider = p;
  return self;
}
- (void) check: (NSTimer *)t
{
  if (-[[provider lastUse] timeIntervalSinceNow] > IDLE_EXIT)
    {
      NSUnregisterServicesProvider(@"Filters");
      exit(EXIT_SUCCESS);
    }
}
@end

static int
listFilters(FiltersProvider *p)
{
  NSDictionary	*f = [p filters];
  NSEnumerator	*e = [[[f allKeys]
    sortedArrayUsingSelector: @selector(caseInsensitiveCompare:)]
    objectEnumerator];
  NSString	*k;

  while ((k = [e nextObject]) != nil)
    printf("%-12s %s\n", [k UTF8String], [[f objectForKey: k] UTF8String]);
  return EXIT_SUCCESS;
}

static int
filterStdin(FiltersProvider *p, NSString *name)
{
  NSData	*in = [[NSFileHandle fileHandleWithStandardInput]
			readDataToEndOfFile];
  NSString	*text = [[[NSString alloc] initWithData: in
				encoding: NSUTF8StringEncoding] autorelease];
  NSString	*err = nil;
  NSString	*out;

  if (text == nil)
    {
      fprintf(stderr, "Filters: input is not UTF-8\n");
      return EXIT_FAILURE;
    }
  out = [p runFilter: name onText: text error: &err];
  if (out == nil)
    {
      fprintf(stderr, "Filters: %s\n", [err UTF8String]);
      return EXIT_FAILURE;
    }
  fputs([out UTF8String], stdout);
  return EXIT_SUCCESS;
}

static int
selfTest(FiltersProvider *p)
{
  NSString	*sample = @"Hello world, this is the test. Grüße, café — naïve 😀\n"
			  @"The last line has no newline";
  NSArray	*names = [[[p filters] allKeys]
    sortedArrayUsingSelector: @selector(caseInsensitiveCompare:)];
  NSEnumerator	*e = [names objectEnumerator];
  NSString	*n, *err, *out;
  int		bad = 0, total = 0;

#define CHECK(cond, fmt, ...) do { total++; if (!(cond)) { bad++; \
  printf("FAIL " fmt "\n", ##__VA_ARGS__); } } while (0)

  CHECK([names count] >= 20, "expected >= 20 filters, got %u",
    (unsigned)[names count]);
  CHECK([[p filters] objectForKey: @"fanboy"] == nil,
    "fanboy must not be offered (it deletes ordinary text)");

  while ((n = [e nextObject]) != nil)
    {
      err = nil;
      out = [p runFilter: n onText: sample error: &err];
      CHECK(out != nil, "%s: %s", [n UTF8String], [err UTF8String]);
      if (out == nil)
	continue;
      CHECK(![out hasSuffix: @"\n"], "%s: trailing newline not removed",
	[n UTF8String]);
      CHECK([out rangeOfString: @"�"].location == NSNotFound,
	"%s: broken UTF-8 in output", [n UTF8String]);
      printf("ok   %-12s %s\n", [n UTF8String],
	[[[out componentsSeparatedByString: @"\n"] objectAtIndex: 0]
	  UTF8String]);
    }

  /* Trailing newline is kept when the selection had one. */
  out = [p runFilter: @"eleet" onText: @"leet\n" error: &err];
  CHECK([out isEqual: @"l33t\n"], "eleet keeps newline: got '%s'",
    [out UTF8String]);
  /* scramble must not drop a last line without newline. */
  out = [p runFilter: @"scramble" onText: @"a\nlast" error: &err];
  CHECK([out hasPrefix: @"a\nl"] && [out length] == 6,
    "scramble last line: got '%s'", [out UTF8String]);
  /* upside-down must handle non-ASCII characters (PERL_UNICODE). */
  out = [p runFilter: @"upside-down" onText: @"é" error: &err];
  CHECK([out isEqual: @"é"], "upside-down é: got '%s'", [out UTF8String]);
  /* jibberish must find the filters, not other 'nyc' etc. in PATH. */
  out = [p runFilter: @"jibberish" onText: @"Hello there friend" error: &err];
  CHECK(out != nil && [out rangeOfString: @"instrument"].location
    == NSNotFound, "jibberish ran a foreign program: '%s'",
    [out UTF8String]);
  /* The whitelist: no paths, no unknown commands, no empty input. */
  err = nil;
  CHECK([p runFilter: @"../../bin/sh" onText: @"x" error: &err] == nil
    && err != nil, "path in filter name accepted");
  CHECK([p runFilter: @"fanboy" onText: @"x" error: &err] == nil,
    "unlisted filter accepted");
  CHECK([p runFilter: @"chef" onText: @"" error: &err] == nil,
    "empty input accepted");

  printf("%d/%d checks passed\n", total - bad, total);
  return bad ? EXIT_FAILURE : EXIT_SUCCESS;
}

int
main(int argc, char **argv, char **env)
{
  NSAutoreleasePool	*pool = [NSAutoreleasePool new];
  FiltersProvider	*provider;
  NSArray		*args;
  int			rc;

#ifdef GS_PASS_ARGUMENTS
  [NSProcessInfo initializeWithArguments: argv count: argc environment: env];
#endif
  args = [[NSProcessInfo processInfo] arguments];
  provider = [[FiltersProvider alloc] init];

  if ([args count] > 1 && [[args objectAtIndex: 1] hasPrefix: @"--"])
    {
      NSString	*opt = [args objectAtIndex: 1];

      if ([opt isEqual: @"--list"])
	rc = listFilters(provider);
      else if ([opt isEqual: @"--filter"] && [args count] > 2)
	rc = filterStdin(provider, [args objectAtIndex: 2]);
      else if ([opt isEqual: @"--self-test"])
	rc = selfTest(provider);
      else
	{
	  fprintf(stderr, "usage: Filters [--list | --filter NAME"
	    " | --self-test]\n");
	  rc = EXIT_FAILURE;
	}
      fflush(stdout);
      _exit(rc);	/* do not touch defaults/DO on the way out */
    }

  NS_DURING
    NSRegisterServicesProvider(provider, @"Filters");
  NS_HANDLER
    NSLog(@"Filters: cannot register services provider: %@",
      [localException reason]);
    exit(EXIT_FAILURE);
  NS_ENDHANDLER

  [NSTimer scheduledTimerWithTimeInterval: 60.0
    target: [[IdleWatcher alloc] initWithProvider: provider]
    selector: @selector(check:)
    userInfo: nil
    repeats: YES];
  [[NSRunLoop currentRunLoop] run];
  [pool release];
  return EXIT_SUCCESS;
}
