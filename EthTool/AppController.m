/* AppController - main window of EthTool.app, a GNUstep front-end
   for ethtool(8). */
#import "AppController.h"
#import "EthToolRunner.h"
#import "TableSources.h"

/* Parameter groups on the "Parameters" tab. */
typedef struct {
  NSString *title;
  NSString *showFlag;
  NSString *setFlag;
  BOOL sectioned;      /* has "Pre-set maximums" / "Current" sections */
} ParamGroup;

static ParamGroup paramGroups[] = {
  { @"Ring buffers (-g / -G)",         @"-g", @"-G", YES },
  { @"Channels (-l / -L)",             @"-l", @"-L", YES },
  { @"Pause frames (-a / -A)",         @"-a", @"-A", NO  },
  { @"Interrupt coalescing (-c / -C)", @"-c", @"-C", NO  },
};
#define PARAM_GROUP_COUNT (sizeof(paramGroups) / sizeof(paramGroups[0]))

/* Tags of the diagnostic buttons. */
enum {
  DiagModuleEEPROM = 1, DiagRegDump, DiagEEPROM, DiagEEE, DiagFEC,
  DiagPrivFlags, DiagTimestamp
};

static NSString *KindWrite = @"write";
static NSString *KindConsole = @"console";

/* ------------------------------------------------------------------ */
/* Small view helpers                                                  */

static NSTextField *makeLabel(NSString *text, NSRect frame)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: frame] autorelease];
  [f setStringValue: text];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  /* GNUstep hides text that does not fit; never make labels too narrow */
  if ([[f cell] cellSize].width > frame.size.width)
    {
      frame.size.width = ceil([[f cell] cellSize].width);
      [f setFrame: frame];
    }
  return f;
}

static NSTextField *makeField(NSRect frame)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: frame] autorelease];
  [f setEditable: YES];
  [f setBezeled: YES];
  return f;
}

static NSButton *makeButton(NSString *title, NSRect frame, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: frame] autorelease];
  [b setTitle: title];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: a];
  return b;
}

static NSButton *makeCheck(NSString *title, NSRect frame, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: frame] autorelease];
  [b setTitle: title];
  [b setButtonType: NSSwitchButton];
  [b setTarget: target];
  [b setAction: a];
  return b;
}

static NSPopUpButton *makePopup(NSArray *items, NSRect frame)
{
  NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame: frame
                                                 pullsDown: NO]
                       autorelease];
  [p addItemsWithTitles: items];
  return p;
}

/* columns: array of arrays { identifier, title, width } */
static NSTableView *makeTable(NSView *parent, NSRect frame,
                              NSArray *columns, id source)
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: frame]
                       autorelease];
  NSTableView *tv;
  NSEnumerator *e = [columns objectEnumerator];
  NSArray *c;

  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

  tv = [[[NSTableView alloc] initWithFrame:
          NSMakeRect(0, 0, [sv contentSize].width,
                     [sv contentSize].height)] autorelease];
  while ((c = [e nextObject]) != nil)
    {
      NSTableColumn *col = [[[NSTableColumn alloc]
                              initWithIdentifier: [c objectAtIndex: 0]]
                             autorelease];
      [[col headerCell] setStringValue: [c objectAtIndex: 1]];
      [col setWidth: [[c objectAtIndex: 2] floatValue]];
      [col setMinWidth: 30];
      [col setResizable: YES];
      [col setEditable: [[c objectAtIndex: 0] isEqual: @"edit"]];
      [tv addTableColumn: col];
    }
  [tv setDataSource: source];
  [tv setDelegate: source];
  [tv setAllowsColumnReordering: NO];
  [tv setAllowsMultipleSelection: YES];
  [tv setAutoresizesAllColumnsToFit: YES];
  [sv setDocumentView: tv];
  [parent addSubview: sv];
  return tv;
}

static NSArray *col(NSString *ident, NSString *title, float width)
{
  return [NSArray arrayWithObjects: ident, title,
                  [NSNumber numberWithFloat: width], nil];
}

static NSString *readSysfs(NSString *iface, NSString *attr)
{
  NSString *p = [NSString stringWithFormat: @"/sys/class/net/%@/%@",
                          iface, attr];
  NSString *s = [NSString stringWithContentsOfFile: p];
  return [s stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/* ------------------------------------------------------------------ */
@implementation AppController

- (id) init
{
  if ((self = [super init]) != nil)
    {
      settingsSource = [KVSource new];
      infoSource = [KVSource new];
      paramSource = [KVSource new];
      featureSource = [FeatureSource new];
      [featureSource setController: self];
      statsSource = [StatsSource new];
    }
  return self;
}

- (void) dealloc
{
  [statsTimer invalidate];
  [statsTimer release];
  [settingsSource release];
  [infoSource release];
  [paramSource release];
  [featureSource release];
  [statsSource release];
  [allFeatures release];
  [window release];
  [super dealloc];
}

/* ----------------------------- menus ------------------------------ */

- (void) buildMenu
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"EthTool"] autorelease];
  NSMenu *m;
  NSMenuItem *item;

  [main addItemWithTitle: @"Info..."
                  action: @selector(orderFrontStandardInfoPanel:)
           keyEquivalent: @""];

  item = [main addItemWithTitle: @"Interface" action: NULL
                  keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"Interface"] autorelease];
  [[m addItemWithTitle: @"Refresh" action: @selector(refresh:)
         keyEquivalent: @"r"] setTarget: self];
  [[m addItemWithTitle: @"Save Report..." action: @selector(saveReport:)
         keyEquivalent: @"s"] setTarget: self];
  [main setSubmenu: m forItem: item];

  item = [main addItemWithTitle: @"Edit" action: NULL keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"Edit"] autorelease];
  [m addItemWithTitle: @"Cut" action: @selector(cut:) keyEquivalent: @"x"];
  [m addItemWithTitle: @"Copy" action: @selector(copy:) keyEquivalent: @"c"];
  [m addItemWithTitle: @"Paste" action: @selector(paste:)
        keyEquivalent: @"v"];
  [m addItemWithTitle: @"Select All" action: @selector(selectAll:)
        keyEquivalent: @"a"];
  [main setSubmenu: m forItem: item];

  item = [main addItemWithTitle: @"Windows" action: NULL keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"Windows"] autorelease];
  [m addItemWithTitle: @"Arrange In Front"
               action: @selector(arrangeInFront:) keyEquivalent: @""];
  [m addItemWithTitle: @"Miniaturize Window"
               action: @selector(performMiniaturize:) keyEquivalent: @"m"];
  [m addItemWithTitle: @"Close Window"
               action: @selector(performClose:) keyEquivalent: @"w"];
  [main setSubmenu: m forItem: item];
  [NSApp setWindowsMenu: m];

  [main addItemWithTitle: @"Hide" action: @selector(hide:)
           keyEquivalent: @"h"];
  [main addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: main];
}

