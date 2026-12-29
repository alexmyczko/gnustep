#import "GPEngine.h"
#include <unistd.h>
#include <signal.h>

@implementation GPRequest
- (void) dealloc
{
  [commands release];
  [context release];
  [output release];
  [image release];
  [geometry release];
  [super dealloc];
}
- (NSString *) output { return output; }
- (int) errors { return errors; }
- (NSData *) image { return image; }
- (NSDictionary *) geometry { return geometry; }
- (id) context { return context; }
- (GPRequestKind) kind { return kind; }
@end

/* ------------------------------------------------------------------ */

static NSString *searchPath(NSArray *names)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *dirs = [NSMutableArray array];
  NSString *path = [[[NSProcessInfo processInfo] environment] objectForKey: @"PATH"];
  NSEnumerator *ne, *de;
  NSString *n, *d;
  if (path)
    [dirs addObjectsFromArray: [path componentsSeparatedByString: @":"]];
  [dirs addObjectsFromArray: [NSArray arrayWithObjects: @"/usr/bin",
                                      @"/usr/local/bin", @"/opt/local/bin",
                                      @"/opt/homebrew/bin", nil]];
  ne = [names objectEnumerator];
  while ((n = [ne nextObject]) != nil)
    {
      de = [dirs objectEnumerator];
      while ((d = [de nextObject]) != nil)
        {
          NSString *p = [d stringByAppendingPathComponent: n];
          if ([d length] && [fm isExecutableFileAtPath: p])
            return p;
        }
    }
  return nil;
}

@interface GPEngine (Private)
- (void) sendNext;
- (void) finishCurrentWithErrors: (int)errs;
- (void) handleLine: (NSString *)line isError: (BOOL)isErr;
@end

@implementation GPEngine

+ (NSString *) gnuplotPath
{
  NSString *p = [[NSUserDefaults standardUserDefaults] stringForKey: @"GnuplotPath"];
  if ([p length] && [[NSFileManager defaultManager] isExecutableFileAtPath: p])
    return p;
  return searchPath([NSArray arrayWithObjects: @"gnuplot", @"gnuplot-qt",
                             @"gnuplot-x11", @"gnuplot-wx", @"gnuplot-nox", nil]);
}

+ (NSString *) interactiveGnuplotPath
{
  NSString *p = searchPath([NSArray arrayWithObjects: @"gnuplot-qt",
                                    @"gnuplot-x11", @"gnuplot-wx", nil]);
  return p ? p : [self gnuplotPath];
}

- (id) initWithDelegate: (id)d
{
  if ((self = [super init]) != nil)
    {
      static int counter = 0;
      delegate = d;
      queue = [NSMutableArray new];
      errBuf = [NSMutableString new];
      outBuf = [NSMutableString new];
      nextIdent = 1;
      imagePath = [[NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat: @"GnuPlotter-%d-%d.img",
                               (int)getpid(), ++counter]] retain];
      previewTerminal = @"pngcairo";
      previewFont = @"Sans,10";
    }
  return self;
}

- (void) dealloc
{
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [self stop];
  [[NSFileManager defaultManager] removeFileAtPath: imagePath handler: nil];
  [queue release];
  [errBuf release];
  [outBuf release];
  [imagePath release];
  [previewTerminal release];
  [previewFont release];
  [terminals release];
  [version release];
  [super dealloc];
}

- (void) setPreviewTerminal: (NSString *)term font: (NSString *)font
{
  ASSIGN(previewTerminal, [term length] ? term : @"pngcairo");
  ASSIGN(previewFont, font ? font : @"");
}

- (NSArray *) terminals { return terminals; }
- (NSString *) version { return version; }
- (BOOL) isRunning { return task != nil && [task isRunning]; }
- (BOOL) isBusy { return current != nil || [queue count] > 0; }

