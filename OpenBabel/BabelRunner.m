#import "BabelRunner.h"

NSString * const OBStdoutKey  = @"stdout";
NSString * const OBStderrKey  = @"stderr";
NSString * const OBStatusKey  = @"status";
NSString * const OBContextKey = @"context";

static NSString *stringFromData(NSData *data)
{
  NSString *s;
  if (data == nil)
    return @"";
  s = [[[NSString alloc] initWithData: data encoding: NSUTF8StringEncoding]
        autorelease];
  if (s == nil)
    s = [[[NSString alloc] initWithData: data
                               encoding: NSISOLatin1StringEncoding]
          autorelease];
  return s ? s : @"";
}

/* ------------------------------------------------------------------ */
@interface BabelJob : NSObject
{
  NSTask *task;
  NSFileHandle *outHandle, *errHandle;
  NSData *outData, *errData;
  id target;
  SEL selector;
  id context;
  BOOL finished;
}
- (id) initWithArgs: (NSArray *)a target: (id)t selector: (SEL)s
            context: (id)c;
- (void) start;
- (void) cancel;
@end

@implementation BabelJob

- (id) initWithArgs: (NSArray *)a target: (id)t selector: (SEL)s
            context: (id)c
{
  if ((self = [super init]) != nil)
    {
      target = [t retain];
      selector = s;
      context = [c retain];
      task = [NSTask new];
      [task setLaunchPath: [BabelRunner obabelPath]];
      [task setArguments: a];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [task release];
  [outData release];
  [errData release];
  [target release];
  [context release];
  [super dealloc];
}

- (void) finishWithStatus: (int)status
{
  NSMutableDictionary *d;

  if (finished)
    return;
  finished = YES;
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  d = [NSMutableDictionary dictionary];
  [d setObject: outData ? outData : [NSData data] forKey: OBStdoutKey];
  [d setObject: stringFromData(errData) forKey: OBStderrKey];
  [d setObject: [NSNumber numberWithInt: status] forKey: OBStatusKey];
  if (context != nil)
    [d setObject: context forKey: OBContextKey];
  [target performSelector: selector withObject: d];
  [self autorelease];   /* balances the retain in -start */
}

- (void) checkDone
{
  if (outData != nil && errData != nil)
    {
      [task waitUntilExit];
      [self finishWithStatus: [task terminationStatus]];
    }
}

- (void) readDone: (NSNotification *)n
{
  NSData *data = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if (data == nil)
    data = [NSData data];
  if ([n object] == outHandle)
    ASSIGN(outData, data);
  else
    ASSIGN(errData, data);
  [self checkDone];
}

- (void) start
{
  NSPipe *op = [NSPipe pipe], *ep = [NSPipe pipe];
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  outHandle = [op fileHandleForReading];
  errHandle = [ep fileHandleForReading];
  [task setStandardOutput: op];
  [task setStandardError: ep];
  [task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  [nc addObserver: self selector: @selector(readDone:)
             name: NSFileHandleReadToEndOfFileCompletionNotification
           object: outHandle];
  [nc addObserver: self selector: @selector(readDone:)
             name: NSFileHandleReadToEndOfFileCompletionNotification
           object: errHandle];
  [self retain];
  NS_DURING
    {
      [task launch];
      [outHandle readToEndOfFileInBackgroundAndNotify];
      [errHandle readToEndOfFileInBackgroundAndNotify];
    }
  NS_HANDLER
    {
      NSString *msg = [NSString stringWithFormat:
                                  @"Unable to launch %@: %@\n",
                                [task launchPath], [localException reason]];
      ASSIGN(errData, [msg dataUsingEncoding: NSUTF8StringEncoding]);
      [self finishWithStatus: -1];
    }
  NS_ENDHANDLER
}

- (void) cancel
{
  if (!finished && [task isRunning])
    [task terminate];
}

@end

/* ------------------------------------------------------------------ */
@implementation BabelRunner

+ (NSString *) obabelPath
{
  static NSString *path = nil;
  if (path == nil)
    {
      NSFileManager *fm = [NSFileManager defaultManager];
      NSMutableArray *dirs = [NSMutableArray array];
      NSString *env = [[[NSProcessInfo processInfo] environment]
                        objectForKey: @"PATH"];
      NSEnumerator *e;
      NSString *d;

      if (env != nil)
        [dirs addObjectsFromArray: [env componentsSeparatedByString: @":"]];
      [dirs addObjectsFromArray: [NSArray arrayWithObjects:
                                    @"/usr/bin", @"/usr/local/bin",
                                  @"/opt/local/bin", @"/opt/homebrew/bin",
                                  nil]];
      e = [dirs objectEnumerator];
      while ((d = [e nextObject]) != nil)
        {
          NSString *p = [d stringByAppendingPathComponent: @"obabel"];
          if ([d length] > 0 && [fm isExecutableFileAtPath: p])
            {
              path = [p copy];
              break;
            }
        }
    }
  return path;
}

+ (NSString *) runSync: (NSArray *)args
{
  NSTask *t;
  NSPipe *p = [NSPipe pipe];
  NSData *data;

  if ([self obabelPath] == nil)
    return @"";
  t = [[NSTask new] autorelease];
  [t setLaunchPath: [self obabelPath]];
  [t setArguments: args];
  [t setStandardOutput: p];
  [t setStandardError: p];
  [t setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  NS_DURING
    [t launch];
  NS_HANDLER
    return @"";
  NS_ENDHANDLER
  data = [[p fileHandleForReading] readDataToEndOfFile];
  [t waitUntilExit];
  return stringFromData(data);
}

+ (id) run: (NSArray *)args target: (id)target selector: (SEL)sel
   context: (id)context
{
  BabelJob *job = [[[BabelJob alloc] initWithArgs: args target: target
                                         selector: sel context: context]
                    autorelease];
  [job start];
  return job;
}

+ (void) cancel: (id)job
{
  [(BabelJob *)job cancel];
}

@end