/* ------------------------------ tabs ------------------------------ */

- (NSView *) addTab: (NSString *)label
{
  NSTabViewItem *item = [[[NSTabViewItem alloc] initWithIdentifier: label]
                          autorelease];
  NSRect r = [tabView contentRect];
  NSView *v = [[[NSView alloc] initWithFrame:
                 NSMakeRect(0, 0, NSWidth(r), NSHeight(r))] autorelease];
  [v setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [item setLabel: label];
  [item setView: v];
  [tabView addTabViewItem: item];
  return v;
}

- (void) buildSettingsTab: (NSView *)v
{
  float w = NSWidth([v frame]), h = NSHeight([v frame]);
  NSBox *box;
  NSView *c;
  NSString *unchanged = @"(unchanged)";

  settingsTable = makeTable(v, NSMakeRect(8, 128, w - 16, h - 136),
    [NSArray arrayWithObjects: col(@"key", @"Setting", 230),
             col(@"value", @"Value", 500), nil], settingsSource);

  box = [[[NSBox alloc] initWithFrame: NSMakeRect(8, 4, w - 16, 118)]
          autorelease];
  [box setTitle: @"Change link settings (ethtool -s, requires root)"];
  [box setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [v addSubview: box];
  c = [box contentView];

  [c addSubview: makeLabel(@"Auto-negotiation:", NSMakeRect(4, 50, 120, 22))];
  autonegPopup = makePopup([NSArray arrayWithObjects: unchanged,
                                    @"on", @"off", nil],
                           NSMakeRect(124, 48, 120, 26));
  [c addSubview: autonegPopup];

  [c addSubview: makeLabel(@"Speed:", NSMakeRect(260, 50, 50, 22))];
  speedPopup = makePopup([NSArray arrayWithObject: unchanged],
                         NSMakeRect(310, 48, 130, 26));
  [c addSubview: speedPopup];

  [c addSubview: makeLabel(@"Duplex:", NSMakeRect(456, 50, 56, 22))];
  duplexPopup = makePopup([NSArray arrayWithObjects: unchanged,
                                   @"full", @"half", nil],
                          NSMakeRect(512, 48, 120, 26));
  [c addSubview: duplexPopup];

  [c addSubview: makeLabel(@"Wake-on-LAN:", NSMakeRect(4, 12, 120, 22))];
  wolField = makeField(NSMakeRect(124, 12, 120, 22));
  [[wolField cell] setPlaceholderString: @"e.g. g, d, pumbg"];
  [c addSubview: wolField];

  [c addSubview: makeLabel(@"Msg level:", NSMakeRect(260, 12, 70, 22))];
  msglvlField = makeField(NSMakeRect(330, 12, 110, 22));
  [[msglvlField cell] setPlaceholderString: @"e.g. 0x7"];
  [c addSubview: msglvlField];

  {
    NSButton *b = makeButton(@"Restart Autoneg",
                             NSMakeRect(NSWidth([c frame]) - 250, 10, 130, 28),
                             self, @selector(restartAutoneg:));
    [b setAutoresizingMask: NSViewMinXMargin];
    [c addSubview: b];
    b = makeButton(@"Apply", NSMakeRect(NSWidth([c frame]) - 112, 10, 106, 28),
                   self, @selector(applyLinkSettings:));
    [b setAutoresizingMask: NSViewMinXMargin];
    [c addSubview: b];
  }
}

- (void) buildInfoTab: (NSView *)v
{
  float w = NSWidth([v frame]), h = NSHeight([v frame]);
  infoTable = makeTable(v, NSMakeRect(8, 8, w - 16, h - 16),
    [NSArray arrayWithObjects: col(@"section", @"Group", 140),
             col(@"key", @"Property", 230),
             col(@"value", @"Value", 400), nil], infoSource);
}

- (void) buildFeaturesTab: (NSView *)v
{
  float w = NSWidth([v frame]), h = NSHeight([v frame]);
  NSButtonCell *check = [[[NSButtonCell alloc] init] autorelease];
  NSTableColumn *onCol;
  NSTextField *hint;

  {
    NSTextField *l = makeLabel(@"Filter:", NSMakeRect(8, h - 32, 52, 22));
    [l setAutoresizingMask: NSViewMinYMargin];
    [v addSubview: l];
  }
  featuresFilter = makeField(NSMakeRect(62, h - 32, 200, 22));
  [featuresFilter setDelegate: self];
  [v addSubview: featuresFilter];
  hint = makeLabel(@"Click a checkbox to toggle an offload (ethtool -K, "
                   @"requires root). Grey rows are [fixed].",
                   NSMakeRect(274, h - 32, w - 282, 22));
  [hint setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [v addSubview: hint];
  [featuresFilter setAutoresizingMask: NSViewMinYMargin];

  featuresTable = makeTable(v, NSMakeRect(8, 8, w - 16, h - 46),
    [NSArray arrayWithObjects: col(@"on", @"On", 40),
             col(@"name", @"Feature", 360),
             col(@"flags", @"Notes", 300), nil], featureSource);
  onCol = [featuresTable tableColumnWithIdentifier: @"on"];
  [check setButtonType: NSSwitchButton];
  [check setTitle: @""];
  [onCol setDataCell: check];
  [onCol setEditable: YES];
  [onCol setResizable: NO];
  [onCol setMinWidth: 36];
  [onCol setMaxWidth: 36];
  [onCol setWidth: 36];
  {
    float avail = [[featuresTable enclosingScrollView] contentSize].width - 36;
    [[featuresTable tableColumnWithIdentifier: @"name"]
      setWidth: floor(avail * 0.55)];
    [[featuresTable tableColumnWithIdentifier: @"flags"]
      setWidth: avail - floor(avail * 0.55) - 8];
  }
}

- (void) buildParamsTab: (NSView *)v
{
  float w = NSWidth([v frame]), h = NSHeight([v frame]);
  NSMutableArray *titles = [NSMutableArray array];
  NSButton *b;
  unsigned i;

  for (i = 0; i < PARAM_GROUP_COUNT; i++)
    [titles addObject: paramGroups[i].title];
  paramGroupPopup = makePopup(titles, NSMakeRect(8, h - 36, 260, 26));
  [paramGroupPopup setTarget: self];
  [paramGroupPopup setAction: @selector(paramGroupChanged:)];
  [paramGroupPopup setAutoresizingMask: NSViewMinYMargin];
  [v addSubview: paramGroupPopup];

  paramHint = makeLabel(@"Double-click \"New value\" to edit, then Apply.",
                        NSMakeRect(278, h - 32, w - 520, 22));
  [paramHint setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [v addSubview: paramHint];

  b = makeButton(@"Revert", NSMakeRect(w - 230, h - 36, 106, 28),
                 self, @selector(revertParams:));
  [b setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [v addSubview: b];
  b = makeButton(@"Apply", NSMakeRect(w - 116, h - 36, 106, 28),
                 self, @selector(applyParams:));
  [b setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [v addSubview: b];

  paramTable = makeTable(v, NSMakeRect(8, 8, w - 16, h - 50),
    [NSArray arrayWithObjects: col(@"section", @"Section", 180),
             col(@"key", @"Parameter", 220),
             col(@"value", @"Current", 160),
             col(@"edit", @"New value", 160), nil], paramSource);
}

- (void) buildStatsTab: (NSView *)v
{
  float w = NSWidth([v frame]), h = NSHeight([v frame]);

  {
    NSTextField *l = makeLabel(@"Filter:", NSMakeRect(8, h - 32, 52, 22));
    [l setAutoresizingMask: NSViewMinYMargin];
    [v addSubview: l];
  }
  statsFilter = makeField(NSMakeRect(62, h - 32, 180, 22));
  [statsFilter setDelegate: self];
  [statsFilter setAutoresizingMask: NSViewMinYMargin];
  [v addSubview: statsFilter];

  hideZeroCheck = makeCheck(@"Hide zero", NSMakeRect(246, h - 32, 100, 22),
                            self, @selector(statsOptionsChanged:));
  [hideZeroCheck setAutoresizingMask: NSViewMinYMargin];
  [v addSubview: hideZeroCheck];
  autoRefreshCheck = makeCheck(@"Auto-refresh (1 s)",
                               NSMakeRect(350, h - 32, 150, 22),
                               self, @selector(statsOptionsChanged:));
  [autoRefreshCheck setAutoresizingMask: NSViewMinYMargin];
  [v addSubview: autoRefreshCheck];

  statsCount = makeLabel(@"", NSMakeRect(w - 210, h - 32, 200, 22));
  [statsCount setAlignment: NSRightTextAlignment];
  [statsCount setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [v addSubview: statsCount];

  statsTable = makeTable(v, NSMakeRect(8, 8, w - 16, h - 46),
    [NSArray arrayWithObjects: col(@"key", @"Counter", 360),
             col(@"value", @"Value", 200),
             col(@"rate", @"Change / s", 160), nil], statsSource);
  [[[statsTable tableColumnWithIdentifier: @"value"] dataCell]
    setAlignment: NSRightTextAlignment];
  [[[statsTable tableColumnWithIdentifier: @"rate"] dataCell]
    setAlignment: NSRightTextAlignment];
}

- (void) buildDiagnosticsTab: (NSView *)v
{
  float w = NSWidth([v frame]), h = NSHeight([v frame]);
  float y = h - 36, x;
  NSScrollView *sv;
  NSButton *b;
  NSArray *diag;
  unsigned i;

  [v addSubview: makeLabel(@"Blink port LED for", NSMakeRect(8, y + 2, 130, 22))];
  blinkSecondsField = makeField(NSMakeRect(138, y + 2, 40, 22));
  [blinkSecondsField setStringValue: @"5"];
  [v addSubview: blinkSecondsField];
  [v addSubview: makeLabel(@"s", NSMakeRect(182, y + 2, 14, 22))];
  [v addSubview: makeButton(@"Identify", NSMakeRect(198, y, 90, 28),
                            self, @selector(identify:))];

  [v addSubview: makeLabel(@"Self-test:", NSMakeRect(320, y + 2, 64, 22))];
  testModePopup = makePopup([NSArray arrayWithObjects: @"offline",
                                     @"online", @"external_lb", nil],
                            NSMakeRect(384, y, 120, 26));
  [v addSubview: testModePopup];
  [v addSubview: makeButton(@"Run Test", NSMakeRect(510, y, 100, 28),
                            self, @selector(selfTest:))];

  y -= 34;
  diag = [NSArray arrayWithObjects: @"Module EEPROM", @"Register Dump",
                  @"EEPROM Dump", @"EEE", @"FEC", @"Private Flags",
                  @"Timestamping", nil];
  for (i = 0, x = 8; i < [diag count]; i++)
    {
      b = makeButton([diag objectAtIndex: i], NSMakeRect(x, y, 114, 28),
                     self, @selector(diagnosticButton:));
      [b setTag: i + 1];
      [v addSubview: b];
      x += 117;
    }

  y -= 34;
  [v addSubview: makeLabel(@"ethtool", NSMakeRect(8, y + 2, 52, 22))];
  customField = makeField(NSMakeRect(60, y + 2, w - 340, 22));
  [[customField cell] setPlaceholderString:
     @"arguments, e.g. --show-eee eth0  (%i = selected interface)"];
  [customField setTarget: self];
  [customField setAction: @selector(runCustom:)];
  [customField setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: customField];
  asRootCheck = makeCheck(@"as root", NSMakeRect(w - 272, y + 2, 76, 22),
                          nil, NULL);
  [asRootCheck setAutoresizingMask: NSViewMinXMargin];
  [v addSubview: asRootCheck];
  b = makeButton(@"Run", NSMakeRect(w - 192, y, 88, 28),
                 self, @selector(runCustom:));
  [b setAutoresizingMask: NSViewMinXMargin];
  [v addSubview: b];
  b = makeButton(@"Clear", NSMakeRect(w - 98, y, 88, 28),
                 self, @selector(clearConsole:));
  [b setAutoresizingMask: NSViewMinXMargin];
  [v addSubview: b];

  /* keep the control rows pinned to the top */
  {
    NSEnumerator *e = [[v subviews] objectEnumerator];
    NSView *sub;
    while ((sub = [e nextObject]) != nil)
      [sub setAutoresizingMask: [sub autoresizingMask] | NSViewMinYMargin];
  }

  sv = [[[NSScrollView alloc] initWithFrame:
          NSMakeRect(8, 8, w - 16, y - 14)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  console = [[[NSTextView alloc] initWithFrame:
               NSMakeRect(0, 0, [sv contentSize].width,
                          [sv contentSize].height)] autorelease];
  [console setEditable: NO];
  [console setRichText: NO];
  [console setFont: [NSFont userFixedPitchFontOfSize: 0]];
  [console setHorizontallyResizable: NO];
  [console setVerticallyResizable: YES];
  [console setAutoresizingMask: NSViewWidthSizable];
  [[console textContainer] setWidthTracksTextView: YES];
  [sv setDocumentView: console];
  [v addSubview: sv];
}

- (void) buildWindow
{
  float W = 880, H = 620;
  NSView *cv;
  NSButton *b;

  window = [[NSWindow alloc]
             initWithContentRect: NSMakeRect(100, 100, W, H)
                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                  | NSMiniaturizableWindowMask
                                  | NSResizableWindowMask
                         backing: NSBackingStoreBuffered
                           defer: NO];
  [window setTitle: @"EthTool"];
  [window setMinSize: NSMakeSize(760, 480)];
  [window setDelegate: self];
  cv = [window contentView];

  {
    NSTextField *l = makeLabel(@"Interface:", NSMakeRect(10, H - 34, 80, 22));
    [l setAutoresizingMask: NSViewMinYMargin];
    [cv addSubview: l];
  }
  ifacePopup = makePopup([NSArray array], NSMakeRect(92, H - 37, 160, 26));
  [ifacePopup setTarget: self];
  [ifacePopup setAction: @selector(interfaceChanged:)];
  [ifacePopup setAutoresizingMask: NSViewMinYMargin];
  [cv addSubview: ifacePopup];

  b = makeButton(@"Refresh", NSMakeRect(258, H - 38, 86, 28),
                 self, @selector(refresh:));
  [b setAutoresizingMask: NSViewMinYMargin];
  [cv addSubview: b];

  statusField = makeLabel(@"", NSMakeRect(354, H - 34, W - 394, 22));
  [statusField setAutoresizingMask: NSViewNotSizable]; /* see windowDidResize: */
  [cv addSubview: statusField];

  spinner = [[[NSProgressIndicator alloc]
               initWithFrame: NSMakeRect(W - 34, H - 34, 20, 20)]
              autorelease];
  [spinner setIndeterminate: YES];
  [spinner setStyle: NSProgressIndicatorSpinningStyle];
  [spinner setDisplayedWhenStopped: NO];
  [spinner setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [cv addSubview: spinner];

  tabView = [[[NSTabView alloc] initWithFrame:
               NSMakeRect(6, 6, W - 12, H - 50)] autorelease];
  [tabView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [tabView setDelegate: self];
  [cv addSubview: tabView];

  [self buildSettingsTab: [self addTab: @"Link"]];
  [self buildInfoTab: [self addTab: @"Driver"]];
  [self buildFeaturesTab: [self addTab: @"Features"]];
  [self buildParamsTab: [self addTab: @"Parameters"]];
  [self buildStatsTab: [self addTab: @"Statistics"]];
  [self buildDiagnosticsTab: [self addTab: @"Diagnostics"]];

  [window setFrameAutosaveName: @"EthToolMainWindow"];
}

/* --------------------------- lifecycle ---------------------------- */

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenu];
}

- (void) reloadInterfaceList
{
  NSArray *names = [[[NSFileManager defaultManager]
                      directoryContentsAtPath: @"/sys/class/net"]
                     sortedArrayUsingSelector: @selector(compare:)];
  NSString *current = [ifacePopup titleOfSelectedItem];
  NSString *saved = [[NSUserDefaults standardUserDefaults]
                      stringForKey: @"LastInterface"];
  NSEnumerator *e = [names objectEnumerator];
  NSString *name, *pick = nil;

  [ifacePopup removeAllItems];
  while ((name = [e nextObject]) != nil)
    if (![name isEqualToString: @"lo"] && ![name hasPrefix: @"bonding_"])
      [ifacePopup addItemWithTitle: name];

  if (current && [ifacePopup indexOfItemWithTitle: current] >= 0)
    pick = current;
  else if (saved && [ifacePopup indexOfItemWithTitle: saved] >= 0)
    pick = saved;
  else
    {
      /* prefer a physical (device-backed) interface */
      e = [[ifacePopup itemTitles] objectEnumerator];
      while ((name = [e nextObject]) != nil && pick == nil)
        if ([[NSFileManager defaultManager] fileExistsAtPath:
               [NSString stringWithFormat: @"/sys/class/net/%@/device",
                         name]])
          pick = name;
    }
  if (pick)
    [ifacePopup selectItemWithTitle: pick];
}

/* While the window is being mapped the window manager may briefly report
   a size far below minSize.  Autoresizing then drives the status label to
   a negative width; NSView clamps it to 0 and the lost width never comes
   back.  Lay the label out from the content size instead of relying on
   incremental autoresizing. */
- (void) windowDidResize: (NSNotification *)n
{
  NSRect b = [[window contentView] bounds];
  [statusField setFrame: NSMakeRect(354, NSHeight(b) - 34,
                                    MAX(0, NSWidth(b) - 394), 22)];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  [self buildWindow];
  [self reloadInterfaceList];
  [window makeKeyAndOrderFront: self];
  if (![[NSFileManager defaultManager]
         isExecutableFileAtPath: [EthToolRunner ethtoolPath]])
    NSRunAlertPanel(@"ethtool not found",
                    @"EthTool needs the ethtool(8) command. Please install "
                    @"the 'ethtool' package.", @"OK", nil, nil);
  [self refresh: nil];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}

/* ---------------------------- helpers ----------------------------- */

- (NSString *) iface
{
  return [ifacePopup titleOfSelectedItem];
}

- (void) beginBusy
{
  if (busyCount++ == 0)
    [spinner startAnimation: self];
}

- (void) endBusy
{
  if (busyCount > 0 && --busyCount == 0)
    [spinner stopAnimation: self];
}

- (void) appendConsole: (NSString *)text
{
  NSTextStorage *ts = [console textStorage];
  NSAttributedString *as = [[[NSAttributedString alloc]
    initWithString: text
        attributes: [NSDictionary dictionaryWithObject:
                       [NSFont userFixedPitchFontOfSize: 0]
                                                forKey: NSFontAttributeName]]
    autorelease];
  [ts appendAttributedString: as];
  [console scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (NSString *) runQuiet: (NSArray *)args error: (NSString **)err
{
  int st = 0;
  NSString *e = nil;
  NSString *text = [EthToolRunner run: args status: &st stderr: &e];
  /* ethtool falls back to ioctl after a netlink EPERM; that message is
     noise for unprivileged users. */
  e = [[e componentsSeparatedByString: @"netlink error: Operation not permitted"]
        componentsJoinedByString: @""];
  e = [e stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if (err)
    *err = (st != 0 || [text length] == 0) ? e : nil;
  return text;
}

- (NSMutableArray *) rowsFor: (NSArray *)args section: (NSString *)section
{
  NSString *err = nil;
  NSString *text = [self runQuiet: args error: &err];
  NSMutableArray *rows = [EthToolRunner parseKeyValue: text];

  if (section != nil)
    {
      NSEnumerator *e = [rows objectEnumerator];
      NSMutableDictionary *d;
      while ((d = [e nextObject]) != nil)
        [d setObject: section forKey: @"section"];
    }
  if ([rows count] == 0)
    [rows addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
      (section ? section : @""), @"section",
      @"(unavailable)", @"key",
      ([err length] ? err : @"not supported by this device"), @"value",
      nil]];
  return rows;
}

- (void) privileged: (NSArray *)args
{
  NSString *iface = [self iface];
  if (iface == nil)
    return;
  [self beginBusy];
  [EthToolRunner runAsync: args privileged: YES target: self
                 selector: @selector(jobFinished:)
                  context: KindWrite];
}

- (void) console: (NSArray *)args privileged: (BOOL)priv
{
  [self beginBusy];
  [self appendConsole: [NSString stringWithFormat: @"%@ ethtool %@\n",
                                 priv ? @"#" : @"$",
                                 [args componentsJoinedByString: @" "]]];
  [EthToolRunner runAsync: args privileged: priv target: self
                 selector: @selector(jobFinished:)
                  context: KindConsole];
}

static NSString *helperFailure(int status)
{
  if (![EthToolRunner isRoot] && [EthToolRunner privilegeHelperPath])
    {
      if (status == 126)
        return @"Authentication was cancelled.";
      if (status == 127)
        return @"Not authorized (pkexec). Is a polkit authentication "
               @"agent running?";
    }
  return nil;
}

- (void) jobFinished: (NSDictionary *)result
{
  NSString *text = [result objectForKey: ETOutputKey];
  int status = [[result objectForKey: ETStatusKey] intValue];
  NSArray *args = [result objectForKey: ETArgsKey];
  NSString *why = helperFailure(status);

  [self endBusy];
  if ([[result objectForKey: ETContextKey] isEqual: KindConsole])
    {
      if ([text length])
        [self appendConsole: text];
      if (![text hasSuffix: @"\n"] && [text length])
        [self appendConsole: @"\n"];
      if (why)
        [self appendConsole: [why stringByAppendingString: @"\n"]];
      [self appendConsole: [NSString stringWithFormat:
                                       @"[exit status %d]\n\n", status]];
      return;
    }

  /* privileged change */
  [self appendConsole: [NSString stringWithFormat: @"# ethtool %@\n%@%@[exit status %d]\n\n",
                                 [args componentsJoinedByString: @" "],
                                 text, ([text hasSuffix: @"\n"] || ![text length]) ? @"" : @"\n",
                                 status]];
  if (status != 0)
    NSRunAlertPanel(@"ethtool failed",
                    @"ethtool %@\n\n%@",
                    @"OK", nil, nil,
                    [args componentsJoinedByString: @" "],
                    why ? why : ([text length] ? text
                                 : @"The command returned an error."));
  [self refresh: nil];
}

/* ---------------------------- refresh ----------------------------- */

- (void) refreshStatus
{
  NSString *iface = [self iface];
  NSString *driver, *link, *speed;
  NSMutableString *s;

  if (iface == nil)
    {
      [statusField setStringValue: @"No network interfaces found."];
      return;
    }
  link = [[NSFileManager defaultManager] pathContentOfSymbolicLinkAtPath:
            [NSString stringWithFormat: @"/sys/class/net/%@/device/driver",
                      iface]];
  driver = link ? [link lastPathComponent] : @"virtual";
  speed = readSysfs(iface, @"speed");
  s = [NSMutableString stringWithFormat: @"%@   MAC %@   MTU %@   driver %@",
                       [readSysfs(iface, @"operstate") uppercaseString],
                       readSysfs(iface, @"address"),
                       readSysfs(iface, @"mtu"), driver];
  if (speed && [speed intValue] > 0)
    [s appendFormat: @"   %@ Mb/s", speed];
  [statusField setStringValue: s];
  [window setTitle: [NSString stringWithFormat: @"EthTool - %@", iface]];
}

- (void) refreshSettings
{
  NSString *iface = [self iface];
  NSMutableArray *rows;
  NSMutableSet *speeds = [NSMutableSet set];
  NSEnumerator *e;
  NSDictionary *d;
  NSArray *sorted;
  NSNumber *n;

  if (iface == nil)
    return;
  rows = [self rowsFor: [NSArray arrayWithObject: iface] section: nil];
  [settingsSource setRows: rows];
  [settingsTable reloadData];

  /* build the speed list from supported link modes */
  e = [rows objectEnumerator];
  while ((d = [e nextObject]) != nil)
    if ([[d objectForKey: @"key"] isEqualToString: @"Supported link modes"])
      {
        NSEnumerator *te = [[[d objectForKey: @"value"]
                              componentsSeparatedByString: @" "]
                             objectEnumerator];
        NSString *tok;
        while ((tok = [te nextObject]) != nil)
          if ([tok intValue] > 0)
            [speeds addObject: [NSNumber numberWithInt: [tok intValue]]];
      }
  if ([speeds count] == 0)
    {
      int defaults[] = { 10, 100, 1000, 2500, 5000, 10000, 25000,
                         40000, 50000, 100000 };
      unsigned i;
      for (i = 0; i < sizeof(defaults) / sizeof(int); i++)
        [speeds addObject: [NSNumber numberWithInt: defaults[i]]];
    }
  sorted = [[speeds allObjects] sortedArrayUsingSelector: @selector(compare:)];
  [speedPopup removeAllItems];
  [speedPopup addItemWithTitle: @"(unchanged)"];
  e = [sorted objectEnumerator];
  while ((n = [e nextObject]) != nil)
    [speedPopup addItemWithTitle:
                  [NSString stringWithFormat: @"%d Mb/s", [n intValue]]];
  [autonegPopup selectItemAtIndex: 0];
  [duplexPopup selectItemAtIndex: 0];
  [wolField setStringValue: @""];
  [msglvlField setStringValue: @""];
}

- (void) refreshInfo
{
  NSString *iface = [self iface];
  NSMutableArray *rows = [NSMutableArray array];

  if (iface == nil)
    return;
  [rows addObjectsFromArray:
          [self rowsFor: [NSArray arrayWithObjects: @"-i", iface, nil]
                section: @"Driver"]];
  [rows addObjectsFromArray:
          [self rowsFor: [NSArray arrayWithObjects: @"-P", iface, nil]
                section: @"Hardware"]];
  [rows addObjectsFromArray:
          [self rowsFor: [NSArray arrayWithObjects: @"-T", iface, nil]
                section: @"Time stamping"]];
  [rows addObjectsFromArray:
          [self rowsFor: [NSArray arrayWithObjects: @"--show-eee", iface, nil]
                section: @"EEE"]];
  [infoSource setRows: rows];
  [infoTable reloadData];
}

- (void) applyFeatureFilter
{
  NSString *f = [featuresFilter stringValue];
  NSMutableArray *shown = [NSMutableArray array];
  NSEnumerator *e = [allFeatures objectEnumerator];
  NSDictionary *d;

  while ((d = [e nextObject]) != nil)
    if ([f length] == 0
        || [[d objectForKey: @"name"] rangeOfString: f
              options: NSCaseInsensitiveSearch].location != NSNotFound)
      [shown addObject: d];
  [featureSource setRows: shown];
  [featuresTable reloadData];
}

- (void) refreshFeatures
{
  NSString *iface = [self iface];
  if (iface == nil)
    return;
  {
    NSArray *args = [NSArray arrayWithObjects: @"-k", iface, nil];
    NSArray *features = [EthToolRunner parseFeatures:
                           [self runQuiet: args error: NULL]];
    ASSIGN(allFeatures, features);
  }
  [self applyFeatureFilter];
}

- (void) refreshParams
{
  NSString *iface = [self iface];
  ParamGroup *g;
  NSMutableArray *rows;
  NSEnumerator *e;
  NSMutableDictionary *d;
  int editable = 0;

  if (iface == nil)
    return;
  g = &paramGroups[[paramGroupPopup indexOfSelectedItem]];
  rows = [self rowsFor: [NSArray arrayWithObjects: g->showFlag, iface, nil]
               section: nil];
  e = [rows objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      NSString *key = [d objectForKey: @"key"];
      NSString *val = [d objectForKey: @"value"];
      BOOL ok = ![val isEqualToString: @"n/a"]
        && ![key hasPrefix: @"("]
        && [key rangeOfString: @"negotiated"].location == NSNotFound;
      if (g->sectioned)
        ok = ok && [[d objectForKey: @"section"]
                     isEqualToString: @"Current hardware settings"];
      if (ok)
        {
          editable++;
          [d setObject: [NSNumber numberWithBool: YES] forKey: @"editable"];
          [d setObject: [EthToolRunner parameterNameForLabel: key]
                forKey: @"param"];
        }
    }
  [paramSource setRows: rows];
  [paramTable reloadData];
  [paramHint setStringValue: editable
               ? @"Double-click \"New value\" to edit, then Apply (requires root)."
               : @"No adjustable parameters reported by this device."];
}

- (void) refreshStats
{
  NSString *iface = [self iface];
  NSString *err = nil;
  NSString *text;

  if (iface == nil)
    return;
  text = [self runQuiet: [NSArray arrayWithObjects: @"-S", iface, nil]
                 error: &err];
  [statsSource update: [EthToolRunner parseKeyValue: text]];
  [statsTable reloadData];
  if ([statsSource totalCount] == 0)
    [statsCount setStringValue: @"No statistics available"];
  else
    [statsCount setStringValue:
                  [NSString stringWithFormat: @"%lu of %lu counters",
                            (unsigned long)[statsTable numberOfRows],
                            (unsigned long)[statsSource totalCount]]];
}

- (void) refresh: (id)sender
{
  if (sender != nil)
    [self reloadInterfaceList];
  [self refreshStatus];
  [self refreshSettings];
  [self refreshInfo];
  [self refreshFeatures];
  [self refreshParams];
  [self refreshStats];
}

- (void) interfaceChanged: (id)sender
{
  [[NSUserDefaults standardUserDefaults] setObject: [self iface]
                                            forKey: @"LastInterface"];
  [statsSource reset];
  [self refresh: nil];
}

/* ----------------------------- actions ---------------------------- */

- (void) applyLinkSettings: (id)sender
{
  NSString *iface = [self iface];
  NSMutableArray *args;
  NSString *wol, *msg;

  if (iface == nil)
    return;
  args = [NSMutableArray arrayWithObjects: @"-s", iface, nil];
  if ([autonegPopup indexOfSelectedItem] > 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"autoneg",
                                        [autonegPopup titleOfSelectedItem],
                                        nil]];
  if ([speedPopup indexOfSelectedItem] > 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"speed",
      [NSString stringWithFormat: @"%d",
                [[speedPopup titleOfSelectedItem] intValue]], nil]];
  if ([duplexPopup indexOfSelectedItem] > 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"duplex",
                                        [duplexPopup titleOfSelectedItem],
                                        nil]];
  wol = [[wolField stringValue] stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceCharacterSet]];
  if ([wol length])
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"wol", wol, nil]];
  msg = [[msglvlField stringValue] stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceCharacterSet]];
  if ([msg length])
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"msglvl", msg, nil]];

  if ([args count] == 2)
    {
      NSRunAlertPanel(@"Nothing to change",
                      @"Choose at least one setting to change first.",
                      @"OK", nil, nil);
      return;
    }
  if ([autonegPopup indexOfSelectedItem] == 2
      && [speedPopup indexOfSelectedItem] == 0)
    {
      if (NSRunAlertPanel(@"Disable auto-negotiation?",
                          @"Turning auto-negotiation off without forcing a "
                          @"speed and duplex may drop the link.",
                          @"Continue", @"Cancel", nil) != NSAlertDefaultReturn)
        return;
    }
  [self privileged: args];
}

- (void) restartAutoneg: (id)sender
{
  if ([self iface])
    [self privileged: [NSArray arrayWithObjects: @"-r", [self iface], nil]];
}

- (void) featureSource: (FeatureSource *)src
            setFeature: (NSString *)name
                    on: (BOOL)on
{
  [self privileged: [NSArray arrayWithObjects: @"-K", [self iface], name,
                             on ? @"on" : @"off", nil]];
}

- (void) paramGroupChanged: (id)sender
{
  [self refreshParams];
}

- (void) applyParams: (id)sender
{
  ParamGroup *g = &paramGroups[[paramGroupPopup indexOfSelectedItem]];
  NSMutableArray *args;
  NSEnumerator *e = [[paramSource rows] objectEnumerator];
  NSDictionary *d;

  if ([self iface] == nil)
    return;
  [paramTable abortEditing];
  args = [NSMutableArray arrayWithObjects: g->setFlag, [self iface], nil];
  while ((d = [e nextObject]) != nil)
    if ([d objectForKey: @"edit"])
      {
        [args addObject: [d objectForKey: @"param"]];
        [args addObject: [d objectForKey: @"edit"]];
      }
  if ([args count] == 2)
    {
      NSRunAlertPanel(@"Nothing to change",
                      @"Edit a value in the \"New value\" column first.",
                      @"OK", nil, nil);
      return;
    }
  [self privileged: args];
}

- (void) revertParams: (id)sender
{
  [self refreshParams];
}

- (void) statsTick: (NSTimer *)t
{
  [self refreshStats];
}

- (void) statsOptionsChanged: (id)sender
{
  [statsSource setHideZero: [hideZeroCheck state] == NSOnState];
  if ([autoRefreshCheck state] == NSOnState && statsTimer == nil)
    {
      statsTimer = [[NSTimer scheduledTimerWithTimeInterval: 1.0
                                                     target: self
                                                   selector: @selector(statsTick:)
                                                   userInfo: nil
                                                    repeats: YES] retain];
    }
  else if ([autoRefreshCheck state] != NSOnState && statsTimer != nil)
    {
      [statsTimer invalidate];
      DESTROY(statsTimer);
    }
  [self refreshStats];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  if ([n object] == statsFilter)
    {
      [statsSource setFilter: [statsFilter stringValue]];
      [self refreshStats];
    }
  else if ([n object] == featuresFilter)
    [self applyFeatureFilter];
}

- (void) identify: (id)sender
{
  int secs = [blinkSecondsField intValue];
  if ([self iface] == nil)
    return;
  if (secs <= 0 || secs > 300)
    secs = 5;
  [blinkSecondsField setIntValue: secs];
  [self console: [NSArray arrayWithObjects: @"-p", [self iface],
                          [NSString stringWithFormat: @"%d", secs], nil]
     privileged: YES];
}

- (void) selfTest: (id)sender
{
  NSString *mode = [testModePopup titleOfSelectedItem];
  if ([self iface] == nil)
    return;
  if ([mode isEqualToString: @"offline"]
      && NSRunAlertPanel(@"Run offline self-test?",
                         @"An offline test interrupts normal operation of "
                         @"%@ while it runs.", @"Run", @"Cancel", nil,
                         [self iface]) != NSAlertDefaultReturn)
    return;
  [self console: [NSArray arrayWithObjects: @"-t", [self iface], mode, nil]
     privileged: YES];
}

- (void) diagnosticButton: (id)sender
{
  NSString *iface = [self iface];
  NSString *flag = nil;
  BOOL root = [asRootCheck state] == NSOnState;

  if (iface == nil)
    return;
  switch ([sender tag])
    {
      case DiagModuleEEPROM: flag = @"-m"; root = YES; break;
      case DiagRegDump:      flag = @"-d"; root = YES; break;
      case DiagEEPROM:       flag = @"-e"; root = YES; break;
      case DiagEEE:          flag = @"--show-eee"; break;
      case DiagFEC:          flag = @"--show-fec"; break;
      case DiagPrivFlags:    flag = @"--show-priv-flags"; break;
      case DiagTimestamp:    flag = @"-T"; break;
      default: return;
    }
  [self console: [NSArray arrayWithObjects: flag, iface, nil]
     privileged: root];
}

- (void) runCustom: (id)sender
{
  NSString *text = [customField stringValue];
  NSMutableArray *args = [NSMutableArray array];
  NSEnumerator *e = [[text componentsSeparatedByCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]]
                      objectEnumerator];
  NSString *tok;

  while ((tok = [e nextObject]) != nil)
    {
      if ([tok length] == 0)
        continue;
      if ([tok isEqualToString: @"%i"] && [self iface])
        tok = [self iface];
      [args addObject: tok];
    }
  if ([args count] == 0)
    return;
  [self console: args privileged: [asRootCheck state] == NSOnState];
}

- (void) clearConsole: (id)sender
{
  [console setString: @""];
}

- (void) saveReport: (id)sender
{
  NSString *iface = [self iface];
  NSSavePanel *panel;
  NSMutableString *report;
  NSArray *flags;
  NSEnumerator *e;
  NSString *f;

  if (iface == nil)
    return;
  panel = [NSSavePanel savePanel];
  [panel setTitle: @"Save ethtool report"];
  if ([panel runModalForDirectory: NSHomeDirectory()
                             file: [NSString stringWithFormat:
                                               @"ethtool-%@.txt", iface]]
      != NSOKButton)
    return;

  report = [NSMutableString stringWithFormat: @"EthTool report for %@\n%@\n\n",
                            iface, [[NSDate date] description]];
  flags = [NSArray arrayWithObjects: @"", @"-i", @"-P", @"-k", @"-g", @"-l",
                   @"-a", @"-c", @"-T", @"--show-eee", @"--show-fec",
                   @"-S", nil];
  e = [flags objectEnumerator];
  while ((f = [e nextObject]) != nil)
    {
      NSArray *args = [f length] ? [NSArray arrayWithObjects: f, iface, nil]
                                 : [NSArray arrayWithObject: iface];
      NSString *err = nil;
      NSString *text = [self runQuiet: args error: &err];
      [report appendFormat: @"===== ethtool %@ =====\n%@%@\n",
              [args componentsJoinedByString: @" "], text,
              [err length] ? [err stringByAppendingString: @"\n"] : @""];
    }
  if (![report writeToFile: [panel filename] atomically: YES])
    NSRunAlertPanel(@"Save failed", @"Could not write %@.", @"OK", nil, nil,
                    [panel filename]);
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)item
{
  if ([[item identifier] isEqual: @"Statistics"])
    [self refreshStats];
}

@end
