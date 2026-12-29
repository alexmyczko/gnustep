#import "EthToolRunner.h"
#include <unistd.h>

NSString * const ETOutputKey  = @"output";
NSString * const ETStatusKey  = @"status";
NSString * const ETArgsKey    = @"args";
NSString * const ETContextKey = @"context";

static NSString *findExecutable(NSArray *candidates)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *e = [candidates objectEnumerator];
  NSString *p;
  while ((p = [e nextObject]) != nil)
    if ([fm isExecutableFileAtPath: p])
      return p;
  return nil;
}

/* ------------------------------------------------------------------ */
@interface EthToolJob : NSObject
{
  NSTask *task;
  NSArray *args;
  id target;
  SEL selector;
  id context;
}
- (id) initWithArgs: (NSArray *)a privileged: (BOOL)p
             target: (id)t selector: (SEL)s context: (id)c;
- (void) start;
@end

@implementation EthToolJob

- (id) initWithArgs: (NSArray *)a privileged: (BOOL)p
             target: (id)t selector: (SEL)s context: (id)c
{
  if ((self = [super init]) != nil)
    {
      NSString *helper = p ? [EthToolRunner privilegeHelperPath] : nil;
      args = [a copy];
      target = [t retain];
      selector = s;
      context = [c retain];
      task = [NSTask new];
      if (helper != nil)
        {
          [task setLaunchPath: helper];
          [task setArguments: [[NSArray arrayWithObject:
                                  [EthToolRunner ethtoolPath]]
                                arrayByAddingObjectsFromArray: args]];
        }
      else
        {
          [task setLaunchPath: [EthToolRunner ethtoolPath]];
          [task setArguments: args];
        }
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [task release];
  [args release];
  [target release];
  [context release];
  [super dealloc];
}

- (void) finishWithOutput: (NSString *)text status: (int)st
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject: (text ? text : @"") forKey: ETOutputKey];
  [d setObject: [NSNumber numberWithInt: st] forKey: ETStatusKey];
  [d setObject: args forKey: ETArgsKey];
  if (context)
    [d setObject: context forKey: ETContextKey];
  [target performSelector: selector withObject: d];
  [self autorelease];
}

- (void) start
{
  NSPipe *pipe = [NSPipe pipe];
  NSFileHandle *fh = [pipe fileHandleForReading];

  [task setStandardOutput: pipe];
  [task setStandardError: pipe];
  [task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  [[NSNotificationCenter defaultCenter]
    addObserver: self
       selector: @selector(readDone:)
           name: NSFileHandleReadToEndOfFileCompletionNotification
         object: fh];
  [self retain];   /* balanced in finishWithOutput:status: */
  NS_DURING
    {
      [task launch];
      [fh readToEndOfFileInBackgroundAndNotify];
    }
  NS_HANDLER
    {
      [self finishWithOutput:
              [NSString stringWithFormat: @"Unable to launch %@: %@",
                        [task launchPath], [localException reason]]
                      status: -1];
    }
  NS_ENDHANDLER
}

- (void) readDone: (NSNotification *)n
{
  NSData *data = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  NSString *text = [[[NSString alloc] initWithData: data
                                         encoding: NSUTF8StringEncoding]
                    autorelease];
  if (text == nil)
    text = [[[NSString alloc] initWithData: data
                                 encoding: NSISOLatin1StringEncoding]
            autorelease];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [task waitUntilExit];
  [self finishWithOutput: text status: [task terminationStatus]];
}

@end

/* ------------------------------------------------------------------ */
@implementation EthToolRunner

+ (BOOL) isRoot
{
  return geteuid() == 0;
}

+ (NSString *) ethtoolPath
{
  static NSString *path = nil;
  if (path == nil)
    {
      path = findExecutable([NSArray arrayWithObjects:
        @"/usr/sbin/ethtool", @"/sbin/ethtool", @"/usr/bin/ethtool",
        @"/usr/local/sbin/ethtool", nil]);
      if (path == nil)
        path = @"ethtool";
      [path retain];
    }
  return path;
}

+ (NSString *) privilegeHelperPath
{
  if ([self isRoot])
    return nil;
  return findExecutable([NSArray arrayWithObjects:
    @"/usr/bin/pkexec", @"/bin/pkexec", @"/usr/local/bin/pkexec", nil]);
}

+ (NSString *) run: (NSArray *)args
            status: (int *)status
            stderr: (NSString **)errOut
{
  NSTask *task = [[NSTask new] autorelease];
  NSPipe *outPipe = [NSPipe pipe];
  NSPipe *errPipe = [NSPipe pipe];
  NSData *outData, *errData;

  [task setLaunchPath: [self ethtoolPath]];
  [task setArguments: args];
  [task setStandardOutput: outPipe];
  [task setStandardError: errPipe];
  [task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
  NS_DURING
    [task launch];
  NS_HANDLER
    {
      if (status) *status = -1;
      if (errOut) *errOut = [localException reason];
      return @"";
    }
  NS_ENDHANDLER

  outData = [[outPipe fileHandleForReading] readDataToEndOfFile];
  errData = [[errPipe fileHandleForReading] readDataToEndOfFile];
  [task waitUntilExit];
  if (status)
    *status = [task terminationStatus];
  if (errOut)
    *errOut = [[[NSString alloc] initWithData: errData
                                     encoding: NSUTF8StringEncoding]
                autorelease];
  return [[[NSString alloc] initWithData: outData
                                encoding: NSUTF8StringEncoding] autorelease];
}

+ (void) runAsync: (NSArray *)args
       privileged: (BOOL)privileged
           target: (id)target
         selector: (SEL)sel
          context: (id)context
{
  EthToolJob *job = [[EthToolJob alloc] initWithArgs: args
                                          privileged: privileged
                                              target: target
                                            selector: sel
                                             context: context];
  [job start];
  [job release];
}

static BOOL isHeaderLine(NSString *line, NSString *trimmed)
{
  /* "Settings for eth0:", "Ring parameters for eth0:", "NIC statistics:" */
  if ([line length] == 0 || [trimmed length] == 0)
    return NO;
  if ([[NSCharacterSet whitespaceCharacterSet]
        characterIsMember: [line characterAtIndex: 0]])
    return NO;
  if (![trimmed hasSuffix: @":"])
    return NO;
  return [trimmed rangeOfString: @" for "].location != NSNotFound
    || [trimmed isEqualToString: @"NIC statistics:"];
}

+ (NSMutableArray *) parseKeyValue: (NSString *)output
{
  NSMutableArray *rows = [NSMutableArray array];
  NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  NSSet *sections = [NSSet setWithObjects:
    @"Pre-set maximums:", @"Current hardware settings:", nil];
  NSString *section = @"";
  NSEnumerator *e = [[output componentsSeparatedByString: @"\n"]
                      objectEnumerator];
  NSString *line;

  while ((line = [e nextObject]) != nil)
    {
      NSString *t = [line stringByTrimmingCharactersInSet: ws];
      NSRange colon;

      if ([t length] == 0 || isHeaderLine(line, t))
        continue;
      if ([sections containsObject: t])
        {
          section = [t substringToIndex: [t length] - 1];
          continue;
        }
      colon = [t rangeOfString: @":"];
      if (colon.location == NSNotFound)
        {
          /* continuation of the previous value */
          NSMutableDictionary *last = [rows lastObject];
          if (last != nil)
            {
              NSString *v = [last objectForKey: @"value"];
              [last setObject: ([v length] ? [NSString stringWithFormat:
                                                @"%@ %@", v, t] : t)
                       forKey: @"value"];
            }
          continue;
        }
      {
        NSString *key = [[t substringToIndex: colon.location]
                          stringByTrimmingCharactersInSet: ws];
        NSString *val = [[t substringFromIndex: NSMaxRange(colon)]
                          stringByTrimmingCharactersInSet: ws];
        NSRange tx = [val rangeOfString: @"  TX:"];

        /* "Adaptive RX: on  TX: off" -> two rows */
        if ([key hasSuffix: @" RX"] && tx.location != NSNotFound)
          {
            NSString *prefix = [key substringToIndex: [key length] - 3];
            NSString *rx = [[val substringToIndex: tx.location]
                             stringByTrimmingCharactersInSet: ws];
            NSString *txv = [[val substringFromIndex: NSMaxRange(tx)]
                              stringByTrimmingCharactersInSet: ws];
            [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
              section, @"section", key, @"key", rx, @"value", nil]];
            [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
              section, @"section",
              [prefix stringByAppendingString: @" TX"], @"key",
              txv, @"value", nil]];
            continue;
          }
        [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
          section, @"section", key, @"key", val, @"value", nil]];
      }
    }
  return rows;
}

