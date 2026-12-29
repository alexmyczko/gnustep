#import "DCJob.h"
#include <unistd.h>
#include <ctype.h>

#define STDBUF @"/usr/bin/stdbuf"
#define SHELL  @"/bin/sh"

/* Runs "$@" in the background and sends it SIGTERM as soon as a line (or
 * EOF) arrives on stdin.  This stops badblocks cleanly (the -n mode
 * restores the original data) if the application goes away. */
static NSString *kWrapper =
  @"exec 3<&0\n"
  @"\"$@\" </dev/null 3<&- &\n"
  @"p=$!\n"
  @"( read x <&3; kill -TERM $p ) </dev/null >/dev/null 2>&1 &\n"
  @"r=$!\n"
  @"exec 3<&-\n"
  @"wait $p; s=$?\n"
  @"kill $r 2>/dev/null\n"
  @"exit $s\n";

@interface DCJob (Private)
- (void) maybeFinish;
@end

@implementation DCJob

- (id) initWithDevice: (NSString *)dev readWrite: (BOOL)rw
             badblocks: (NSString *)bb delegate: (id)d
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *a;

  if ((self = [super init]) == nil)
    return nil;
  device = [dev copy];
  mode = [(rw ? @"RW" : @"RO") retain];
  status = [@"Starting" retain];
  progress = [@"" retain];
  errors = [@"" retain];
  log = [NSMutableString new];
  errLine = [NSMutableString new];
  outLine = [NSMutableString new];
  delegate = d;

  a = [NSMutableArray arrayWithObjects: @"-c", kWrapper, @"sh", nil];
  if ([fm isExecutableFileAtPath: STDBUF])
    [a addObjectsFromArray: [NSArray arrayWithObjects: STDBUF, @"-oL", nil]];
  [a addObject: bb];
  [a addObject: rw ? @"-nsv" : @"-sv"];
  [a addObject: device];

  task = [NSTask new];
  [task setLaunchPath: SHELL];
  [task setArguments: a];
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [task release];
  [stdinPipe release];
  [outHandle release];
  [errHandle release];
  [device release];
  [mode release];
  [status release];
  [progress release];
  [errors release];
  [log release];
  [errLine release];
  [outLine release];
  [started release];
  [finished release];
  [super dealloc];
}

- (NSString *) commandLine
{
  NSArray *a = [task arguments];
  NSMutableString *s = [NSMutableString string];
  /* skip the wrapper: -c WRAPPER sh [stdbuf -oL] */
  NSUInteger i = 3;
  if (i < [a count] && [[a objectAtIndex: i] isEqual: STDBUF])
    i += 2;
  for (; i < [a count]; i++)
    [s appendFormat: @"%@%@", [a objectAtIndex: i],
       i + 1 < [a count] ? @" " : @""];
  return s;
}

- (void) setStatus: (NSString *)s
{
  ASSIGN(status, s);
}

- (BOOL) launch: (NSString **)err
{
  NSPipe *op = [NSPipe pipe], *ep = [NSPipe pipe];
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  stdinPipe = [[NSPipe pipe] retain];
  [task setStandardInput: stdinPipe];
  [task setStandardOutput: op];
  [task setStandardError: ep];
  outHandle = [[op fileHandleForReading] retain];
  errHandle = [[ep fileHandleForReading] retain];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: outHandle];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: errHandle];
  [nc addObserver: self selector: @selector(taskEnded:)
             name: NSTaskDidTerminateNotification object: task];
  [log appendFormat: @"$ %@\n", [self commandLine]];
  NS_DURING
    [task launch];
  NS_HANDLER
    {
      [nc removeObserver: self];
      if (err)
        *err = [localException reason];
      ended = outEOF = errEOF = YES;
      [self setStatus: @"Launch failed"];
      NS_VALUERETURN(NO, BOOL);
    }
  NS_ENDHANDLER
  started = [NSDate new];
  [self setStatus: @"Running"];
  [outHandle readInBackgroundAndNotify];
  [errHandle readInBackgroundAndNotify];
  return YES;
}

- (void) stop
{
  if (ended || stopRequested)
    return;
  stopRequested = YES;
  [self setStatus: @"Stopping"];
  NS_DURING
    {
      NSFileHandle *w = [stdinPipe fileHandleForWriting];
      [w writeData: [@"stop\n" dataUsingEncoding: NSASCIIStringEncoding]];
      [w closeFile];
    }
  NS_HANDLER
  NS_ENDHANDLER
  if ([delegate respondsToSelector: @selector(jobChanged:)])
    [delegate jobChanged: self];
}

- (BOOL) isRunning { return !ended || !outEOF || !errEOF; }
- (BOOL) isReadWrite { return [mode isEqual: @"RW"]; }
- (NSString *) device { return device; }
- (NSString *) mode { return mode; }
- (NSString *) status { return status; }
- (NSString *) progress { return progress; }
- (NSString *) errors { return errors; }
- (unsigned long) badCount { return badCount; }
- (NSString *) log { return log; }

