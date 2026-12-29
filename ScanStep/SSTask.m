#import "SSTask.h"
#include <signal.h>
#include <unistd.h>

@interface SSTask (Private)
- (void) finishWithStatus: (NSNumber *)st;
@end

@implementation SSTask

+ (NSString *) findProgram: (NSString *)name
{
  NSString *path = [[[NSProcessInfo processInfo] environment]
                     objectForKey: @"PATH"];
  NSEnumerator *e;
  NSString *dir;
  NSFileManager *fm = [NSFileManager defaultManager];
  if ([name isAbsolutePath])
    return [fm isExecutableFileAtPath: name] ? name : nil;
  if (path == nil)
    path = @"/usr/local/bin:/usr/bin:/bin";
  e = [[path componentsSeparatedByString: @":"] objectEnumerator];
  while ((dir = [e nextObject]) != nil)
    {
      NSString *p = [dir stringByAppendingPathComponent: name];
      if ([fm isExecutableFileAtPath: p])
        return p;
    }
  return nil;
}

+ (SSTask *) run: (NSString *)path args: (NSArray *)args
             cwd: (NSString *)dir target: (id)t action: (SEL)a context: (id)c
{
  SSTask *r = [[SSTask alloc] init];      /* released when finished */
  NSPipe *pipe = [NSPipe pipe];
  r->task = [NSTask new];
  r->output = [NSMutableData new];
  r->target = [t retain];
  r->action = a;
  r->context = [c retain];
  [r->task setLaunchPath: path];
  [r->task setArguments: args];
  if (dir)
    [r->task setCurrentDirectoryPath: dir];
  [r->task setStandardOutput: pipe];
  [r->task setStandardError: pipe];
  [r->task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  r->fh = [[pipe fileHandleForReading] retain];
  [[NSNotificationCenter defaultCenter]
    addObserver: r selector: @selector(readData:)
           name: NSFileHandleReadCompletionNotification object: r->fh];
  NS_DURING
    [r->task launch];
  NS_HANDLER
    {
      [r->output appendData: [[localException reason]
                               dataUsingEncoding: NSUTF8StringEncoding]];
      [r performSelector: @selector(finishWithStatus:)
              withObject: [NSNumber numberWithInt: -1] afterDelay: 0];
      return r;
    }
  NS_ENDHANDLER
  [r->fh readInBackgroundAndNotify];
  return r;
}

- (void) readData: (NSNotification *)n
{
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if ([d length])
    {
      [output appendData: d];
      [fh readInBackgroundAndNotify];
      return;
    }
  /* EOF */
  [task waitUntilExit];
  [self finishWithStatus: [NSNumber numberWithInt: [task terminationStatus]]];
}

- (void) finishWithStatus: (NSNumber *)st
{
  NSString *outv = [[[NSString alloc] initWithData: output
                                         encoding: NSUTF8StringEncoding] autorelease];
  NSDictionary *res;
  if (outv == nil)
    outv = [[[NSString alloc] initWithData: output
                                 encoding: NSISOLatin1StringEncoding] autorelease];
  res = [NSDictionary dictionaryWithObjectsAndKeys:
          st, @"status", outv ? outv : @"", @"output",
          context ? context : (id)[NSNull null], @"context", nil];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [target performSelector: action withObject: res];
  [self autorelease];
}

- (void) terminate
{
  if ([task isRunning])
    [task terminate];
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [task release];
  [fh release];
  [output release];
  [target release];
  [context release];
  [super dealloc];
}

+ (NSString *) runSync: (NSString *)path args: (NSArray *)args status: (int *)st
{
  NSTask *t = [[NSTask new] autorelease];
  NSPipe *p = [NSPipe pipe];
  NSData *d;
  [t setLaunchPath: path];
  [t setArguments: args];
  [t setStandardOutput: p];
  [t setStandardError: [NSFileHandle fileHandleWithNullDevice]];
  [t setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  NS_DURING
    [t launch];
  NS_HANDLER
    if (st) *st = -1;
    return nil;
  NS_ENDHANDLER
  d = [[p fileHandleForReading] readDataToEndOfFile];
  [t waitUntilExit];
  if (st)
    *st = [t terminationStatus];
  return [[[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding]
           autorelease];
}

+ (NSString *) runSync: (NSString *)path args: (NSArray *)args status: (int *)st
               timeout: (NSTimeInterval)timeout
{
  NSTask *t = [[NSTask new] autorelease];
  NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"ScanStep-out-%d-%u", getpid(),
              (unsigned)random()]];
  NSFileHandle *fh;
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow: timeout];
  NSString *res;
  [[NSFileManager defaultManager] createFileAtPath: tmp contents: nil attributes: nil];
  fh = [NSFileHandle fileHandleForWritingAtPath: tmp];
  [t setLaunchPath: path];
  [t setArguments: args];
  [t setStandardOutput: fh];
  [t setStandardError: fh];
  [t setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  NS_DURING
    [t launch];
  NS_HANDLER
    if (st) *st = -1;
    [[NSFileManager defaultManager] removeItemAtPath: tmp error: NULL];
    return nil;
  NS_ENDHANDLER
  while ([t isRunning] && [end timeIntervalSinceNow] > 0)
    [NSThread sleepForTimeInterval: 0.01];
  if ([t isRunning])
    {
      kill([t processIdentifier], SIGKILL);
      [t waitUntilExit];
      if (st) *st = -2;
    }
  else if (st)
    *st = [t terminationStatus];
  [fh closeFile];
  res = [NSString stringWithContentsOfFile: tmp encoding: NSUTF8StringEncoding error: NULL];
  [[NSFileManager defaultManager] removeItemAtPath: tmp error: NULL];
  return res ? res : @"";
}

@end