+ (NSMutableArray *) parseFeatures: (NSString *)output
{
  NSMutableArray *rows = [NSMutableArray array];
  NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  NSEnumerator *e = [[output componentsSeparatedByString: @"\n"]
                      objectEnumerator];
  NSString *line;

  while ((line = [e nextObject]) != nil)
    {
      NSString *t = [line stringByTrimmingCharactersInSet: ws];
      NSRange colon = [t rangeOfString: @": "];
      NSString *name, *rest, *flags = @"";
      BOOL on;

      if ([t length] == 0 || isHeaderLine(line, t)
          || colon.location == NSNotFound)
        continue;
      name = [t substringToIndex: colon.location];
      rest = [t substringFromIndex: NSMaxRange(colon)];
      on = [rest hasPrefix: @"on"];
      if ([rest length] > 3)
        flags = [[rest substringFromIndex: on ? 2 : 3]
                  stringByTrimmingCharactersInSet: ws];
      [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
        name, @"name",
        [NSNumber numberWithBool: on], @"on",
        [NSNumber numberWithBool:
          [flags rangeOfString: @"fixed"].location != NSNotFound], @"fixed",
        flags, @"flags",
        [NSNumber numberWithInt:
          ([line hasPrefix: @"\t"] || [line hasPrefix: @" "]) ? 1 : 0],
        @"level", nil]];
    }
  return rows;
}

+ (NSString *) parameterNameForLabel: (NSString *)label
{
  static NSDictionary *overrides = nil;
  NSString *lc = [label lowercaseString];
  NSString *o;

  if (overrides == nil)
    overrides = [[NSDictionary alloc] initWithObjectsAndKeys:
      @"autoneg", @"autonegotiate",
      @"tx-push-buf-len", @"tx push buff len",
      @"rx-frames-low", @"rx-frame-low",
      @"tx-frames-low", @"tx-frame-low",
      @"rx-frames-high", @"rx-frame-high",
      @"tx-frames-high", @"tx-frame-high",
      nil];
  o = [overrides objectForKey: lc];
  if (o != nil)
    return o;
  return [[lc componentsSeparatedByString: @" "]
           componentsJoinedByString: @"-"];
}

@end
