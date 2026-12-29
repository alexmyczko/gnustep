#import "GMTRunner.h"
#include <unistd.h>
#include <signal.h>

@interface GMTJob : NSObject
{
@public
  NSTask *task;
  NSFileHandle *fh;
  NSString *dir;
  id context;
  GMTRunner *runner;
  BOOL eof, exited, cancelled;
}
@end

@interface GMTRunner (Private)
- (void) job: (GMTJob *)j output: (NSData *)d;
- (void) jobDone: (GMTJob *)j;
@end

@implementation GMTJob
- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [task release];
  [fh release];
  [dir release];
  [context release];
  [super dealloc];
}

- (void) checkDone
{
  if (eof && exited)
    {
      [[NSNotificationCenter defaultCenter] removeObserver: self];
      if (!cancelled)
        [runner jobDone: self];
    }
}

- (void) dataAvailable: (NSNotification *)n
{
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if ([d length] == 0)
    {
      eof = YES;
      [self checkDone];
      return;
    }
  if (!cancelled)
    [runner job: self output: d];
  [fh readInBackgroundAndNotify];
}

- (void) taskExited: (NSNotification *)n
{
  exited = YES;
  [self checkDone];
}
@end

/* ------------------------------------------------------------------ */

@implementation GMTRunner

+ (NSString *) gmtPath
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *path = [[[NSProcessInfo processInfo] environment]
                     objectForKey: @"PATH"];
  NSMutableArray *dirs = [NSMutableArray arrayWithArray:
                          [path componentsSeparatedByString: @":"]];
  NSEnumerator *e;
  NSString *d;
  [dirs addObjectsFromArray: [NSArray arrayWithObjects: @"/usr/bin",
                                      @"/usr/local/bin", @"/opt/gmt/bin", nil]];
  e = [dirs objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      NSString *p = [d stringByAppendingPathComponent: @"gmt"];
      if ([d length] && [fm isExecutableFileAtPath: p])
        return p;
    }
  return nil;
}

+ (NSString *) gmtVersion
{
  NSString *gmt = [self gmtPath];
  NSTask *t;
  NSPipe *p;
  NSData *d;
  if (gmt == nil)
    return nil;
  t = [[NSTask new] autorelease];
  p = [NSPipe pipe];
  [t setLaunchPath: gmt];
  [t setArguments: [NSArray arrayWithObject: @"--version"]];
  [t setStandardOutput: p];
  [t setStandardError: p];
  NS_DURING
    [t launch];
  NS_HANDLER
    return nil;
  NS_ENDHANDLER
  d = [[p fileHandleForReading] readDataToEndOfFile];
  [t waitUntilExit];
  return [[[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding]
            autorelease] stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (id) initWithDelegate: (id)d
{
  if ((self = [super init]) != nil)
    {
      delegate = d;
      baseDir = [[NSTemporaryDirectory() stringByAppendingPathComponent:
                   [NSString stringWithFormat: @"GMTMap-%d", (int)getpid()]]
                  retain];
      [[NSFileManager defaultManager] createDirectoryAtPath: baseDir
                                withIntermediateDirectories: YES
                                                 attributes: nil
                                                      error: NULL];
    }
  return self;
}

- (void) dealloc
{
  [self cancel];
  [baseDir release];
  [super dealloc];
}

- (void) cleanup
{
  [self cancel];
  [[NSFileManager defaultManager] removeItemAtPath: baseDir error: NULL];
}

- (void) removeOldDirectoriesExcept: (NSString *)keep
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *e = [[fm contentsOfDirectoryAtPath: baseDir error: NULL]
                      objectEnumerator];
  NSString *f;
  while ((f = [e nextObject]) != nil)
    {
      NSString *p = [baseDir stringByAppendingPathComponent: f];
      if (![p isEqualToString: keep])
        [fm removeItemAtPath: p error: NULL];
    }
}

- (NSString *) runScript: (NSString *)script context: (id)context
{
  GMTJob *j;
  NSPipe *pipe = [NSPipe pipe];
  NSString *dir, *file;
  NSMutableDictionary *env;
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  [self cancel];
  [self removeOldDirectoriesExcept: nil];
  dir = [baseDir stringByAppendingPathComponent:
                   [NSString stringWithFormat: @"job%u", ++counter]];
  [[NSFileManager defaultManager] createDirectoryAtPath: dir
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];
  file = [dir stringByAppendingPathComponent: @"map.sh"];
  if (![script writeToFile: file atomically: NO
                  encoding: NSUTF8StringEncoding error: NULL])
    return nil;

  env = [NSMutableDictionary dictionaryWithDictionary:
          [[NSProcessInfo processInfo] environment]];
  [env setObject: @"C" forKey: @"LC_NUMERIC"];

  j = [GMTJob new];
  j->runner = self;
  j->dir = [dir retain];
  j->context = [context retain];
  j->task = [NSTask new];
  [j->task setLaunchPath: @"/bin/sh"];
  [j->task setArguments: [NSArray arrayWithObject: file]];
  [j->task setCurrentDirectoryPath: dir];
  [j->task setEnvironment: env];
  [j->task setStandardOutput: pipe];
  [j->task setStandardError: pipe];
  [j->task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  j->fh = [[pipe fileHandleForReading] retain];
  [nc addObserver: j selector: @selector(dataAvailable:)
             name: NSFileHandleReadCompletionNotification object: j->fh];
  [nc addObserver: j selector: @selector(taskExited:)
             name: NSTaskDidTerminateNotification object: j->task];
  NS_DURING
    [j->task launch];
  NS_HANDLER
    [nc removeObserver: j];
    [j release];
    return nil;
  NS_ENDHANDLER
  [j->fh readInBackgroundAndNotify];
  currentJob = j;
  return dir;
}

- (void) cancel
{
  GMTJob *j = currentJob;
  if (j == nil)
    return;
  currentJob = nil;
  j->cancelled = YES;
  if ([j->task isRunning])
    {
      /* kill the whole shell including the running gmt module */
      kill(-[j->task processIdentifier], SIGTERM);
      [j->task terminate];
    }
  /* the job object lingers until its notifications have drained */
  [j autorelease];
}

- (BOOL) isRunning
{
  return currentJob != nil;
}

- (id) currentContext
{
  return currentJob ? ((GMTJob *)currentJob)->context : nil;
}

- (void) job: (GMTJob *)j output: (NSData *)d
{
  NSString *s = [[NSString alloc] initWithData: d
                                      encoding: NSUTF8StringEncoding];
  if (s == nil)
    s = [[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding];
  [delegate runner: self output: s];
  [s release];
}

- (void) jobDone: (GMTJob *)j
{
  if (j != currentJob)
    return;
  [[j retain] autorelease];
  currentJob = nil;
  [delegate runner: self finishedJob: j->context
            status: [j->task terminationStatus] directory: j->dir];
  [j release];
}
@end
