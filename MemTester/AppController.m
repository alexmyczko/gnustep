/* MemTester.app - a GNUstep front end for memtester(8).
 *
 * memtester is run as a child process; its stdout (which draws progress
 * with backspaces) is fed through a tiny line emulator and parsed to drive
 * the progress bars and the results table.
 */
#import "AppController.h"
#include <string.h>
#include <stdio.h>
#include <signal.h>
#include <sys/resource.h>
#include <unistd.h>

#define DEFAULT_MEMTESTER @"/usr/sbin/memtester"

/* name, number of set/test iterations it prints (0 = spinner), weight */
static struct { const char *name; int steps; int weight; } kTests[] = {
  { "Stuck Address",        16,  16 },
  { "Random Value",          0,   1 },
  { "Compare XOR",           0,   1 },
  { "Compare SUB",           0,   1 },
  { "Compare MUL",           0,   1 },
  { "Compare DIV",           0,   1 },
  { "Compare OR",            0,   1 },
  { "Compare AND",           0,   1 },
  { "Sequential Increment",  0,   1 },
  { "Solid Bits",           64,  64 },
  { "Block Sequential",    256, 256 },
  { "Checkerboard",         64,  64 },
  { "Bit Spread",          128, 128 },
  { "Bit Flip",            512, 512 },
  { "Walking Ones",        128, 128 },
  { "Walking Zeroes",      128, 128 },
  { "8-bit Writes",          0,   2 },
  { "16-bit Writes",         0,   2 },
};

static NSString *fmtTime(double s)
{
  long t = (long)(s + 0.5);
  return [NSString stringWithFormat: @"%02ld:%02ld:%02ld",
                   t / 3600, (t / 60) % 60, t % 60];
}

static NSString *shellQuote(NSString *s)
{
  if ([s length] == 0)
    return @"''";
  NSCharacterSet *safe = [NSCharacterSet characterSetWithCharactersInString:
    @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-./=:,+@%"];
  if ([[s stringByTrimmingCharactersInSet: safe] length] == 0)
    return s;
  return [NSString stringWithFormat: @"'%@'",
    [s stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"]];
}

@implementation AppController

/* ------------------------------------------------------------------ */
/* UI helpers                                                          */

- (NSTextField *) label: (NSString *)text frame: (NSRect)r in: (NSView *)v
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: text];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  [v addSubview: f];
  return f;
}

- (NSTextField *) field: (NSString *)text frame: (NSRect)r in: (NSView *)v
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: text];
  [f setDelegate: self];
  [v addSubview: f];
  return f;
}

- (NSButton *) check: (NSString *)title frame: (NSRect)r in: (NSView *)v
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: title];
  [b setTarget: self];
  [b setAction: @selector(optionChanged:)];
  [v addSubview: b];
  return b;
}

- (NSButton *) button: (NSString *)title frame: (NSRect)r action: (SEL)a
                   in: (NSView *)v
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setTarget: self];
  [b setAction: a];
  [v addSubview: b];
  return b;
}

- (NSBox *) box: (NSString *)title frame: (NSRect)r in: (NSView *)v
{
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setContentViewMargins: NSMakeSize(6, 4)];
  [v addSubview: b];
  [b sizeToFit];
  [b setFrame: r];
  return b;
}

/* ------------------------------------------------------------------ */
/* Setup                                                               */

- (void) setupMenu
{
  NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"MemTester"] autorelease];
  [menu addItemWithTitle: @"Info..."
                  action: @selector(orderFrontStandardInfoPanel:)
           keyEquivalent: @""];
  [menu addItemWithTitle: @"Save Log..."
                  action: @selector(saveLog:)
           keyEquivalent: @"s"];
  [menu addItemWithTitle: @"Hide" action: @selector(hide:) keyEquivalent: @"h"];
  [menu addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: menu];
}

- (void) detectNarrowWrites: (NSString *)path
{
  NSData *d = [NSData dataWithContentsOfFile: path];
  const char *needle = "8-bit Writes";
  hasNarrow = (d != nil
               && memmem([d bytes], [d length], needle, strlen(needle)) != NULL);
  testCount = hasNarrow ? 18 : 16;
}

- (unsigned long long) availableMB
{
  NSString *s = [NSString stringWithContentsOfFile: @"/proc/meminfo"];
  NSEnumerator *e = [[s componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]) != nil)
    {
      if ([line hasPrefix: @"MemAvailable:"])
        {
          unsigned long long kb = 0;
          sscanf([line UTF8String], "MemAvailable: %llu", &kb);
          return kb / 1024;
        }
    }
  return 0;
}