- (BOOL) start
{
  NSString *path = [GPEngine gnuplotPath];
  NSPipe *in, *out, *err;
  NSMutableDictionary *env;
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  if ([self isRunning])
    return YES;
  if (path == nil)
    return NO;

  in = [NSPipe pipe];
  out = [NSPipe pipe];
  err = [NSPipe pipe];
  env = [[[[NSProcessInfo processInfo] environment] mutableCopy] autorelease];
  [env setObject: @"cat" forKey: @"PAGER"];
  [env setObject: @"unknown" forKey: @"GNUTERM"];

  task = [NSTask new];
  [task setLaunchPath: path];
  [task setArguments: [NSArray array]];
  [task setEnvironment: env];
  [task setStandardInput: in];
  [task setStandardOutput: out];
  [task setStandardError: err];
  [task setCurrentDirectoryPath:
          [[NSUserDefaults standardUserDefaults] stringForKey: @"WorkingDirectory"]
          ? [[NSUserDefaults standardUserDefaults] stringForKey: @"WorkingDirectory"]
          : NSHomeDirectory()];
  NS_DURING
    [task launch];
  NS_HANDLER
    DESTROY(task);
    return NO;
  NS_ENDHANDLER

  toGnuplot = [[in fileHandleForWriting] retain];
  fromOut = [[out fileHandleForReading] retain];
  fromErr = [[err fileHandleForReading] retain];
  [errBuf setString: @""];
  [outBuf setString: @""];

  [nc addObserver: self selector: @selector(readData:)
             name: NSFileHandleReadCompletionNotification object: fromOut];
  [nc addObserver: self selector: @selector(readData:)
             name: NSFileHandleReadCompletionNotification object: fromErr];
  [nc addObserver: self selector: @selector(taskEnded:)
             name: NSTaskDidTerminateNotification object: task];
  [fromOut readInBackgroundAndNotify];
  [fromErr readInBackgroundAndNotify];

  /* learn about the installation */
  [self runCommands:
          @"print \"@@GPTERMS \".GPVAL_TERMINALS\n"
          @"print sprintf(\"@@GPVERSION %.1f.%s\", GPVAL_VERSION, GPVAL_PATCHLEVEL)\n"
               kind: GPRequestCommand size: NSZeroSize context: @"init"];
  return YES;
}

- (void) stop
{
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  if (task == nil)
    return;
  [nc removeObserver: self name: nil object: fromOut];
  [nc removeObserver: self name: nil object: fromErr];
  [nc removeObserver: self name: nil object: task];
  NS_DURING
    [toGnuplot closeFile];
  NS_HANDLER
  NS_ENDHANDLER
  if ([task isRunning])
    [task terminate];
  DESTROY(toGnuplot);
  DESTROY(fromOut);
  DESTROY(fromErr);
  DESTROY(task);
  if (current)
    {
      GPRequest *r = current;
      current = nil;
      r->errors = -1;
      [delegate engine: self finished: r];
      [r release];
    }
  [queue removeAllObjects];
}

- (void) restart
{
  [self stop];
  [self start];
}

- (void) interrupt
{
  if ([self isRunning])
    [task interrupt];
}

- (void) taskEnded: (NSNotification *)n
{
  /* drain whatever is left on the pipes */
  NSData *d;
  NS_DURING
    d = [fromErr availableData];
    if ([d length])
      [errBuf appendString: [[[NSString alloc] initWithData: d
                               encoding: NSUTF8StringEncoding] autorelease]];
  NS_HANDLER
  NS_ENDHANDLER
  if ([errBuf length])
    {
      [self handleLine: errBuf isError: YES];
      [errBuf setString: @""];
    }
  [delegate engine: self output: @"*** gnuplot exited; it will be restarted on the next command.\n"
           isError: YES];
  [self retain];
  [self stop];
  if ([delegate respondsToSelector: @selector(engineDidTerminate:)])
    [delegate engineDidTerminate: self];
  [self release];
}

/* ------------------------------------------------------------------ */

