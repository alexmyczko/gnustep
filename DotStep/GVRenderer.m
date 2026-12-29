#import "GVRenderer.h"

static unsigned long tmpCounter = 0;

@implementation GVTools

+ (NSString *) temporaryPathWithExtension: (NSString *)ext
{
  NSString *n = [NSString stringWithFormat: @"dotstep-%d-%lu.%@",
                          [[NSProcessInfo processInfo] processIdentifier],
                          ++tmpCounter, ext];
  return [NSTemporaryDirectory() stringByAppendingPathComponent: n];
}

+ (NSString *) pathForTool: (NSString *)tool
{
  NSString *dir = [[NSUserDefaults standardUserDefaults]
                    stringForKey: @"GraphvizBinDir"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSArray *path;
  NSUInteger i;

  if ([dir length])
    {
      NSString *p = [dir stringByAppendingPathComponent: tool];
      if ([fm isExecutableFileAtPath: p])
        return p;
    }
  path = [[[[NSProcessInfo processInfo] environment] objectForKey: @"PATH"]
           componentsSeparatedByString: @":"];
  for (i = 0; i < [path count]; i++)
    {
      NSString *p = [[path objectAtIndex: i] stringByAppendingPathComponent: tool];
      if ([fm isExecutableFileAtPath: p])
        return p;
    }
  {
    NSString *p = [@"/usr/bin" stringByAppendingPathComponent: tool];
    if ([fm isExecutableFileAtPath: p])
      return p;
  }
  return nil;
}

+ (int) runTool: (NSString *)tool
           args: (NSArray *)args
          input: (NSString *)input
         output: (NSData **)output
         errors: (NSString **)errors
{
  NSString *exe = [self pathForTool: tool];
  NSString *inP = [self temporaryPathWithExtension: @"in"];
  NSString *outP = [self temporaryPathWithExtension: @"out"];
  NSString *errP = [self temporaryPathWithExtension: @"err"];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSTask *t;
  int st = -1;

  if (exe == nil)
    {
      if (errors)
        *errors = [NSString stringWithFormat: @"Cannot find Graphviz tool '%@'. "
                            @"Check the Graphviz directory in Preferences.", tool];
      return -1;
    }
  [[input ? input : @"" dataUsingEncoding: NSUTF8StringEncoding]
    writeToFile: inP atomically: NO];
  [fm createFileAtPath: outP contents: [NSData data] attributes: nil];
  [fm createFileAtPath: errP contents: [NSData data] attributes: nil];
  t = [[NSTask new] autorelease];
  [t setLaunchPath: exe];
  [t setArguments: args ? args : [NSArray array]];
  [t setStandardInput: [NSFileHandle fileHandleForReadingAtPath: inP]];
  [t setStandardOutput: [NSFileHandle fileHandleForWritingAtPath: outP]];
  [t setStandardError: [NSFileHandle fileHandleForWritingAtPath: errP]];
  NS_DURING
    {
      [t launch];
      [t waitUntilExit];
      st = [t terminationStatus];
    }
  NS_HANDLER
    {
      if (errors)
        *errors = [localException reason];
      st = -1;
    }
  NS_ENDHANDLER
  if (output)
    *output = [NSData dataWithContentsOfFile: outP];
  if (errors && st != -1)
    {
      NSData *ed = [NSData dataWithContentsOfFile: errP];
      *errors = [[[NSString alloc] initWithData: ed
                                       encoding: NSUTF8StringEncoding] autorelease];
    }
  [fm removeFileAtPath: inP handler: nil];
  [fm removeFileAtPath: outP handler: nil];
  [fm removeFileAtPath: errP handler: nil];
  return st;
}

static NSArray *parseUseOneOf(NSString *err)
{
  NSRange r = [err rangeOfString: @"Use one of:"];
  NSMutableArray *res = [NSMutableArray array];
  NSArray *parts;
  NSUInteger i;
  if (r.location == NSNotFound)
    return res;
  parts = [[[err substringFromIndex: NSMaxRange(r)]
             stringByTrimmingCharactersInSet:
               [NSCharacterSet whitespaceAndNewlineCharacterSet]]
            componentsSeparatedByCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  for (i = 0; i < [parts count]; i++)
    {
      NSString *p = [parts objectAtIndex: i];
      if ([p length] && ![res containsObject: p])
        [res addObject: p];
    }
  return res;
}

+ (NSArray *) outputFormats
{
  static NSArray *fmts = nil;
  if (fmts == nil)
    {
      NSString *err = nil;
      [self runTool: @"dot" args: [NSArray arrayWithObject: @"-T?"]
              input: @"" output: NULL errors: &err];
      fmts = [parseUseOneOf(err) retain];
      if ([fmts count] == 0)
        fmts = [[NSArray alloc] initWithObjects: @"png", @"svg", @"pdf",
                  @"ps", @"eps", @"jpg", @"gif", @"json", @"xdot", @"plain",
                  @"canon", @"dot", nil];
    }
  return fmts;
}

+ (NSArray *) layoutEngines
{
  static NSArray *engs = nil;
  if (engs == nil)
    {
      NSString *err = nil;
      [self runTool: @"dot" args: [NSArray arrayWithObject: @"-K?"]
              input: @"" output: NULL errors: &err];
      engs = [parseUseOneOf(err) retain];
      if ([engs count] == 0)
        engs = [[NSArray alloc] initWithObjects: @"dot", @"neato", @"fdp",
                  @"sfdp", @"twopi", @"circo", @"osage", @"patchwork",
                  @"nop", @"nop2", nil];
    }
  return engs;
}

+ (NSString *) version
{
  NSString *err = nil;
  [self runTool: @"dot" args: [NSArray arrayWithObject: @"-V"]
          input: @"" output: NULL errors: &err];
  return [err stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSArray *) splitArguments: (NSString *)s
{
  NSMutableArray *res = [NSMutableArray array];
  NSMutableString *cur = nil;
  NSUInteger i, n = [s length];
  unichar q = 0;

  for (i = 0; i < n; i++)
    {
      unichar c = [s characterAtIndex: i];
      if (q)
        {
          if (c == q)
            q = 0;
          else
            [cur appendFormat: @"%C", c];
          continue;
        }
      if (c == '"' || c == '\'')
        {
          q = c;
          if (cur == nil) cur = [NSMutableString string];
          continue;
        }
      if (c == ' ' || c == '\t' || c == '\n')
        {
          if (cur) [res addObject: cur];
          cur = nil;
          continue;
        }
      if (cur == nil) cur = [NSMutableString string];
      [cur appendFormat: @"%C", c];
    }
  if (cur)
    [res addObject: cur];
  return res;
}
@end

/* ------------------------------------------------------------------ */

@implementation GVRenderJob

- (id) initWithSource: (NSString *)src
               engine: (NSString *)engine
              formats: (NSArray *)fmts
            extraArgs: (NSArray *)args
            directory: (NSString *)dir
               target: (id)t
               action: (SEL)a
{
  NSMutableArray *argv = [NSMutableArray array];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSUInteger i;
  NSString *exe;

  self = [super init];
  target = t;
  action = a;
  formats = [fmts retain];
  outputs = [NSMutableDictionary new];
  outPaths = [NSMutableArray new];
  inPath = [[GVTools temporaryPathWithExtension: @"gv"] retain];
  errPath = [[GVTools temporaryPathWithExtension: @"err"] retain];
  [[src dataUsingEncoding: NSUTF8StringEncoding] writeToFile: inPath atomically: NO];
  [fm createFileAtPath: errPath contents: [NSData data] attributes: nil];

  exe = [GVTools pathForTool: @"dot"];
  if ([engine length])
    [argv addObject: [@"-K" stringByAppendingString: engine]];
  for (i = 0; i < [fmts count]; i++)
    {
      NSString *f = [fmts objectAtIndex: i];
      NSString *ext = [[f componentsSeparatedByString: @":"] objectAtIndex: 0];
      NSString *op = [GVTools temporaryPathWithExtension: ext];
      [outPaths addObject: op];
      [argv addObject: [@"-T" stringByAppendingString: f]];
      [argv addObject: [@"-o" stringByAppendingString: op]];
    }
  [argv addObjectsFromArray: args];
  [argv addObject: inPath];

  if (exe)
    {
      task = [NSTask new];
      [task setLaunchPath: exe];
      [task setArguments: argv];
      if ([dir length] && [fm fileExistsAtPath: dir])
        [task setCurrentDirectoryPath: dir];
      [task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];
      [task setStandardOutput: [NSFileHandle fileHandleWithNullDevice]];
      [task setStandardError: [NSFileHandle fileHandleForWritingAtPath: errPath]];
    }
  return self;
}

- (void) cleanup
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSUInteger i;
  [fm removeFileAtPath: inPath handler: nil];
  [fm removeFileAtPath: errPath handler: nil];
  for (i = 0; i < [outPaths count]; i++)
    [fm removeFileAtPath: [outPaths objectAtIndex: i] handler: nil];
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [self cleanup];
  [task release];
  [inPath release];
  [errPath release];
  [outPaths release];
  [formats release];
  [outputs release];
  [errors release];
  [started release];
  [super dealloc];
}

- (void) finish
{
  NSUInteger i;
  NSData *ed = [NSData dataWithContentsOfFile: errPath];
  elapsed = -[started timeIntervalSinceNow];
  if (errors == nil)
    errors = [[NSString alloc] initWithData: ed encoding: NSUTF8StringEncoding];
  if (errors == nil)
    errors = [[NSString alloc] initWithData: ed encoding: NSISOLatin1StringEncoding];
  for (i = 0; i < [formats count]; i++)
    {
      NSData *d = [NSData dataWithContentsOfFile: [outPaths objectAtIndex: i]];
      if (d)
        [outputs setObject: d forKey: [formats objectAtIndex: i]];
    }
  [self cleanup];
  if (!cancelled && target)
    [target performSelector: action withObject: self];
  [self autorelease];  /* balance the retain taken in -start */
}

- (void) taskDone: (NSNotification *)n
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  status = [task terminationStatus];
  [self finish];
}

- (BOOL) start
{
  started = [NSDate new];
  [self retain];
  if (task == nil)
    {
      status = -1;
      errors = [@"Cannot find the Graphviz 'dot' program. Set the Graphviz "
                @"directory in Preferences." retain];
      [self finish];
      return NO;
    }
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(taskDone:)
           name: NSTaskDidTerminateNotification object: task];
  NS_DURING
    [task launch];
  NS_HANDLER
    {
      [[NSNotificationCenter defaultCenter] removeObserver: self];
      status = -1;
      errors = [[localException reason] retain];
      [self finish];
      return NO;
    }
  NS_ENDHANDLER
  return YES;
}

- (void) cancel
{
  cancelled = YES;
  target = nil;
  if ([task isRunning])
    [task terminate];
}

- (NSData *) outputForFormat: (NSString *)fmt
{
  return [outputs objectForKey: fmt];
}
@end