- (void) buildWindow
{
  NSRect wr = NSMakeRect(100, 100, 860, 760);
  window = [[NSWindow alloc] initWithContentRect: wr
                                       styleMask: NSTitledWindowMask
                                                | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setTitle: @"MemTester"];
  [window setMinSize: NSMakeSize(860, 700)];
  [window setDelegate: self];
  /* Tiling WMs (e.g. Hyprland) may force the window below minSize.
     Lay everything out inside a container that is clamped to the
     minimum size, so autoresizing never produces negative widths. */
  rootView = [[[NSView alloc] initWithFrame:
                [[window contentView] bounds]] autorelease];
  [rootView setAutoresizingMask: NSViewNotSizable];
  [rootView setAutoresizesSubviews: YES];
  [[window contentView] addSubview: rootView];
  NSView *cv = rootView;
  NSBox *b; NSView *v; int i;

  /* ---- Memory & loops ------------------------------------------- */
  b = [self box: @"Memory & Loops" frame: NSMakeRect(10, 580, 420, 170) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin];
  v = [b contentView];
  [self label: @"Memory to test:" frame: NSMakeRect(4, 118, 110, 22) in: v];
  memField = [self field: @"256" frame: NSMakeRect(118, 118, 90, 22) in: v];
  unitPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(212, 117, 70, 24)
                                          pullsDown: NO] autorelease];
  [unitPopup addItemsWithTitles:
    [NSArray arrayWithObjects: @"B", @"K", @"M", @"G", nil]];
  [unitPopup selectItemWithTitle: @"M"];
  [unitPopup setTarget: self];
  [unitPopup setAction: @selector(optionChanged:)];
  [v addSubview: unitPopup];
  availLabel = [self label: @"" frame: NSMakeRect(288, 118, 120, 22) in: v];

  [self label: @"Loops:" frame: NSMakeRect(4, 88, 110, 22) in: v];
  loopsField = [self field: @"1" frame: NSMakeRect(118, 88, 90, 22) in: v];
  infiniteCheck = [self check: @"Infinite (until stopped)"
                        frame: NSMakeRect(214, 88, 190, 22) in: v];

  userLabel = [self label: @"" frame: NSMakeRect(4, 58, 404, 22) in: v];

  [self label: @"memtester:" frame: NSMakeRect(4, 28, 110, 22) in: v];
  pathField = [self field: DEFAULT_MEMTESTER
                    frame: NSMakeRect(118, 28, 200, 22) in: v];
  browseButton = [self button: @"Browse..." frame: NSMakeRect(322, 27, 84, 24)
                       action: @selector(browseMemtester:) in: v];
  lockHint = [self label: @"" frame: NSMakeRect(4, 2, 404, 20) in: v];

  /* ---- Physical memory ------------------------------------------- */
  b = [self box: @"Physical Memory (advanced, dangerous)"
          frame: NSMakeRect(10, 455, 420, 120) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin];
  v = [b contentView];
  physCheck = [self check: @"Test physical address (-p), hex:"
                    frame: NSMakeRect(4, 68, 240, 22) in: v];
  physField = [self field: @"0x0" frame: NSMakeRect(250, 68, 156, 22) in: v];
  devCheck = [self check: @"Device (-d):"
                   frame: NSMakeRect(4, 38, 110, 22) in: v];
  devField = [self field: @"/dev/mem" frame: NSMakeRect(118, 38, 200, 22) in: v];
  devBrowseButton = [self button: @"Browse..."
                           frame: NSMakeRect(322, 37, 84, 24)
                          action: @selector(browseDevice:) in: v];
  uncachedCheck = [self check: @"Open device without O_SYNC (-u)"
                        frame: NSMakeRect(4, 8, 400, 22) in: v];

  /* ---- Tests ------------------------------------------------------ */
  b = [self box: @"Tests (MEMTESTER_TEST_MASK)"
          frame: NSMakeRect(440, 455, 410, 295) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin];
  v = [b contentView];
  for (i = 0; i < testCount; i++)
    {
      int col = i < 9 ? 0 : 1, row = i < 9 ? i : i - 9;
      NSString *t = testNames[i];
      if (i > 0)
        t = [NSString stringWithFormat: @"%@  (bit %d)", t, i - 1];
      testChecks[i] = [self check: t
                            frame: NSMakeRect(4 + col * 200, 236 - row * 25,
                                              198, 22)
                               in: v];
      [testChecks[i] setState: NSOnState];
    }
  [testChecks[0] setEnabled: NO];
  allButton = [self button: @"All" frame: NSMakeRect(220, 6, 80, 24)
                    action: @selector(selectAll:) in: v];
  noneButton = [self button: @"None" frame: NSMakeRect(310, 6, 80, 24)
                     action: @selector(selectNone:) in: v];
  if (!hasNarrow)
    [self label: @"(8/16-bit write tests not built in)"
          frame: NSMakeRect(204, 36, 200, 20) in: v];

  /* ---- Command preview & buttons ---------------------------------- */
  [[self label: @"Command:" frame: NSMakeRect(10, 422, 70, 22) in: cv]
    setAutoresizingMask: NSViewMinYMargin];
  commandField = [self label: @"" frame: NSMakeRect(80, 422, 770, 22) in: cv];
  [commandField setSelectable: YES];
  [commandField setBezeled: YES];
  [commandField setDrawsBackground: YES];
  [commandField setBackgroundColor: [NSColor controlBackgroundColor]];
  [commandField setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];

  startButton = [self button: @"Start" frame: NSMakeRect(10, 388, 100, 26)
                      action: @selector(start:) in: cv];
  [startButton setKeyEquivalent: @"\r"];
  stopButton = [self button: @"Stop" frame: NSMakeRect(116, 388, 100, 26)
                     action: @selector(stop:) in: cv];
  [stopButton setEnabled: NO];
  clearButton = [self button: @"Clear Log" frame: NSMakeRect(222, 388, 100, 26)
                      action: @selector(clearLog:) in: cv];
  saveButton = [self button: @"Save Log..." frame: NSMakeRect(328, 388, 100, 26)
                     action: @selector(saveLog:) in: cv];
  [startButton setAutoresizingMask: NSViewMinYMargin];
  [stopButton setAutoresizingMask: NSViewMinYMargin];
  [clearButton setAutoresizingMask: NSViewMinYMargin];
  [saveButton setAutoresizingMask: NSViewMinYMargin];
  infoLabel = [self label: @"" frame: NSMakeRect(440, 390, 410, 22) in: cv];
  [infoLabel setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];

  /* ---- Progress --------------------------------------------------- */
  b = [self box: @"Progress" frame: NSMakeRect(10, 255, 840, 125) in: cv];
  [b setAutoresizingMask: NSViewMinYMargin | NSViewWidthSizable];
  v = [b contentView];
  loopLabel = [self label: @"Idle" frame: NSMakeRect(4, 76, 300, 20) in: v];
  timeLabel = [self label: @"" frame: NSMakeRect(310, 76, 340, 20) in: v];
  errorLabel = [self label: @"" frame: NSMakeRect(660, 76, 160, 20) in: v];
  [timeLabel setAutoresizingMask: NSViewWidthSizable];
  [errorLabel setAutoresizingMask: NSViewMinXMargin];
  overallBar = [[[NSProgressIndicator alloc]
                  initWithFrame: NSMakeRect(4, 54, 816, 18)] autorelease];
  [overallBar setIndeterminate: NO];
  [overallBar setMinValue: 0];
  [overallBar setMaxValue: 100];
  [overallBar setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: overallBar];
  testLabel = [self label: @"" frame: NSMakeRect(4, 26, 816, 20) in: v];
  [testLabel setAutoresizingMask: NSViewWidthSizable];
  testBar = [[[NSProgressIndicator alloc]
               initWithFrame: NSMakeRect(4, 4, 816, 18)] autorelease];
  [testBar setIndeterminate: NO];
  [testBar setMinValue: 0];
  [testBar setMaxValue: 100];
  [testBar setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: testBar];

  /* ---- Results table ---------------------------------------------- */
  NSScrollView *sv = [[[NSScrollView alloc]
                        initWithFrame: NSMakeRect(10, 10, 330, 240)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewHeightSizable];
  table = [[[NSTableView alloc]
             initWithFrame: [[sv contentView] bounds]] autorelease];
  NSArray *cols = [NSArray arrayWithObjects:
    @"Test", @"Status", @"Passed", @"Failed", nil];
  float widths[] = { 128, 64, 56, 56 };
  for (i = 0; i < 4; i++)
    {
      NSTableColumn *c = [[[NSTableColumn alloc]
                            initWithIdentifier: [cols objectAtIndex: i]]
                           autorelease];
      [[c headerCell] setStringValue: [cols objectAtIndex: i]];
      [c setWidth: widths[i]];
      [c setEditable: NO];
      [table addTableColumn: c];
    }
  [table setDataSource: self];
  [table setDelegate: self];
  [sv setDocumentView: table];
  [cv addSubview: sv];

  /* ---- Log -------------------------------------------------------- */
  sv = [[[NSScrollView alloc]
          initWithFrame: NSMakeRect(350, 10, 500, 240)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  NSSize cs = [sv contentSize];
  logView = [[[NSTextView alloc]
               initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)]
              autorelease];
  [logView setEditable: NO];
  [logView setRichText: YES];
  [logView setMinSize: NSMakeSize(0, cs.height)];
  [logView setMaxSize: NSMakeSize(1e7, 1e7)];
  [logView setVerticallyResizable: YES];
  [logView setHorizontallyResizable: NO];
  [logView setAutoresizingMask: NSViewWidthSizable];
  [[logView textContainer] setWidthTracksTextView: YES];
  [logView setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [sv setDocumentView: logView];
  [cv addSubview: sv];
}

- (void) layoutRootView
{
  NSRect cb = [[window contentView] bounds];
  NSSize min = NSMakeSize(860, 700);   /* matches setMinSize: above */
  float w = cb.size.width  > min.width  ? cb.size.width  : min.width;
  float h = cb.size.height > min.height ? cb.size.height : min.height;
  /* keep top-left anchored; excess is clipped at the bottom/right */
  [rootView setFrame: NSMakeRect(0, cb.size.height - h, w, h)];
  [rootView setNeedsDisplay: YES];
}

- (void) windowDidResize: (NSNotification *)n
{
  [self layoutRootView];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  int i;
  [self detectNarrowWrites: DEFAULT_MEMTESTER];
  for (i = 0; i < MT_MAX_TESTS; i++)
    {
      testNames[i] = [[NSString alloc] initWithUTF8String: kTests[i].name];
      testHeaders[i] = [[NSString alloc] initWithFormat: @"  %-20s: ",
                                         kTests[i].name];
      testSteps[i] = kTests[i].steps;
      testWeight[i] = kTests[i].weight;
    }
  currentTest = -1;
  [self setupMenu];
  [self buildWindow];
  [availLabel setStringValue:
    [NSString stringWithFormat: @"(%llu MB avail.)", [self availableMB]]];
  if (geteuid() == 0)
    [userLabel setStringValue: @"Running as root: tested memory can be locked."];
  else
    [userLabel setStringValue: [NSString stringWithFormat:
      @"Running as user %@ (start MemTester as root to lock more).",
      NSUserName()]];
  [self optionChanged: nil];
  [self resetStatus];
  [window center];
  [window makeKeyAndOrderFront: nil];
  [self appendLog: @"MemTester - GUI for memtester.\n"
                   @"Choose options and press Start. Testing without root "
                   @"(mlock) is slower and less effective.\n\n"
            color: [NSColor darkGrayColor]];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  if (task != nil && [task isRunning])
    {
      [task terminate];
      [outHandle closeFile];
      [errHandle closeFile];
    }
}

/* ------------------------------------------------------------------ */
/* Options                                                             */

- (unsigned long) testMask: (BOOL *)allSelected
{
  unsigned long mask = 0;
  int i;
  BOOL all = YES;
  for (i = 1; i < testCount; i++)
    {
      if ([testChecks[i] state] == NSOnState)
        mask |= 1UL << (i - 1);
      else
        all = NO;
    }
  if (allSelected)
    *allSelected = all;
  return mask;
}

/* Returns nil and sets *err if options are invalid. */
- (NSArray *) memtesterArgs: (NSString **)err
{
  NSMutableArray *a = [NSMutableArray array];
  NSString *mem = [[memField stringValue] stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceCharacterSet]];
  unsigned long long m = 0;
  char junk;

  if ([physCheck state] == NSOnState)
    {
      NSString *p = [[physField stringValue] stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceCharacterSet]];
      unsigned long long addr;
      if (sscanf([p UTF8String], "%llx%c", &addr, &junk) != 1)
        {
          if (err) *err = @"Physical address must be a hexadecimal number.";
          return nil;
        }
      [a addObject: @"-p"];
      [a addObject: p];
      if ([devCheck state] == NSOnState)
        {
          if ([[devField stringValue] length] == 0)
            {
              if (err) *err = @"Device path is empty.";
              return nil;
            }
          [a addObject: @"-d"];
          [a addObject: [devField stringValue]];
        }
      if ([uncachedCheck state] == NSOnState)
        [a addObject: @"-u"];
    }

  if (sscanf([mem UTF8String], "%llu%c", &m, &junk) != 1 || m == 0)
    {
      if (err) *err = @"Memory amount must be a positive whole number.";
      return nil;
    }
  [a addObject: [NSString stringWithFormat: @"%llu%@", m,
                          [unitPopup titleOfSelectedItem]]];

  if ([infiniteCheck state] != NSOnState)
    {
      unsigned long l = 0;
      if (sscanf([[loopsField stringValue] UTF8String], "%lu%c", &l, &junk) != 1
          || l == 0)
        {
          if (err) *err = @"Loops must be a positive whole number "
                          @"(or tick Infinite).";
          return nil;
        }
      [a addObject: [NSString stringWithFormat: @"%lu", l]];
    }
  return a;
}

