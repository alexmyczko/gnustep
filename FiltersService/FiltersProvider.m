/* FiltersProvider.m - GNUstep Services provider for the Debian "filters"
 * text filters.
 *
 * Copyright (C) 2026 Alex Myczko
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

#import "FiltersProvider.h"

#include <stdlib.h>
#include <unistd.h>

#ifndef FILTERS_DIR
#define FILTERS_DIR @"/usr/games"
#endif

/* Creates an empty private temp file and returns its path, or nil. */
static NSString *
makeTempFile(void)
{
  NSString	*tmpl;
  char		buf[1024];
  int		fd;

  tmpl = [NSTemporaryDirectory()
	   stringByAppendingPathComponent: @"gnustep-filters-XXXXXX"];
  if (![tmpl getFileSystemRepresentation: buf maxLength: sizeof(buf)])
    return nil;
  fd = mkstemp(buf);
  if (fd < 0)
    return nil;
  close(fd);
  return [[NSFileManager defaultManager]
	   stringWithFileSystemRepresentation: buf length: strlen(buf)];
}

@implementation FiltersProvider

- (id) init
{
  if ((self = [super init]) != nil)
    {
      NSMutableDictionary	*d = [NSMutableDictionary dictionary];
      NSDictionary		*info = [[NSBundle mainBundle] infoDictionary];
      NSEnumerator		*e;
      NSDictionary		*svc;
      NSString			*env;

      e = [[info objectForKey: @"NSServices"] objectEnumerator];
      while ((svc = [e nextObject]) != nil)
	{
	  NSString	*cmd = [svc objectForKey: @"NSUserData"];
	  NSString	*title;

	  if (![[svc objectForKey: @"NSMessage"] isEqual: @"filterText"]
	    || [cmd length] == 0
	    || [cmd rangeOfString: @"/"].location != NSNotFound
	    || [cmd hasPrefix: @"."])
	    continue;
	  title = [[svc objectForKey: @"NSMenuItem"] objectForKey: @"default"];
	  if ([title hasPrefix: @"Filters/"])
	    title = [title substringFromIndex: 8];
	  [d setObject: (title ? title : cmd) forKey: cmd];
	}
      filters = [d copy];

      env = [[[NSProcessInfo processInfo] environment]
	      objectForKey: @"GNUSTEP_FILTERS_DIR"];
      filterDir = [(env ? env : FILTERS_DIR) copy];
      timeout = 20.0;	/* below the 30 s NSTimeout in the plist */
      lastUse = [[NSDate date] retain];
    }
  return self;
}

- (void) dealloc
{
  [filters release];
  [filterDir release];
  [lastUse release];
  [super dealloc];
}

- (NSDictionary *) filters
{
  return filters;
}

- (NSDate *) lastUse
{
  return lastUse;
}

