#import "AppController.h"
#import "GPDocument.h"
#import "GPEngine.h"
#import "GPUtil.h"

static NSMenuItem *addItem(NSMenu *m, NSString *title, SEL action, NSString *key, id target)
{
  NSMenuItem *i = (NSMenuItem *)[m addItemWithTitle: title action: action
                                      keyEquivalent: key ? key : @""];
  [i setTarget: target];
  return i;
}

static NSMenu *submenu(NSMenu *main, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  NSMenuItem *i = (NSMenuItem *)[main addItemWithTitle: title action: NULL keyEquivalent: @""];
  [main setSubmenu: m forItem: i];
  return m;
}

@implementation AppController

- (id) init
{
  if ((self = [super init]) != nil)
    documents = [NSMutableArray new];
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [documents release];
  [prefsPanel release];
  [helpPanel release];
  [super dealloc];
}

- (void) buildMenus
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"GnuPlotter"] autorelease];
  NSMenu *m;

  m = submenu(main, @"Info");
  addItem(m, @"Info Panel...", @selector(orderFrontStandardInfoPanel:), nil, NSApp);
  addItem(m, @"Preferences...", @selector(showPreferences:), @",", self);
  addItem(m, @"gnuplot Help...", @selector(showHelp:), @"?", self);

  m = submenu(main, @"Document");
  addItem(m, @"New", @selector(newDocument:), @"n", self);
  addItem(m, @"Open...", @selector(openDocument:), @"o", self);
  addItem(m, @"Save", @selector(saveDocument:), @"s", nil);
  addItem(m, @"Save As...", @selector(saveDocumentAs:), @"S", nil);
  addItem(m, @"Export Plot...", @selector(exportPlot:), @"e", nil);
  addItem(m, @"Save Generated Script...", @selector(saveGeneratedScript:), @"g", nil);
  addItem(m, @"Print...", @selector(printPlot:), @"p", nil);
  addItem(m, @"Close", @selector(performClose:), @"w", nil);

  m = submenu(main, @"Edit");
  addItem(m, @"Undo", @selector(undo:), @"z", nil);
  addItem(m, @"Redo", @selector(redo:), @"Z", nil);
  addItem(m, @"Cut", @selector(cut:), @"x", nil);
  addItem(m, @"Copy", @selector(copy:), @"c", nil);
  addItem(m, @"Paste", @selector(paste:), @"v", nil);
  addItem(m, @"Select All", @selector(selectAll:), @"a", nil);

  m = submenu(main, @"Plot");
  addItem(m, @"Replot", @selector(replot:), @"r", nil);
  addItem(m, @"Toggle Auto Replot", @selector(toggleAuto:), nil, nil);
  addItem(m, @"Unzoom", @selector(unzoom:), @"u", nil);
  addItem(m, @"Keep Zoom", @selector(keepZoom:), nil, nil);
  addItem(m, @"Show Generated Script", @selector(showGeneratedScript:), nil, nil);
  addItem(m, @"Open in gnuplot Window", @selector(openInGnuplotWindow:), nil, nil);
  addItem(m, @"Clear Console", @selector(clearConsole:), nil, nil);
  addItem(m, @"Interrupt gnuplot", @selector(interruptGnuplot:), @".", nil);
  addItem(m, @"Restart gnuplot", @selector(restartGnuplot:), nil, nil);

  m = submenu(main, @"Windows");
  addItem(m, @"Arrange in Front", @selector(arrangeInFront:), nil, nil);
  addItem(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m", nil);
  addItem(m, @"Close Window", @selector(performClose:), nil, nil);
  [NSApp setWindowsMenu: m];

  addItem(main, @"Hide", @selector(hide:), @"h", NSApp);
  addItem(main, @"Quit", @selector(terminate:), @"q", NSApp);
  [NSApp setMainMenu: main];
}

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenus];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(documentClosed:)
           name: @"GPDocumentClosed" object: nil];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  [self performSelector: @selector(openInitialDocument) withObject: nil afterDelay: 0.1];
  if ([GPEngine gnuplotPath] == nil)
    GPAlert(@"gnuplot not found",
            @"GnuPlotter needs the gnuplot program. Install it (e.g. apt install gnuplot) "
            @"or set its location in Preferences.");
}