/* Mask value for MEMTESTER_TEST_MASK, or nil if all tests are selected.
 * memtester treats 0 as "all", so "none" uses an unused bit, which makes
 * it run only the Stuck Address test. */
- (NSString *) maskString
{
  BOOL all;
  unsigned long mask = [self testMask: &all];
  if (all)
    return nil;
  if (mask == 0)
    mask = 1UL << 30;
  return [NSString stringWithFormat: @"0x%lx", mask];
}

- (unsigned long long) requestedBytes
{
  unsigned long long m = 0;
  sscanf([[memField stringValue] UTF8String], "%llu", &m);
  switch ([unitPopup indexOfSelectedItem])
    {
      case 1: m <<= 10; break;
      case 2: m <<= 20; break;
      case 3: m <<= 30; break;
    }
  return m;
}

- (void) updateLockHint
{
  struct rlimit rl;
  NSString *s = @"Tests run in order; Stuck Address always runs first.";
  NSColor *c = [NSColor controlTextColor];
  if (geteuid() != 0
      && [physCheck state] != NSOnState
      && getrlimit(RLIMIT_MEMLOCK, &rl) == 0 && rl.rlim_cur != RLIM_INFINITY
      && [self requestedBytes] > (unsigned long long)rl.rlim_cur)
    {
      s = [NSString stringWithFormat: @"Without root, mlock limit is %llu KB: "
                    @"memtester will shrink to it!",
                    (unsigned long long)rl.rlim_cur / 1024];
      c = [NSColor redColor];
    }
  [lockHint setStringValue: s];
  [lockHint setTextColor: c];
}