- (NSString *) runFilter: (NSString *)name
		 onText: (NSString *)text
		  error: (NSString **)error
{
  NSFileManager		*fm = [NSFileManager defaultManager];
  NSString		*path;
  NSString		*inFile = nil, *outFile = nil, *errFile = nil;
  NSString		*input;
  NSString		*result = nil;
  NSTask		*task = nil;
  NSMutableDictionary	*env;
  NSDate		*deadline;
  NSData		*data;
  BOOL			hadNewline;

  ASSIGN(lastUse, [NSDate date]);

  if ([filters objectForKey: name] == nil)
    {
      *error = [NSString stringWithFormat: @"Unknown filter '%@'.", name];
      return nil;
    }
  path = [filterDir stringByAppendingPathComponent: name];
  if (![fm isExecutableFileAtPath: path])
    {
      *error = [NSString stringWithFormat:
	@"%@ is not installed (install the Debian package 'filters').", path];
      return nil;
    }
  if ([text length] == 0)
    {
      *error = @"No text selected.";
      return nil;
    }

  /* Several filters (scramble, ...) lose a last line without a newline,
   * so always send one and remove it again afterwards. */
  hadNewline = [text hasSuffix: @"\n"];
  input = hadNewline ? text : [text stringByAppendingString: @"\n"];

  inFile = makeTempFile();
  outFile = makeTempFile();
  errFile = makeTempFile();
  if (inFile == nil || outFile == nil || errFile == nil
    || ![[input dataUsingEncoding: NSUTF8StringEncoding]
	  writeToFile: inFile atomically: NO])
    {
      *error = @"Could not create temporary files.";
      goto done;
    }

  /* Fixed environment: PATH with /usr/games first (jibberish runs other
   * filters by name), and Perl in UTF-8 mode so that byte-oriented filters
   * (upside-down, rasterman, ...) do not break multibyte characters. */
  env = [NSMutableDictionary dictionary];
  [env setObject: [NSString stringWithFormat: @"%@:/usr/bin:/bin", filterDir]
	  forKey: @"PATH"];
  [env setObject: @"SDA" forKey: @"PERL_UNICODE"];
  [env setObject: @"C.UTF-8" forKey: @"LC_ALL"];
  [env setObject: @"C.UTF-8" forKey: @"LANG"];
  if (NSHomeDirectory() != nil)
    [env setObject: NSHomeDirectory() forKey: @"HOME"];

  task = [[NSTask alloc] init];
  [task setLaunchPath: path];
  [task setArguments: [NSArray array]];
  [task setEnvironment: env];
  [task setStandardInput: [NSFileHandle fileHandleForReadingAtPath: inFile]];
  [task setStandardOutput: [NSFileHandle fileHandleForWritingAtPath: outFile]];
  [task setStandardError: [NSFileHandle fileHandleForWritingAtPath: errFile]];
  NS_DURING
    [task launch];
  NS_HANDLER
    *error = [NSString stringWithFormat: @"Could not run %@: %@",
      path, [localException reason]];
    [task release];
    task = nil;
  NS_ENDHANDLER
  if (task == nil)
    goto done;

  deadline = [NSDate dateWithTimeIntervalSinceNow: timeout];
  while ([task isRunning] && [deadline timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
			       beforeDate:
	[NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }
  if ([task isRunning])
    {
      [task terminate];
      *error = [NSString stringWithFormat:
	@"Filter '%@' took longer than %.0f seconds and was stopped.",
	name, timeout];
      goto done;
    }
  if ([task terminationStatus] != 0)
    {
      NSString	*msg;

      msg = [[[NSString alloc] initWithData:
	[NSData dataWithContentsOfFile: errFile]
	encoding: NSUTF8StringEncoding] autorelease];
      msg = [msg stringByTrimmingCharactersInSet:
	[NSCharacterSet whitespaceAndNewlineCharacterSet]];
      *error = [NSString stringWithFormat: @"Filter '%@' failed (status %d)%@%@",
	name, [task terminationStatus],
	[msg length] ? @": " : @".", [msg length] ? msg : @""];
      goto done;
    }

  data = [NSData dataWithContentsOfFile: outFile];
  result = [[[NSString alloc] initWithData: data
				  encoding: NSUTF8StringEncoding] autorelease];
  if (result == nil)	/* should not happen with PERL_UNICODE */
    result = [[[NSString alloc] initWithData: data
				    encoding: NSISOLatin1StringEncoding]
	       autorelease];
  if (!hadNewline)
    {
      NSUInteger	len = [result length];

      while (len > 0 && [result characterAtIndex: len - 1] == '\n')
	len--;
      result = [result substringToIndex: len];
    }
  if ([[result stringByTrimmingCharactersInSet:
    [NSCharacterSet whitespaceAndNewlineCharacterSet]] length] == 0)
    {
      *error = [NSString stringWithFormat:
	@"Filter '%@' produced no output; the selection was left unchanged.",
	name];
      result = nil;
    }

done:
  [task release];
  if (inFile)  [fm removeFileAtPath: inFile handler: nil];
  if (outFile) [fm removeFileAtPath: outFile handler: nil];
  if (errFile) [fm removeFileAtPath: errFile handler: nil];
  ASSIGN(lastUse, [NSDate date]);
  return result;
}

- (void) filterText: (NSPasteboard *)pboard
	   userData: (NSString *)userData
	      error: (NSString **)error
{
  NSString	*text;
  NSString	*result;

  if (![[pboard types] containsObject: NSStringPboardType]
    || (text = [pboard stringForType: NSStringPboardType]) == nil)
    {
      *error = @"No text on the pasteboard.";
      return;
    }
  result = [self runFilter: userData onText: text error: error];
  if (result == nil)
    {
      NSLog(@"Filters: %@", *error);
      return;
    }
  [pboard declareTypes: [NSArray arrayWithObject: NSStringPboardType]
		 owner: nil];
  [pboard setString: result forType: NSStringPboardType];
}

@end