- (void) openInitialDocument
{
  /* open files named on the command line (skipping "-Key value" defaults) */
  NSArray *args = [[NSProcessInfo processInfo] arguments];
  NSUInteger i;
  for (i = 1; i < [args count]; i++)
    {
      NSString *a = [args objectAtIndex: i];
      if ([a hasPrefix: @"-"])
        {
          i++;
          continue;
        }
      if ([[NSFileManager defaultManager] fileExistsAtPath: a])
        [self openPath: a];
    }
  if ([documents count] == 0)
    [self newDocument: nil];
}

- (void) documentClosed: (NSNotification *)n
{
  id d = [n object];
  [d retain];
  [documents removeObjectIdenticalTo: d];
  [d autorelease];
}

- (BOOL) openPath: (NSString *)p
{
  GPDocument *d;
  NSEnumerator *e = [documents objectEnumerator];
  p = [p stringByStandardizingPath];
  if (![p isAbsolutePath])
    p = [[[NSFileManager defaultManager] currentDirectoryPath]
          stringByAppendingPathComponent: p];
  while ((d = [e nextObject]) != nil)
    if ([[d path] isEqual: p] || [[d sourcePath] isEqual: p])
      {
        [[d window] makeKeyAndOrderFront: nil];
        return YES;
      }
  d = [[GPDocument alloc] initWithPath: p];
  if (d == nil)
    return NO;
  [documents addObject: d];
  [d release];
  return YES;
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  return [self openPath: file];
}

- (void) newDocument: (id)sender
{
  GPDocument *d = [[GPDocument alloc] initWithPath: nil];
  if (d)
    {
      [documents addObject: d];
      [d release];
    }
}

- (void) openDocument: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSEnumerator *e;
  NSString *f;
  [op setAllowsMultipleSelection: YES];
  if ([op runModalForTypes: nil] != NSOKButton)
    return;
  e = [[op filenames] objectEnumerator];
  while ((f = [e nextObject]) != nil)
    [self openPath: f];
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)app
{
  NSEnumerator *e = [[[documents copy] autorelease] objectEnumerator];
  GPDocument *d;
  while ((d = [e nextObject]) != nil)
    if ([d isDirty])
      {
        [[d window] makeKeyAndOrderFront: nil];
        if (![(id)d windowShouldClose: [d window]])
          return NSTerminateCancel;
      }
  return NSTerminateNow;
}

/* ------------------------------------------------------------------ */
/* Preferences                                                        */

- (void) browseGnuplot: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  if ([op runModalForDirectory: @"/usr/bin" file: nil types: nil] == NSOKButton)
    [prefPath setStringValue: [[op filenames] objectAtIndex: 0]];
}

- (void) savePreferences: (id)sender
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSString *oldPath = [GPEngine gnuplotPath];
  NSEnumerator *e;
  GPDocument *d;
#define SETPREF(field, key) \
  if ([GPStr([field stringValue]) length]) \
    [ud setObject: GPStr([field stringValue]) forKey: key]; \
  else \
    [ud removeObjectForKey: key];
  SETPREF(prefPath, @"GnuplotPath");
  SETPREF(prefFont, @"PreviewFont");
  SETPREF(prefDir, @"WorkingDirectory");
  SETPREF(prefHelp, @"GnuplotHelpFile");
  [ud setObject: [prefTerm titleOfSelectedItem] forKey: @"PreviewTerminal"];
  [ud setBool: [prefAuto state] == NSOnState forKey: @"AutoReplot"];
  [ud synchronize];
  e = [documents objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      [d applyPreferences];
      if (![oldPath isEqual: [GPEngine gnuplotPath]])
        [d restartGnuplot: nil];
      [d replot: nil];
    }
  [prefsPanel orderOut: nil];
}