- (NSString *) elapsed
{
  long t;
  if (started == nil)
    return @"";
  t = (long)[(finished ? finished : [NSDate date])
              timeIntervalSinceDate: started];
  return [NSString stringWithFormat: @"%ld:%02ld:%02ld",
                   t / 3600, (t / 60) % 60, t % 60];
}

/* Parse "Testing with pattern 0xaa:  12.34% done, 0:10 elapsed. (0/0/0 errors)" */
- (void) parseStatus: (NSString *)s
{
  NSRange r = [s rangeOfString: @"% done"];
  if (r.location != NSNotFound)
    {
      NSInteger i = r.location;
      while (i > 0 && ([s characterAtIndex: i - 1] == '.'
                       || isdigit([s characterAtIndex: i - 1])))
        i--;
      NSString *pct = [s substringWithRange: NSMakeRange(i, r.location - i)];
      NSString *phase = [[s substringToIndex: i] stringByTrimmingCharactersInSet:
                            [NSCharacterSet characterSetWithCharactersInString:
                                              @": \t"]];
      ASSIGN(progress, ([NSString stringWithFormat: @"%@%%%@%@", pct,
                         [phase length] ? @"  " : @"", phase]));
    }
  r = [s rangeOfString: @"(" options: NSBackwardsSearch];
  if (r.location != NSNotFound)
    {
      NSRange e = [s rangeOfString: @" errors)" options: NSBackwardsSearch];
      if (e.location != NSNotFound && e.location > r.location)
        ASSIGN(errors, [s substringWithRange:
                            NSMakeRange(r.location + 1,
                                        e.location - r.location - 1)]);
    }
}

/* badblocks redraws its progress with backspaces; emulate that */
- (void) feedErr: (NSString *)chunk
{
  NSUInteger i, n = [chunk length];
  BOOL prevBS = NO;
  for (i = 0; i < n; i++)
    {
      unichar c = [chunk characterAtIndex: i];
      BOOL bs = (c == '\b');
      /* badblocks prints its status and erases it in one write: look at
         the status before the first backspace removes it */
      if (bs && !prevBS)
        [self parseStatus: errLine];
      prevBS = bs;
      if (bs)
        {
          if ([errLine length])
            [errLine deleteCharactersInRange:
                       NSMakeRange([errLine length] - 1, 1)];
        }
      else if (c == '\r')
        [errLine setString: @""];
      else if (c == '\n')
        {
          [self parseStatus: errLine];
          [log appendFormat: @"%@\n", errLine];
          [errLine setString: @""];
        }
      else
        [errLine appendFormat: @"%C", c];
    }
  [self parseStatus: errLine];
}

- (void) feedOut: (NSString *)chunk
{
  NSUInteger i, n = [chunk length];
  for (i = 0; i < n; i++)
    {
      unichar c = [chunk characterAtIndex: i];
      if (c == '\n')
        {
          NSString *l = [outLine stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
          if ([l length])
            {
              badCount++;
              [log appendFormat: @"bad block: %@\n", l];
            }
          [outLine setString: @""];
        }
      else
        [outLine appendFormat: @"%C", c];
    }
}

- (void) gotData: (NSNotification *)n
{
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  BOOL isErr = ([n object] == errHandle);
  if ([d length] == 0)
    {
      if (isErr) errEOF = YES; else outEOF = YES;
      [self maybeFinish];
      return;
    }
  NSString *s = [[[NSString alloc] initWithData: d
                                       encoding: NSUTF8StringEncoding]
                  autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding]
          autorelease];
  if (isErr)
    [self feedErr: s];
  else
    [self feedOut: s];
  [[n object] readInBackgroundAndNotify];
  if ([delegate respondsToSelector: @selector(jobChanged:)])
    [delegate jobChanged: self];
}

- (void) taskEnded: (NSNotification *)n
{
  ended = YES;
  [self maybeFinish];
}

- (void) maybeFinish
{
  int rc;
  if (!ended || !outEOF || !errEOF)
    return;
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  if ([errLine length])
    {
      [log appendFormat: @"%@\n", errLine];
      [errLine setString: @""];
    }
  finished = [NSDate new];
  rc = [task terminationStatus];
  if (stopRequested)
    [self setStatus: @"Stopped"];
  else if ([task terminationReason] == NSTaskTerminationReasonUncaughtSignal)
    [self setStatus: [NSString stringWithFormat: @"Killed (signal %d)", rc]];
  else if (rc == 126 || rc == 127)
    [self setStatus: @"Failed to start"];
  else if (rc != 0)
    [self setStatus: [NSString stringWithFormat: @"Failed (exit %d)", rc]];
  else
    {
      [self setStatus: badCount ? @"Done - BAD BLOCKS" : @"Done - OK"];
      ASSIGN(progress, @"100%  complete");
    }
  [log appendFormat: @"[%@, %lu bad block(s), %@]\n", status, badCount,
       [self elapsed]];
  if ([delegate respondsToSelector: @selector(jobFinished:)])
    [delegate jobFinished: self];
}
@end