- (void) optionChanged: (id)sender
{
  BOOL phys = [physCheck state] == NSOnState;
  BOOL idle = (task == nil);
  [physField setEnabled: idle && phys];
  [devCheck setEnabled: idle && phys];
  [devField setEnabled: idle && phys && [devCheck state] == NSOnState];
  [devBrowseButton setEnabled: idle && phys && [devCheck state] == NSOnState];
  [uncachedCheck setEnabled: idle && phys];
  [loopsField setEnabled: idle && [infiniteCheck state] != NSOnState];

  if (sender == pathField)
    {
      [self detectNarrowWrites: [pathField stringValue]];
    }

  [self updateLockHint];
  NSString *err = nil;
  NSArray *args = [self memtesterArgs: &err];
  if (args == nil)
    {
      [commandField setStringValue: [@"Invalid options: " stringByAppendingString: err]];
      [commandField setTextColor: [NSColor redColor]];
      return;
    }
  NSMutableString *s = [NSMutableString string];
  NSString *mask = [self maskString];
  if (mask != nil)
    [s appendFormat: @"MEMTESTER_TEST_MASK=%@ ", mask];
  [s appendString: shellQuote([pathField stringValue])];
  NSEnumerator *e = [args objectEnumerator];
  NSString *x;
  while ((x = [e nextObject]) != nil)
    [s appendFormat: @" %@", shellQuote(x)];
  [commandField setStringValue: s];
  [commandField setTextColor: [NSColor controlTextColor]];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  [self optionChanged: [n object]];
}

- (void) selectAll: (id)sender
{
  int i;
  for (i = 1; i < testCount; i++)
    [testChecks[i] setState: NSOnState];
  [self optionChanged: sender];
}

- (void) selectNone: (id)sender
{
  int i;
  for (i = 1; i < testCount; i++)
    [testChecks[i] setState: NSOffState];
  [self optionChanged: sender];
}