- (GPRequest *) runCommands: (NSString *)cmds
                       kind: (GPRequestKind)kind
                       size: (NSSize)size
                    context: (id)ctx
{
  GPRequest *r;
  if (![self isRunning] && ![self start])
    {
      [delegate engine: self
                output: @"*** Cannot start gnuplot. Install gnuplot or set its path in Preferences.\n"
               isError: YES];
      return nil;
    }
  if (kind == GPRequestPreview)
    {
      /* only the newest preview matters */
      NSInteger i;
      for (i = (NSInteger)[queue count] - 1; i >= 0; i--)
        if (((GPRequest *)[queue objectAtIndex: i])->kind == GPRequestPreview)
          [queue removeObjectAtIndex: i];
    }
  r = [[GPRequest new] autorelease];
  r->ident = nextIdent++;
  r->kind = kind;
  r->commands = [cmds copy];
  r->size = size;
  r->context = [ctx retain];
  r->output = [NSMutableString new];
  [queue addObject: r];
  if (current == nil)
    [self sendNext];
  return r;
}

- (void) writerThread: (NSArray *)args
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSFileHandle *fh = [args objectAtIndex: 0];
  NS_DURING
    [fh writeData: [args objectAtIndex: 1]];
  NS_HANDLER
  NS_ENDHANDLER
  [pool release];
}

- (void) sendNext
{
  NSMutableString *s;
  GPRequest *r;
  if (current != nil || [queue count] == 0 || ![self isRunning])
    return;
  r = [[queue objectAtIndex: 0] retain];
  [queue removeObjectAtIndex: 0];
  current = r;

  s = [NSMutableString string];
  [s appendString: @"set print\nreset errors\n"];
  if (r->kind == GPRequestPreview || r->kind == GPRequestCommand)
    {
      int w = (int)MAX(r->size.width, 64), h = (int)MAX(r->size.height, 48);
      NSString *opts = @"";
      if ([previewTerminal hasSuffix: @"cairo"] || [previewTerminal isEqual: @"png"])
        opts = [previewFont length]
          ? [NSString stringWithFormat: @"font \"%@\"", previewFont] : @"";
      [[NSFileManager defaultManager] removeFileAtPath: imagePath handler: nil];
      if (r->kind == GPRequestPreview || r->size.width > 0)
        [s appendFormat: @"set terminal %@ size %d,%d enhanced %@\n"
                         @"set output '%@'\n", previewTerminal, w, h, opts,
           imagePath];
    }
  [s appendString: r->commands];
  if (![s hasSuffix: @"\n"])
    [s appendString: @"\n"];
  if (r->kind != GPRequestExport)
    [s appendString: @"unset output\n"];
  [s appendFormat:
       @"if (exists(\"GPVAL_TERM_XMIN\") && exists(\"GPVAL_X_MIN\") && exists(\"GPVAL_Y_MIN\")) "
       @"print sprintf(\"@@GPGEOM %%g %%g %%g %%g %%g %%g %%g %%g %%g %%g %%g %%g\", "
       @"GPVAL_TERM_XMIN, GPVAL_TERM_XMAX, GPVAL_TERM_YMIN, GPVAL_TERM_YMAX, "
       @"GPVAL_X_MIN, GPVAL_X_MAX, GPVAL_Y_MIN, GPVAL_Y_MAX, "
       @"GPVAL_X2_MIN, GPVAL_X2_MAX, GPVAL_Y2_MIN, GPVAL_Y2_MAX)\n"
       @"print sprintf(\"@@GPDONE %d %%d\", GPVAL_ERRNO)\n", r->ident];

  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector(watchdog:) object: nil];
  [self performSelector: @selector(watchdog:)
             withObject: [NSNumber numberWithInt: r->ident] afterDelay: 20];
  [NSThread detachNewThreadSelector: @selector(writerThread:)
                           toTarget: self
                         withObject: [NSArray arrayWithObjects: toGnuplot,
                                        [s dataUsingEncoding: NSUTF8StringEncoding],
                                        nil]];
}

- (void) watchdog: (NSNumber *)ident
{
  if (current && current->ident == [ident intValue])
    [delegate engine: self
              output: @"*** gnuplot has not answered for 20 s (unfinished command such as an "
                      @"open '{' block, or a long computation). Use Plot > Interrupt gnuplot "
                      @"or Plot > Restart gnuplot if it is stuck.\n"
             isError: YES];
}