- (void) showPreferences: (id)sender
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  if (prefsPanel == nil)
    {
      GPFlippedView *v = [[[GPFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 480, 250)] autorelease];
      NSButton *b;
      prefsPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 480, 250)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask
                        backing: NSBackingStoreBuffered defer: NO];
      [prefsPanel setTitle: @"Preferences"];
      [prefsPanel setContentView: v];
      [prefsPanel setReleasedWhenClosed: NO];
      GPLabel(v, @"gnuplot program:", NSMakeRect(12, 15, 120, 18));
      prefPath = GPField(v, @"", NSMakeRect(136, 12, 250, 22));
      GPButton(v, @"Browse", NSMakeRect(392, 11, 76, 24), self, @selector(browseGnuplot:));
      GPSmallLabel(v, @"Leave empty to search $PATH for gnuplot.", NSMakeRect(136, 36, 300, 14));
      GPLabel(v, @"Preview terminal:", NSMakeRect(12, 61, 120, 18));
      prefTerm = GPPopup(v, [NSArray arrayWithObjects: @"pngcairo", @"png", nil],
                         NSMakeRect(136, 58, 120, 22), nil, NULL);
      GPLabel(v, @"Preview font:", NSMakeRect(12, 91, 120, 18));
      prefFont = GPField(v, @"", NSMakeRect(136, 88, 120, 22));
      GPLabel(v, @"Working directory:", NSMakeRect(12, 121, 120, 18));
      prefDir = GPField(v, @"", NSMakeRect(136, 118, 332, 22));
      GPLabel(v, @"Help file (.gih):", NSMakeRect(12, 151, 120, 18));
      prefHelp = GPField(v, @"", NSMakeRect(136, 148, 332, 22));
      prefAuto = GPSwitch(v, @"Replot automatically while editing (new windows)",
                          NSMakeRect(12, 180, 400, 20), nil, NULL);
      GPButton(v, @"Cancel", NSMakeRect(270, 214, 94, 26), prefsPanel, @selector(orderOut:));
      b = GPButton(v, @"Save", NSMakeRect(374, 214, 94, 26), self, @selector(savePreferences:));
      [b setKeyEquivalent: @"\r"];
      [prefsPanel center];
    }
  [prefPath setStringValue: [ud stringForKey: @"GnuplotPath"] ? [ud stringForKey: @"GnuplotPath"] : @""];
  [prefFont setStringValue: [ud stringForKey: @"PreviewFont"] ? [ud stringForKey: @"PreviewFont"] : @"Sans,10"];
  [prefDir setStringValue: [ud stringForKey: @"WorkingDirectory"] ? [ud stringForKey: @"WorkingDirectory"] : NSHomeDirectory()];
  [prefHelp setStringValue: [ud stringForKey: @"GnuplotHelpFile"] ? [ud stringForKey: @"GnuplotHelpFile"] : @""];
  [prefTerm selectItemWithTitle: [ud stringForKey: @"PreviewTerminal"] ? [ud stringForKey: @"PreviewTerminal"] : @"pngcairo"];
  [prefAuto setState: ([ud objectForKey: @"AutoReplot"] == nil || [ud boolForKey: @"AutoReplot"])
            ? NSOnState : NSOffState];
  [prefsPanel makeKeyAndOrderFront: nil];
}

/* ------------------------------------------------------------------ */
/* gnuplot help browser                                               */

- (void) helpWriter: (NSArray *)args
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NS_DURING
    [(NSFileHandle *)[args objectAtIndex: 0] writeData: [args objectAtIndex: 1]];
    [[args objectAtIndex: 0] closeFile];
  NS_HANDLER
  NS_ENDHANDLER
  [pool release];
}