- (void) browseMemtester: (id)sender
{
  NSOpenPanel *p = [NSOpenPanel openPanel];
  [p setCanChooseDirectories: NO];
  [p setAllowsMultipleSelection: NO];
  if ([p runModalForDirectory: @"/usr/sbin" file: nil types: nil] == NSOKButton)
    {
      [pathField setStringValue: [p filename]];
      [self optionChanged: pathField];
    }
}

- (void) browseDevice: (id)sender
{
  NSOpenPanel *p = [NSOpenPanel openPanel];
  [p setCanChooseDirectories: NO];
  [p setAllowsMultipleSelection: NO];
  if ([p runModalForDirectory: @"/dev" file: nil types: nil] == NSOKButton)
    {
      [devField setStringValue: [p filename]];
      [self optionChanged: devField];
    }
}

- (void) setOptionsEnabled: (BOOL)en
{
  int i;
  NSControl *c[] = { memField, unitPopup, loopsField, infiniteCheck,
                     pathField, browseButton, physCheck, allButton, noneButton };
  for (i = 0; i < (int)(sizeof(c) / sizeof(c[0])); i++)
    [c[i] setEnabled: en];
  for (i = 1; i < testCount; i++)
    [testChecks[i] setEnabled: en];
  [startButton setEnabled: en];
  [stopButton setEnabled: !en];
  [self optionChanged: nil];
}

/* ------------------------------------------------------------------ */
/* Log                                                                 */

- (void) appendLog: (NSString *)s color: (NSColor *)color
{
  NSDictionary *attr = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    color ? color : [NSColor textColor], NSForegroundColorAttributeName, nil];
  NSAttributedString *as = [[[NSAttributedString alloc]
                              initWithString: s attributes: attr] autorelease];
  NSTextStorage *ts = [logView textStorage];
  [ts appendAttributedString: as];
  [logView scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) clearLog: (id)sender
{
  [[logView textStorage] setAttributedString:
    [[[NSAttributedString alloc] initWithString: @""] autorelease]];
}

- (void) saveLog: (id)sender
{
  NSSavePanel *p = [NSSavePanel savePanel];
  if ([p runModalForDirectory: NSHomeDirectory() file: @"memtester.log"]
      == NSOKButton)
    {
      if (![[[logView textStorage] string] writeToFile: [p filename]
                                            atomically: YES])
        NSRunAlertPanel(@"Save Log", @"Could not write %@.", @"OK", nil, nil,
                        [p filename]);
    }
}

/* ------------------------------------------------------------------ */
/* Results table                                                       */

- (void) resetStatus
{
  int i;
  BOOL all;
  unsigned long mask = [self testMask: &all];
  for (i = 0; i < MT_MAX_TESTS; i++)
    {
      passes[i] = fails[i] = 0;
      if (i >= testCount)
        status[i] = MTStatusNotSelected;
      else if (i == 0 || all || (mask & (1UL << (i - 1))))
        status[i] = MTStatusPending;
      else
        status[i] = MTStatusNotSelected;
    }
  [table reloadData];
}

- (void) newLoop
{
  int i;
  for (i = 0; i < testCount; i++)
    if (status[i] != MTStatusNotSelected)
      status[i] = MTStatusPending;
  weightDone = 0;
  currentTest = -1;
  currentFrac = 0;
  [table reloadData];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return testCount;
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *ident = [c identifier];
  if ([ident isEqual: @"Test"])
    return testNames[row];
  if ([ident isEqual: @"Status"])
    {
      switch (status[row])
        {
          case MTStatusNotSelected: return @"skipped";
          case MTStatusPending: return @"-";
          case MTStatusRunning: return @"running";
          case MTStatusFailing: return @"FAILING";
          case MTStatusOK: return @"ok";
          case MTStatusFailed: return @"FAILED";
        }
    }
  if ([ident isEqual: @"Passed"])
    return [NSString stringWithFormat: @"%d", passes[row]];
  return [NSString stringWithFormat: @"%d", fails[row]];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  if (![cell respondsToSelector: @selector(setTextColor:)])
    return;
  NSColor *col = [NSColor controlTextColor];
  if (fails[row] > 0 || status[row] == MTStatusFailed
      || status[row] == MTStatusFailing)
    col = [NSColor redColor];
  else if (status[row] == MTStatusRunning)
    col = [NSColor blueColor];
  else if (status[row] == MTStatusOK)
    col = [NSColor colorWithCalibratedRed: 0 green: 0.5 blue: 0 alpha: 1];
  else if (status[row] == MTStatusNotSelected)
    col = [NSColor grayColor];
  [cell setTextColor: col];
}

/* ------------------------------------------------------------------ */
/* Progress                                                            */

- (double) overallFraction
{
  double inLoop = 0;
  if (weightTotal > 0)
    {
      double w = weightDone;
      if (currentTest >= 0 && (status[currentTest] == MTStatusRunning
                               || status[currentTest] == MTStatusFailing))
        w += currentFrac * testWeight[currentTest];
      inLoop = w / weightTotal;
      if (inLoop > 1) inLoop = 1;
    }
  if (loopsWanted == 0)
    return inLoop;
  if (currentLoop == 0)
    return 0;
  {
    double f = ((currentLoop - 1) + inLoop) / (double)loopsWanted;
    return f > 1 ? 1 : f;
  }
}