- (void) finishCurrentWithErrors: (int)errs
{
  GPRequest *r = current;
  if (r == nil)
    return;
  current = nil;
  r->errors = errs;
  if (r->kind != GPRequestExport)
    {
      NSData *d = [NSData dataWithContentsOfFile: imagePath];
      if ([d length] > 0)
        r->image = [d retain];
    }
  if ([r->context isEqual: @"init"])
    {
      /* nothing to report */
    }
  [delegate engine: self finished: r];
  [r release];
  [self sendNext];
}

- (void) handleLine: (NSString *)line isError: (BOOL)isErr
{
  if ([line hasPrefix: @"@@GPDONE "])
    {
      NSArray *parts = [line componentsSeparatedByString: @" "];
      int ident = [parts count] > 1 ? [[parts objectAtIndex: 1] intValue] : -1;
      int errs = [parts count] > 2 ? [[parts objectAtIndex: 2] intValue] : 0;
      if (current && current->ident == ident)
        [self finishCurrentWithErrors: errs];
      return;
    }
  if ([line hasPrefix: @"@@GPGEOM "])
    {
      NSArray *p = [[line substringFromIndex: 9] componentsSeparatedByString: @" "];
      if ([p count] >= 12 && current)
        {
          NSArray *k = [NSArray arrayWithObjects: @"txmin", @"txmax", @"tymin",
                                @"tymax", @"xmin", @"xmax", @"ymin", @"ymax",
                                @"x2min", @"x2max", @"y2min", @"y2max", nil];
          NSMutableDictionary *g = [NSMutableDictionary dictionary];
          NSUInteger i;
          for (i = 0; i < 12; i++)
            [g setObject: [NSNumber numberWithDouble: [[p objectAtIndex: i] doubleValue]]
                  forKey: [k objectAtIndex: i]];
          ASSIGN(current->geometry, g);
        }
      return;
    }
  if ([line hasPrefix: @"@@GPTERMS "])
    {
      NSArray *t = [[line substringFromIndex: 10] componentsSeparatedByCharactersInSet:
                            [NSCharacterSet whitespaceCharacterSet]];
      NSMutableArray *m = [NSMutableArray array];
      NSEnumerator *e = [t objectEnumerator];
      NSString *s;
      while ((s = [e nextObject]) != nil)
        if ([s length])
          [m addObject: s];
      ASSIGN(terminals, m);
      if (![m containsObject: previewTerminal])
        {
          if ([m containsObject: @"pngcairo"])
            ASSIGN(previewTerminal, @"pngcairo");
          else if ([m containsObject: @"png"])
            ASSIGN(previewTerminal, @"png");
        }
      return;
    }
  if ([line hasPrefix: @"@@GPVERSION "])
    {
      ASSIGN(version, [line substringFromIndex: 12]);
      return;
    }
  if (current)
    {
      [current->output appendString: line];
      [current->output appendString: @"\n"];
    }
  [delegate engine: self output: [line stringByAppendingString: @"\n"]
           isError: isErr];
}

- (void) readData: (NSNotification *)n
{
  NSFileHandle *fh = [n object];
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  BOOL isErr = (fh == fromErr);
  NSMutableString *buf = isErr ? errBuf : outBuf;
  NSRange r;

  if ([d length] == 0)
    return;   /* EOF; termination notification handles the rest */
  {
    NSString *s = [[NSString alloc] initWithData: d encoding: NSUTF8StringEncoding];
    if (s == nil)
      s = [[NSString alloc] initWithData: d encoding: NSISOLatin1StringEncoding];
    [buf appendString: s];
    [s release];
  }
  [self retain];
  while ((r = [buf rangeOfString: @"\n"]).location != NSNotFound)
    {
      NSString *line = [buf substringToIndex: r.location];
      [buf deleteCharactersInRange: NSMakeRange(0, r.location + 1)];
      [self handleLine: line isError: isErr];
    }
  if (fh == fromOut || fh == fromErr)
    [fh readInBackgroundAndNotify];
  [self release];
}

@end