- (NSString *) helpFor: (NSString *)topic
{
  NSString *gp = [GPEngine gnuplotPath];
  NSTask *t;
  NSPipe *in, *out, *err;
  NSMutableString *input, *s;
  NSMutableDictionary *env;
  NSString *hf = [[NSUserDefaults standardUserDefaults] stringForKey: @"GnuplotHelpFile"];
  NSData *d;
  int i;

  if (gp == nil)
    return @"gnuplot not found.";
  t = [[NSTask new] autorelease];
  in = [NSPipe pipe];
  out = [NSPipe pipe];
  err = [NSPipe pipe];
  env = [[[[NSProcessInfo processInfo] environment] mutableCopy] autorelease];
  [env setObject: @"cat" forKey: @"PAGER"];
  [env setObject: @"unknown" forKey: @"GNUTERM"];
  if ([hf length])
    [env setObject: hf forKey: @"GNUHELP"];
  [t setLaunchPath: gp];
  [t setEnvironment: env];
  [t setStandardInput: in];
  [t setStandardOutput: out];
  [t setStandardError: err];
  input = [NSMutableString stringWithFormat: @"help %@\n", topic];
  for (i = 0; i < 400; i++)
    [input appendString: @"\n"];
  /* end the session explicitly; do not depend on stdin EOF */
  [input appendString: @"quit\n"];
  NS_DURING
    [t launch];
  NS_HANDLER
    return [localException reason];
  NS_ENDHANDLER
  [NSThread detachNewThreadSelector: @selector(helpWriter:) toTarget: self
                         withObject: [NSArray arrayWithObjects: [in fileHandleForWriting],
                                        [input dataUsingEncoding: NSUTF8StringEncoding], nil]];
  /* gnuplot buffers stdout but not stderr: read them separately and
     keep the help text (stdout) before the subtopic list (stderr) */
  {
    NSMutableData *md = [NSMutableData dataWithData:
                           [[out fileHandleForReading] readDataToEndOfFile]];
    [md appendData: [[err fileHandleForReading] readDataToEndOfFile]];
    d = md;
  }
  [t waitUntilExit];
  s = [[[NSMutableString alloc] initWithData: d encoding: NSUTF8StringEncoding] autorelease];
  if (s == nil)
    s = [[[NSMutableString alloc] initWithData: d encoding: NSISOLatin1StringEncoding] autorelease];
  [s replaceOccurrencesOfString: @"Press return for more: " withString: @""
                        options: 0 range: NSMakeRange(0, [s length])];
  /* drop trailing prompts */
  {
    NSArray *lines = [s componentsSeparatedByString: @"\n"];
    NSMutableArray *keep = [NSMutableArray array];
    NSEnumerator *e = [lines objectEnumerator];
    NSString *l;
    while ((l = [e nextObject]) != nil)
      {
        NSString *t2 = GPStr(l);
        NSRange r = [l rangeOfString: @"Subtopic of "];
        if ([t2 hasPrefix: @"Help topic:"])
          continue;
        if (r.location != NSNotFound)
          {
            /* "Subtopic of xxx: " prompt; keep text before it if any */
            if (r.location > 0)
              [keep addObject: [l substringToIndex: r.location]];
            continue;
          }
        [keep addObject: l];
      }
    while ([keep count] && [GPStr([keep lastObject]) length] == 0)
      [keep removeLastObject];
    return [keep componentsJoinedByString: @"\n"];
  }
}

- (void) lookupHelp: (id)sender
{
  NSString *topic = GPStr([helpTopic stringValue]);
  if (sender && [sender isKindOfClass: [NSButton class]] && [[sender title] isEqual: @"Contents"])
    topic = @"";
  [helpText setString: @"Looking up..."];
  [helpText display];
  [helpText setString: [self helpFor: topic]];
  [helpText scrollRangeToVisible: NSMakeRange(0, 0)];
}

- (void) showHelpTopic: (NSString *)topic
{
  [self showHelp: nil];
  [helpTopic setStringValue: topic];
  [helpText setString: [self helpFor: topic]];
  [helpText scrollRangeToVisible: NSMakeRange(0, 0)];
}

- (void) showHelp: (id)sender
{
  if (helpPanel == nil)
    {
      NSView *v;
      NSButton *b;
      helpPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 640, 560)
                     styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                       backing: NSBackingStoreBuffered defer: NO];
      [helpPanel setTitle: @"gnuplot Help"];
      [helpPanel setReleasedWhenClosed: NO];
      [helpPanel setFloatingPanel: NO];
      [helpPanel setHidesOnDeactivate: NO];
      v = [helpPanel contentView];
      [GPLabel(v, @"Topic:", NSMakeRect(8, 531, 44, 18))
        setAutoresizingMask: NSViewMinYMargin];
      helpTopic = GPField(v, @"plot", NSMakeRect(54, 528, 380, 24));
      [helpTopic setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      [helpTopic setTarget: self];
      [helpTopic setAction: @selector(lookupHelp:)];
      b = GPButton(v, @"Show", NSMakeRect(440, 527, 90, 26), self, @selector(lookupHelp:));
      [b setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
      b = GPButton(v, @"Contents", NSMakeRect(536, 527, 96, 26), self, @selector(lookupHelp:));
      [b setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
      helpText = GPTextArea(v, NSMakeRect(0, 0, 640, 520), NO, YES);
      [helpPanel center];
      [self lookupHelp: nil];
    }
  [helpPanel makeKeyAndOrderFront: nil];
}

@end