- (void) updateProgress
{
  double f = [self overallFraction];
  [overallBar setDoubleValue: f * 100.0];

  if (currentLoop > 0 && task != nil)
    {
      if (loopsWanted)
        [loopLabel setStringValue:
          [NSString stringWithFormat: @"Loop %lu of %lu  -  %.1f%% overall",
                    currentLoop, loopsWanted, f * 100.0]];
      else
        [loopLabel setStringValue:
          [NSString stringWithFormat: @"Loop %lu (infinite)  -  %.1f%% of loop",
                    currentLoop, f * 100.0]];
    }

  if (currentTest >= 0 && (status[currentTest] == MTStatusRunning
                           || status[currentTest] == MTStatusFailing))
    {
      if (currentIndeterminate)
        {
          if (![testBar isIndeterminate])
            {
              [testBar setIndeterminate: YES];
              [testBar startAnimation: nil];
            }
        }
      else
        {
          if ([testBar isIndeterminate])
            {
              [testBar stopAnimation: nil];
              [testBar setIndeterminate: NO];
            }
          [testBar setDoubleValue: currentFrac * 100.0];
        }
    }
  else if ([testBar isIndeterminate])
    {
      [testBar stopAnimation: nil];
      [testBar setIndeterminate: NO];
    }

  if (failureLines > 0)
    {
      [errorLabel setTextColor: [NSColor redColor]];
      [errorLabel setStringValue:
        [NSString stringWithFormat: @"Errors: %lu", failureLines]];
    }
  else
    {
      [errorLabel setTextColor: [NSColor controlTextColor]];
      [errorLabel setStringValue: task ? @"Errors: 0" : @""];
    }
}

- (void) tick: (NSTimer *)t
{
  double el = -[startDate timeIntervalSinceNow];
  double f = [self overallFraction];
  NSString *s = [NSString stringWithFormat: @"Elapsed %@", fmtTime(el)];
  if (task != nil && !stopRequested && f > 0.005 && el > 2)
    {
      double rem = el / f - el;
      if (rem < 0) rem = 0;
      if (loopsWanted)
        s = [s stringByAppendingFormat: @"   Remaining ~%@", fmtTime(rem)];
      else
        s = [s stringByAppendingFormat: @"   Loop remaining ~%@",
               fmtTime(rem)];
    }
  [timeLabel setStringValue: s];
}

/* ------------------------------------------------------------------ */
/* Output parsing                                                      */

- (void) finishCurrent: (BOOL)ok
{
  int t = currentTest;
  if (t < 0)
    return;
  if (status[t] != MTStatusRunning && status[t] != MTStatusFailing)
    return;
  if (ok && status[t] == MTStatusRunning)
    {
      status[t] = MTStatusOK;
      passes[t]++;
    }
  else
    {
      status[t] = MTStatusFailed;
      fails[t]++;
    }
  weightDone += testWeight[t];
  currentFrac = 0;
  [testBar setDoubleValue: 100.0];
  [testLabel setStringValue: [NSString stringWithFormat: @"%@: %@",
    testNames[t], status[t] == MTStatusOK ? @"ok" : @"FAILED"]];
  [table reloadData];
}

- (void) startTest: (int)idx
{
  [self finishCurrent: NO];
  currentTest = idx;
  status[idx] = pendingFailure ? MTStatusFailing : MTStatusRunning;
  pendingFailure = NO;
  currentFrac = 0;
  currentIndeterminate = (testSteps[idx] == 0);
  [testBar setDoubleValue: 0];
  [testLabel setStringValue: testNames[idx]];
  [table reloadData];
}

/* Interpret the (backspace-processed) current stdout line. */
- (void) parseLine: (NSString *)line committed: (BOOL)committed
{
  int pos[MT_MAX_TESTS], idx[MT_MAX_TESTS], n = 0, i, j;

  if (committed)
    {
      unsigned long l = 0;
      if (sscanf([line UTF8String], "Loop %lu", &l) == 1)
        {
          currentLoop = l;
          pendingFailure = NO;
          [self newLoop];
          [self updateProgress];
          return;
        }
      if ([line hasPrefix: @"got  "])
        [infoLabel setStringValue:
          [@"memtester " stringByAppendingString: line]];
    }

  /* find all test headers on this line, in order */
  for (i = 0; i < testCount; i++)
    {
      NSRange r = [line rangeOfString: testHeaders[i]];
      if (r.location != NSNotFound)
        {
          for (j = n; j > 0 && pos[j - 1] > (int)r.location; j--)
            {
              pos[j] = pos[j - 1];
              idx[j] = idx[j - 1];
            }
          pos[j] = r.location;
          idx[j] = i;
          n++;
        }
    }
  if (n == 0)
    return;

  /* headers before the current test's one were handled on earlier passes */
  for (i = n - 1; i > 0 && idx[i] != currentTest; i--)
    ;
  for (; i < n; i++)
    if (idx[i] != currentTest)
      [self startTest: idx[i]];   /* earlier, unfinished test => failed */

  NSString *rest = [line substringFromIndex:
                           pos[n - 1] + [testHeaders[idx[n - 1]] length]];
  rest = [rest stringByTrimmingCharactersInSet:
                 [NSCharacterSet whitespaceCharacterSet]];
  int t = currentTest;
  if (status[t] != MTStatusRunning && status[t] != MTStatusFailing)
    return;

  if ([rest isEqual: @"ok"])
    {
      [self finishCurrent: YES];
    }
  else if (committed)
    {
      [self finishCurrent: NO];
    }
  else
    {
      unsigned int k;
      char what[16];
      if (sscanf([rest UTF8String], "%15s %u", what, &k) == 2
          && testSteps[t] > 0)
        {
          BOOL testing = (strcmp(what, "testing") == 0);
          currentFrac = (2.0 * k + (testing ? 1 : 0)) / (2.0 * testSteps[t]);
          currentIndeterminate = NO;
          [testLabel setStringValue:
            [NSString stringWithFormat: @"%@: %s pattern %u of %d",
                      testNames[t], testing ? "verifying" : "writing",
                      k + 1, testSteps[t]]];
        }
      else if (testSteps[t] == 0)
        {
          currentIndeterminate = YES;
          [testLabel setStringValue:
            [NSString stringWithFormat: @"%@: running...", testNames[t]]];
        }
    }
}

/* A FAILURE message (memtester writes these to stderr). */
- (void) commitFailure: (NSString *)line
{
  failureLines++;
  if (currentTest >= 0 && status[currentTest] == MTStatusRunning)
    {
      status[currentTest] = MTStatusFailing;
      [table reloadData];
    }
  else if (currentTest < 0 || status[currentTest] != MTStatusFailing)
    {
      /* tests without progress output only flush their header after
       * they finish, so the failure belongs to the next header */
      pendingFailure = YES;
    }
  [self appendLog: [line stringByAppendingString: @"\n"]
            color: [NSColor redColor]];
}

static BOOL isDiagnostic(NSString *s)
{
  static const char *pfx[] = { "Continuing with unlocked", "failed", "error",
    "can not", "need memory", "This system", "bytes ", "loop suffix",
    "Usage:", "insufficient", "over system", "too many", "A POSIX", NULL };
  int i;
  for (i = 0; pfx[i]; i++)
    if ([s hasPrefix: [NSString stringWithUTF8String: pfx[i]]])
      return YES;
  return NO;
}

/* stdout and stderr share one pipe so their order is preserved.  Lines are
 * run through a minimal terminal emulation (backspace handling). */
- (void) feed: (NSData *)data
{
  const unsigned char *p = [data bytes];
  NSUInteger len = [data length], i;

  for (i = 0; i < len; i++)
    {
      unsigned char ch = p[i];
      if (ch == '\b')
        {
          if (outLen > 0) outLen--;
        }
      else if (ch == '\n' || outLen >= (int)sizeof(outLine) - 1)
        {
          NSString *s = [[[NSString alloc] initWithBytes: outLine length: outLen
                                   encoding: NSISOLatin1StringEncoding]
                          autorelease];
          NSRange fr = [s rangeOfString: @"FAILURE"];
          outLen = 0;
          if (fr.location != NSNotFound)
            {
              /* progress text + stderr message on one line: keep the
               * progress part as the current line, as memtester expects */
              NSString *prefix = [s substringToIndex: fr.location];
              if ([prefix length])
                [self parseLine: prefix committed: NO];
              [self commitFailure: [s substringFromIndex: fr.location]];
              outLen = fr.location;
              continue;
            }
          if ([s hasSuffix: @"reducing..."])
            {
              /* memtester shrinks one page at a time; don't flood */
              if (++reduceCount == 1)
                [self appendLog: [s stringByAppendingString: @"\n"]
                          color: nil];
              else if (reduceCount % 256 == 0)
                [infoLabel setStringValue: [NSString stringWithFormat:
                  @"reducing allocation... %@", s]];
              continue;
            }
          if (reduceCount > 1)
            [self appendLog: [NSString stringWithFormat:
              @"  ... (allocation reduced %lu more times)\n",
              reduceCount - 1] color: [NSColor darkGrayColor]];
          reduceCount = 0;
          [self appendLog: [s stringByAppendingString: @"\n"]
                    color: isDiagnostic(s) ? [NSColor orangeColor] : nil];
          [self parseLine: s committed: YES];
        }
      else if (ch != '\r')
        outLine[outLen++] = ch;
    }
  if (outLen > 0)
    {
      NSString *s = [[[NSString alloc] initWithBytes: outLine length: outLen
                               encoding: NSISOLatin1StringEncoding]
                      autorelease];
      [self parseLine: s committed: NO];
    }
  [self updateProgress];
}

- (void) gotData: (NSNotification *)n
{
  NSFileHandle *fh = [n object];
  NSData *d = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  if (d == nil || [d length] == 0)
    {
      outEOF = YES;
      [[NSNotificationCenter defaultCenter]
        removeObserver: self name: NSFileHandleReadCompletionNotification
                object: fh];
      [self maybeFinish];
      return;
    }
  [self feed: d];
  [fh readInBackgroundAndNotify];
}

/* ------------------------------------------------------------------ */
/* Running                                                             */

- (void) start: (id)sender
{
  NSString *err = nil;
  NSArray *args = [self memtesterArgs: &err];
  NSString *path = [pathField stringValue];
  NSFileManager *fm = [NSFileManager defaultManager];

  if (args == nil)
    {
      NSRunAlertPanel(@"MemTester", @"%@", @"OK", nil, nil, err);
      return;
    }
  if (![fm isExecutableFileAtPath: path])
    {
      NSRunAlertPanel(@"MemTester", @"%@ is not an executable file.",
                      @"OK", nil, nil, path);
      return;
    }
  if ([physCheck state] == NSOnState
      && NSRunAlertPanel(@"Physical memory test",
           @"Testing a physical address range OVERWRITES that memory. If it "
           @"belongs to the system or another program, they will crash. "
           @"Continue?", @"Cancel", @"Continue", nil) != NSAlertAlternateReturn)
    return;

  NSString *mask = [self maskString];
  NSPipe *outPipe = [NSPipe pipe];
  task = [NSTask new];
    {
      NSMutableDictionary *env = [[[[NSProcessInfo processInfo] environment]
                                    mutableCopy] autorelease];
      if (mask != nil)
        [env setObject: mask forKey: @"MEMTESTER_TEST_MASK"];
      else
        [env removeObjectForKey: @"MEMTESTER_TEST_MASK"];
      [task setLaunchPath: path];
      [task setArguments: args];
      [task setEnvironment: env];
    }
  [task setStandardOutput: outPipe];
  [task setStandardError: outPipe];
  [task setStandardInput: [NSFileHandle fileHandleWithNullDevice]];

  outHandle = [[outPipe fileHandleForReading] retain];
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserver: self selector: @selector(gotData:)
             name: NSFileHandleReadCompletionNotification object: outHandle];
  [nc addObserver: self selector: @selector(taskEnded:)
             name: NSTaskDidTerminateNotification object: task];

  /* reset run state */
  outEOF = taskEnded = stopRequested = pendingFailure = NO;
  errEOF = YES;
  outLen = 0;
  currentLoop = 0;
  failureLines = 0;
  reduceCount = 0;
  if ([infiniteCheck state] == NSOnState)
    loopsWanted = 0;
  else
    sscanf([[loopsField stringValue] UTF8String], "%lu", &loopsWanted);
  [self resetStatus];
  [self newLoop];
  weightTotal = 0;
  {
    int i;
    for (i = 0; i < testCount; i++)
      if (status[i] != MTStatusNotSelected)
        weightTotal += testWeight[i];
  }
  [overallBar setDoubleValue: 0];
  [testBar setDoubleValue: 0];
  [testLabel setStringValue: @"Allocating memory..."];
  [loopLabel setStringValue: @"Starting..."];
  [infoLabel setStringValue: @""];

  [self appendLog: [NSString stringWithFormat: @"$ %@\n",
                             [commandField stringValue]]
            color: [NSColor blueColor]];
  NS_DURING
    {
      [task launch];
    }
  NS_HANDLER
    {
      [self appendLog: [NSString stringWithFormat: @"Launch failed: %@\n",
                                 [localException reason]]
                color: [NSColor redColor]];
      [nc removeObserver: self];
      [outHandle release]; outHandle = nil;
      [errHandle release]; errHandle = nil;
      [task release]; task = nil;
      [loopLabel setStringValue: @"Idle"];
      [testLabel setStringValue: @""];
      return;
    }
  NS_ENDHANDLER

  [outHandle readInBackgroundAndNotify];
  [startDate release];
  startDate = [[NSDate date] retain];
  timer = [[NSTimer scheduledTimerWithTimeInterval: 0.5 target: self
                                          selector: @selector(tick:)
                                          userInfo: nil repeats: YES] retain];
  [self setOptionsEnabled: NO];
  [self tick: nil];
  [self updateProgress];
}

- (void) stop: (id)sender
{
  if (task == nil || stopRequested)
    return;
  stopRequested = YES;
  [self appendLog: @"\n[Stopping...]\n" color: [NSColor orangeColor]];
  if ([task isRunning])
    [task terminate];
}

- (void) taskEnded: (NSNotification *)n
{
  taskEnded = YES;
  [self maybeFinish];
}

- (void) maybeFinish
{
  if (!(taskEnded && outEOF && errEOF) || task == nil)
    return;

  int st = [task terminationStatus];
  int reason = [task terminationReason];
  NSString *msg;
  NSColor *col = [NSColor redColor];

  if (outLen > 0)   /* flush partial line */
    {
      [self appendLog: [[[[NSString alloc] initWithBytes: outLine length: outLen
                                encoding: NSISOLatin1StringEncoding]
                          autorelease] stringByAppendingString: @"\n"]
                color: nil];
      outLen = 0;
    }
  if (currentTest >= 0 && status[currentTest] == MTStatusRunning)
    status[currentTest] = MTStatusPending;   /* interrupted */
  else if (currentTest >= 0 && status[currentTest] == MTStatusFailing)
    {
      status[currentTest] = MTStatusFailed;
      fails[currentTest]++;
    }

  if (stopRequested)
    msg = @"Stopped by user.";
  else if (reason == NSTaskTerminationReasonUncaughtSignal)
    msg = [NSString stringWithFormat: @"memtester was killed by signal %d "
                    @"(out of memory?).", st];
  else if (st == 0)
    {
      msg = @"PASSED - no errors found.";
      col = [NSColor colorWithCalibratedRed: 0 green: 0.5 blue: 0 alpha: 1];
    }
  else
    {
      NSMutableArray *p = [NSMutableArray array];
      if (st & 0x01) [p addObject: @"allocation/locking or invocation error"];
      if (st & 0x02) [p addObject: @"stuck address test failed"];
      if (st & 0x04) [p addObject: @"other test(s) failed"];
      if (st & ~0x07) [p addObject: [NSString stringWithFormat:
                                       @"unknown exit code %d", st]];
      msg = [NSString stringWithFormat: @"FAILED (exit %d): %@", st,
                      [p componentsJoinedByString: @", "]];
    }
  if (!stopRequested && reason == NSTaskTerminationReasonExit && st == 0)
    [overallBar setDoubleValue: 100];

  [self appendLog: [NSString stringWithFormat: @"\n== %@ ==\n\n", msg]
            color: col];
  [loopLabel setStringValue: msg];
  [testLabel setStringValue: @""];
  [testBar setDoubleValue: 0];

  [timer invalidate];
  [timer release]; timer = nil;
  [self tick: nil];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [outHandle release]; outHandle = nil;
  [errHandle release]; errHandle = nil;
  [task release]; task = nil;
  currentTest = -1;
  [self setOptionsEnabled: YES];
  [self updateProgress];
  [errorLabel setStringValue: failureLines
              ? [NSString stringWithFormat: @"Errors: %lu", failureLines]
              : @"Errors: 0"];
  [table reloadData];
}

@end
