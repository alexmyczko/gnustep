#define _GNU_SOURCE 1
#import "PRController.h"
#import "PRX11.h"
#include <signal.h>
#include <errno.h>
#include <string.h>
#include <unistd.h>
#include <sched.h>
#include <sys/resource.h>
#include <fcntl.h>
#include <stdlib.h>

/* ---------- helpers ---------- */

/* GNUstep resizes subviews of a flipped view as if the margins were
   visual ones, so "keep at the bottom" is NSViewMaxYMargin there
   (Cocoa would want NSViewMinYMargin). */
#define PR_PIN_BOTTOM NSViewMaxYMargin

static NSString *grp(unsigned long long v)
{
  char b[32], o[48];
  int n, i, j = 0;
  snprintf(b, sizeof b, "%llu", v);
  n = (int)strlen(b);
  for (i = 0; i < n; i++)
    {
      if (i && (n - i) % 3 == 0)
        o[j++] = ',';
      o[j++] = b[i];
    }
  o[j] = 0;
  return [NSString stringWithUTF8String: o];
}

static NSString *duration(unsigned long long secs)
{
  return [NSString stringWithFormat: @"%llu:%02llu:%02llu",
           secs / 3600, (secs / 60) % 60, secs % 60];
}

static NSTextField *label(NSRect f, NSString *s, NSTextAlignment a)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: f] autorelease];
  [t setStringValue: s];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setAlignment: a];
  [t setFont: [NSFont systemFontOfSize: 11]];
  return t;
}

static NSButton *button(NSRect f, NSString *title, id target, SEL action)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: f] autorelease];
  [b setTitle: title];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: action];
  return b;
}

static NSBox *box(NSRect f, NSString *title, unsigned mask)
{
  NSBox *b = [[[NSBox alloc] initWithFrame: f] autorelease];
  PRFlippedView *c = [[[PRFlippedView alloc] initWithFrame: NSZeroRect] autorelease];
  [b setTitle: title];
  [b setTitleFont: [NSFont systemFontOfSize: 11]];
  [b setContentViewMargins: NSMakeSize(5, 4)];
  [b setContentView: c];
  [b setAutoresizingMask: mask];
  return b;
}

static NSMenuItem *item(NSMenu *m, NSString *t, SEL a, NSString *k)
{
  return [m addItemWithTitle: t action: a keyEquivalent: k ? k : @""];
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  NSMenuItem *i = [parent addItemWithTitle: title action: NULL keyEquivalent: @""];
  [parent setSubmenu: m forItem: i];
  return m;
}

/* column id, title, width, right aligned, default visible */
static const struct { const char *ident, *title; int width, right, on; } COLS[] = {
  {"name",    "Image Name",     130, 0, 1},
  {"pid",     "PID",             62, 1, 1},
  {"user",    "User Name",       80, 0, 1},
  {"cpu",     "CPU",             54, 1, 1},
  {"cputime", "CPU Time",        76, 1, 1},
  {"mem",     "Mem Usage",       92, 1, 1},
  {"peak",    "Peak Mem Usage",  96, 1, 0},
  {"swap",    "Swap Usage",      88, 1, 1},
  {"vm",      "Virtual Size",    92, 1, 0},
  {"threads", "Threads",         60, 1, 0},
  {"pri",     "Base Pri",        92, 0, 0},
  {"nice",    "Nice",            38, 1, 0},
  {"faults",  "Page Faults",     84, 1, 0},
  {"faultsd", "PF Delta",        60, 1, 0},
  {"state",   "Status",          84, 0, 0},
  {"lastcpu", "Last CPU",        56, 1, 0},
  {"ppid",    "Parent PID",      70, 1, 0},
  {"cmd",     "Command Line",   320, 0, 0},
  {NULL, NULL, 0, 0, 0}
};

static NSString *sortKeyGlobal;

static NSComparisonResult numcmp(double a, double b)
{
  return a < b ? NSOrderedAscending : (a > b ? NSOrderedDescending : NSOrderedSame);
}

static NSComparisonResult compareProc(id x, id y, void *ctx)
{
  PRProcess *a = x, *b = y;
  BOOL asc = *(BOOL *)ctx;
  NSString *k = sortKeyGlobal;
  NSComparisonResult r = NSOrderedSame;

  if ([k isEqualToString: @"name"])
    r = [a->name caseInsensitiveCompare: b->name];
  else if ([k isEqualToString: @"user"])
    r = [a->user compare: b->user];
  else if ([k isEqualToString: @"cmd"])
    r = [a->cmdline compare: b->cmdline];
  else if ([k isEqualToString: @"pri"] || [k isEqualToString: @"nice"])
    r = numcmp(a->nice, b->nice);
  else if ([k isEqualToString: @"state"])
    r = numcmp(a->state, b->state);
  else
    {
#define K(s, f) if ([k isEqualToString: s]) r = numcmp(a->f, b->f); else
      K(@"cpu", cpu) K(@"cputime", ticks) K(@"mem", rssK) K(@"peak", peakK)
      K(@"swap", swapK) K(@"vm", vmK) K(@"threads", threads)
      K(@"faults", faults) K(@"faultsd", faultDelta) K(@"lastcpu", lastCpu)
      K(@"ppid", ppid) r = NSOrderedSame;
#undef K
    }
  if (r == NSOrderedSame)
    r = numcmp(a->pid, b->pid);
  return asc ? r : -r;
}

/* ---------- table with context menu and Delete key ---------- */

@implementation PRTableView
- (NSMenu *) menuForEvent: (NSEvent *)e
{
  NSInteger row = [self rowAtPoint: [self convertPoint: [e locationInWindow]
                                              fromView: nil]];
  if (row >= 0)
    [self selectRow: row byExtendingSelection: NO];
  return row >= 0 ? [self menu] : nil;
}

- (void) keyDown: (NSEvent *)e
{
  NSString *c = [e charactersIgnoringModifiers];
  unichar ch = [c length] ? [c characterAtIndex: 0] : 0;
  if (ch == NSDeleteCharacter || ch == NSDeleteFunctionKey || ch == NSBackspaceCharacter)
    {
      [NSApp sendAction: @selector(deleteKey:) to: nil from: self];
      return;
    }
  /* type-ahead: jump to the first row whose first column starts with
     what was typed (the prefix resets after a second without typing) */
  if (ch > ' ' && ch < 0xF700 && !([e modifierFlags] & NSCommandKeyMask))
    {
      static NSMutableString *prefix;
      static NSTimeInterval last;
      NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
      NSTableColumn *col = [[self tableColumns] objectAtIndex: 0];
      NSInteger r, n = [self numberOfRows];
      if (!prefix)
        prefix = [NSMutableString new];
      if (now - last > 1.0)
        [prefix setString: @""];
      last = now;
      [prefix appendString: c];
      for (r = 0; r < n; r++)
        {
          id v = [[self dataSource] tableView: self objectValueForTableColumn: col row: r];
          if ([[v description] rangeOfString: prefix
                options: NSCaseInsensitiveSearch | NSAnchoredSearch].location != NSNotFound)
            {
              [self selectRow: r byExtendingSelection: NO];
              [self scrollRowToVisible: r];
              return;
            }
        }
      NSBeep();
      return;
    }
  [super keyDown: e];
}
@end

@implementation PRController

- (id) init
{
  if ((self = [super init]))
    {
      NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
      NSMutableArray *on = [NSMutableArray array];
      int i;
      for (i = 0; COLS[i].ident; i++)
        if (COLS[i].on)
          [on addObject: [NSString stringWithUTF8String: COLS[i].ident]];
      [ud registerDefaults: [NSDictionary dictionaryWithObjectsAndKeys:
        on, @"PRColumns",
        @"cpu", @"PRSortKey",
        @"NO", @"PRSortAscending",
        @"1.0", @"PRInterval",
        @"YES", @"PRAllUsers",
        @"NO", @"PRPerCPU",
        @"NO", @"PRShowKernel",
        @"NO", @"PRAlwaysOnTop", nil]];
      sys = [PRSystem new];
      rows = [NSMutableArray new];
      apps = [NSMutableArray new];
      fields = [NSMutableDictionary new];
      sortKey = [[ud stringForKey: @"PRSortKey"] retain];
      sortAscending = [ud boolForKey: @"PRSortAscending"];
      interval = [ud floatForKey: @"PRInterval"];
      allUsers = [ud boolForKey: @"PRAllUsers"];
      perCpu = [ud boolForKey: @"PRPerCPU"];
      showKernel = [ud boolForKey: @"PRShowKernel"];
    }
  return self;
}

- (void) dealloc
{
  [sys release];
  [rows release];
  [apps release];
  [fields release];
  [sortKey release];
  [super dealloc];
}

/* ---------- menus ---------- */

- (void) buildMenu
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"Processes"] autorelease];
  NSMenu *m, *s;

  m = submenu(main, @"Info");
  item(m, @"Info Panel...", @selector(orderFrontStandardAboutPanel:), nil);

  m = submenu(main, @"File");
  item(m, @"New Task (Run...)", @selector(newTask:), @"n");

  m = submenu(main, @"Options");
  item(m, @"Always On Top", @selector(toggleOnTop:), nil);
  item(m, @"Show Processes From All Users", @selector(toggleAllUsers:), nil);

  m = submenu(main, @"View");
  item(m, @"Refresh Now", @selector(refresh:), @"r");
  s = submenu(m, @"Update Speed");
  [item(s, @"High (0.5 s)", @selector(setSpeed:), nil) setTag: 500];
  [item(s, @"Normal (1 s)", @selector(setSpeed:), nil) setTag: 1000];
  [item(s, @"Low (4 s)", @selector(setSpeed:), nil) setTag: 4000];
  [item(s, @"Paused", @selector(setSpeed:), nil) setTag: 0];
  item(m, @"Select Columns...", @selector(selectColumns:), nil);
  s = submenu(m, @"CPU History");
  [item(s, @"One Graph, All CPUs", @selector(setCpuGraphs:), nil) setTag: 0];
  [item(s, @"One Graph Per CPU", @selector(setCpuGraphs:), nil) setTag: 1];
  item(m, @"Show Kernel Times", @selector(toggleKernel:), @"k");

  m = submenu(main, @"Process");
  item(m, @"End Process", @selector(endProcess:), @"e");
  item(m, @"End Process Tree", @selector(endProcessTree:), nil);
  s = submenu(m, @"Set Priority");
  [item(s, @"Realtime", @selector(setPriority:), nil) setTag: 100];
  [item(s, @"High", @selector(setPriority:), nil) setTag: -10];
  [item(s, @"AboveNormal", @selector(setPriority:), nil) setTag: -5];
  [item(s, @"Normal", @selector(setPriority:), nil) setTag: 0];
  [item(s, @"BelowNormal", @selector(setPriority:), nil) setTag: 5];
  [item(s, @"Low", @selector(setPriority:), nil) setTag: 19];
  item(m, @"Set Affinity...", @selector(setAffinity:), nil);

  m = submenu(main, @"Applications");
  item(m, @"Switch To", @selector(switchTo:), nil);
  item(m, @"Minimize", @selector(minimizeApp:), nil);
  item(m, @"Maximize", @selector(maximizeApp:), nil);
  item(m, @"End Task", @selector(endTask:), nil);
  item(m, @"Go To Process", @selector(goToProcess:), nil);

  m = submenu(main, @"Windows");
  item(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m");
  item(m, @"Close Window", @selector(performClose:), @"w");
  [NSApp setWindowsMenu: m];

  item(main, @"Hide", @selector(hide:), @"h");
  item(main, @"Quit", @selector(terminate:), @"q");
  [NSApp setMainMenu: main];
}

- (NSMenu *) processContextMenu
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Process"] autorelease], *s;
  item(m, @"End Process", @selector(endProcess:), nil);
  item(m, @"End Process Tree", @selector(endProcessTree:), nil);
  s = submenu(m, @"Set Priority");
  [item(s, @"Realtime", @selector(setPriority:), nil) setTag: 100];
  [item(s, @"High", @selector(setPriority:), nil) setTag: -10];
  [item(s, @"AboveNormal", @selector(setPriority:), nil) setTag: -5];
  [item(s, @"Normal", @selector(setPriority:), nil) setTag: 0];
  [item(s, @"BelowNormal", @selector(setPriority:), nil) setTag: 5];
  [item(s, @"Low", @selector(setPriority:), nil) setTag: 19];
  item(m, @"Set Affinity...", @selector(setAffinity:), nil);
  return m;
}

- (NSMenu *) appContextMenu
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Task"] autorelease];
  item(m, @"Switch To", @selector(switchTo:), nil);
  item(m, @"Minimize", @selector(minimizeApp:), nil);
  item(m, @"Maximize", @selector(maximizeApp:), nil);
  item(m, @"End Task", @selector(endTask:), nil);
  item(m, @"Go To Process", @selector(goToProcess:), nil);
  return m;
}

/* ---------- window construction ---------- */

- (NSScrollView *) scrollFor: (NSTableView *)t frame: (NSRect)f
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: f] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setDocumentView: t];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  return sv;
}

- (NSView *) buildApplicationsTab: (NSRect)r
{
  PRFlippedView *v = [[[PRFlippedView alloc] initWithFrame: r] autorelease];
  NSTableColumn *c;
  float w = NSWidth(r), h = NSHeight(r);
  NSButton *b;

  appTable = [[[PRTableView alloc] initWithFrame: NSZeroRect] autorelease];
  c = [[[NSTableColumn alloc] initWithIdentifier: @"task"] autorelease];
  [[c headerCell] setStringValue: @"Task"];
  [c setWidth: w - 230];
  [appTable addTableColumn: c];
  c = [[[NSTableColumn alloc] initWithIdentifier: @"status"] autorelease];
  [[c headerCell] setStringValue: @"Status"];
  [c setWidth: 110];
  [appTable addTableColumn: c];
  c = [[[NSTableColumn alloc] initWithIdentifier: @"pid"] autorelease];
  [[c headerCell] setStringValue: @"PID"];
  [[c dataCell] setAlignment: NSRightTextAlignment];
  [c setWidth: 60];
  [appTable addTableColumn: c];
  [appTable setDataSource: self];
  [appTable setDelegate: self];
  [appTable setTarget: self];
  [appTable setDoubleAction: @selector(switchTo:)];
  [appTable setMenu: [self appContextMenu]];
  [appTable setAllowsEmptySelection: YES];
  [v addSubview: [self scrollFor: appTable
                           frame: NSMakeRect(8, 8, w - 16, h - 50)]];

  b = button(NSMakeRect(w - 336, h - 36, 104, 26), @"End Task", self, @selector(endTask:));
  [b setAutoresizingMask: NSViewMinXMargin | PR_PIN_BOTTOM];
  [v addSubview: b];
  b = button(NSMakeRect(w - 224, h - 36, 104, 26), @"Switch To", self, @selector(switchTo:));
  [b setAutoresizingMask: NSViewMinXMargin | PR_PIN_BOTTOM];
  [v addSubview: b];
  b = button(NSMakeRect(w - 112, h - 36, 104, 26), @"New Task...", self, @selector(newTask:));
  [b setAutoresizingMask: NSViewMinXMargin | PR_PIN_BOTTOM];
  [v addSubview: b];
  return v;
}

- (void) applyColumns
{
  NSArray *want = [[NSUserDefaults standardUserDefaults] arrayForKey: @"PRColumns"];
  NSArray *have = [[[procTable tableColumns] copy] autorelease];
  NSEnumerator *en = [have objectEnumerator];
  NSTableColumn *c;
  int i;

  while ((c = [en nextObject]))
    [procTable removeTableColumn: c];
  for (i = 0; COLS[i].ident; i++)
    {
      NSString *ident = [NSString stringWithUTF8String: COLS[i].ident];
      if (![want containsObject: ident] && i != 0)
        continue;           /* Image Name is always shown */
      c = [[[NSTableColumn alloc] initWithIdentifier: ident] autorelease];
      [[c headerCell] setStringValue: [NSString stringWithUTF8String: COLS[i].title]];
      [c setWidth: COLS[i].width];
      [c setMinWidth: 24];
      [c setEditable: NO];
      [[c dataCell] setFont: [NSFont systemFontOfSize: 11]];
      if (COLS[i].right)
        [[c dataCell] setAlignment: NSRightTextAlignment];
      [procTable addTableColumn: c];
    }
  [self updateSortIndicator];
  [procTable sizeLastColumnToFit];
}

- (void) updateSortIndicator
{
  /* GNUstep has no setIndicatorImage:inTableColumn:, so mark the title */
  NSEnumerator *en = [[procTable tableColumns] objectEnumerator];
  NSTableColumn *c;
  int i;
  while ((c = [en nextObject]))
    {
      NSString *t = @"";
      for (i = 0; COLS[i].ident; i++)
        if ([[c identifier] isEqualToString: [NSString stringWithUTF8String: COLS[i].ident]])
          t = [NSString stringWithUTF8String: COLS[i].title];
      if ([[c identifier] isEqual: sortKey])
        {
          t = [t stringByAppendingString: [NSString stringWithUTF8String: sortAscending ? " \xe2\x96\xb2" : " \xe2\x96\xbc"]];
          [procTable setHighlightedTableColumn: c];
        }
      [[c headerCell] setStringValue: t];
    }
  [[procTable headerView] setNeedsDisplay: YES];
}

- (NSView *) buildProcessesTab: (NSRect)r
{
  PRFlippedView *v = [[[PRFlippedView alloc] initWithFrame: r] autorelease];
  float w = NSWidth(r), h = NSHeight(r);
  NSButton *b;

  procTable = [[[PRTableView alloc] initWithFrame: NSZeroRect] autorelease];
  [procTable setDataSource: self];
  [procTable setDelegate: self];
  [procTable setMenu: [self processContextMenu]];
  [procTable setAllowsColumnReordering: YES];
  [procTable setRowHeight: 15];
  [self applyColumns];
  [v addSubview: [self scrollFor: procTable
                           frame: NSMakeRect(8, 8, w - 16, h - 50)]];

  allUsersCheck = [[[NSButton alloc] initWithFrame:
    NSMakeRect(8, h - 34, 260, 22)] autorelease];
  [allUsersCheck setButtonType: NSSwitchButton];
  [allUsersCheck setTitle: @"Show processes from all users"];
  [allUsersCheck setState: allUsers];
  [allUsersCheck setTarget: self];
  [allUsersCheck setAction: @selector(toggleAllUsers:)];
  [allUsersCheck setAutoresizingMask: PR_PIN_BOTTOM | NSViewMaxXMargin];
  [v addSubview: allUsersCheck];

  b = button(NSMakeRect(w - 120, h - 36, 112, 26), @"End Process", self,
             @selector(endProcess:));
  [b setAutoresizingMask: NSViewMinXMargin | PR_PIN_BOTTOM];
  [v addSubview: b];
  return v;
}

- (void) addRows: (NSArray *)names to: (NSBox *)b
{
  NSView *c = [b contentView];
  float w = NSWidth([c frame]);
  int i;
  for (i = 0; i < (int)[names count]; i++)
    {
      NSString *n = [names objectAtIndex: i];
      NSTextField *l = label(NSMakeRect(0, 1 + i * 15, w * 0.55, 15), n,
                             NSLeftTextAlignment);
      NSTextField *val = label(NSMakeRect(w * 0.5, 1 + i * 15, w * 0.5, 15), @"",
                               NSRightTextAlignment);
      [l setAutoresizingMask: NSViewMaxXMargin];
      [val setAutoresizingMask: NSViewMinXMargin];
      [c addSubview: l];
      [c addSubview: val];
      [fields setObject: val forKey: [NSString stringWithFormat: @"%@/%@", [b title], n]];
    }
}

/* one meter box on the left and its history box on the right */
- (void) graphRowIn: (NSView *)v y: (float)y height: (float)rh width: (float)w
              title: (NSString *)t meter: (PRMeterView **)meter
            history: (PRHistoryView **)hist histBox: (NSBox **)hb
{
  NSBox *b = box(NSMakeRect(8, y, 92, rh), t, NSViewMaxXMargin);
  NSView *c = [b contentView];
  *meter = [[[PRMeterView alloc] initWithFrame: [c bounds]] autorelease];
  [*meter setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [c addSubview: *meter];
  [v addSubview: b];

  b = box(NSMakeRect(106, y, w - 114, rh),
          [t stringByAppendingString: @" History"], NSViewWidthSizable);
  c = [b contentView];
  *hist = [[[PRHistoryView alloc] initWithFrame: [c bounds]] autorelease];
  [*hist setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [c addSubview: *hist];
  [v addSubview: b];
  if (hb)
    *hb = b;
}

- (NSView *) buildPerformanceTab: (NSRect)r
{
  PRFlippedView *v = [[[PRFlippedView alloc] initWithFrame: r] autorelease];
  float w = NSWidth(r), half = (w - 22) / 2, y = 6, rh = 86, nh = 82;
  NSBox *b, *memBox;
  NSFont *mono = [NSFont userFixedPitchFontOfSize: 10];

  [self graphRowIn: v y: y height: rh width: w title: @"CPU Usage"
             meter: &cpuMeter history: &cpuHist histBox: &cpuHistBox];
  [cpuHist setPanes: sys->ncpu + 1 series: 2];
  y += rh + 4;
  [self graphRowIn: v y: y height: rh width: w title: @"MEM Usage"
             meter: &memMeter history: &memHist histBox: &memBox];
  [memHist setPanes: 1 series: 2];
  [memBox setTitle: @"MEM Usage History  (yellow: RAM used, blue: commit charge / limit)"];
  [memHist setColor: [NSColor yellowColor] forSeries: 0];
  [memHist setColor: [NSColor colorWithCalibratedRed: 0 green: 0.6 blue: 0.9 alpha: 1]
          forSeries: 1];
  y += rh + 4;
  [self graphRowIn: v y: y height: rh width: w title: @"Swap Usage"
             meter: &swapMeter history: &swapHist histBox: NULL];
  [swapHist setColor: [NSColor colorWithCalibratedRed: 1 green: 0.5 blue: 0 alpha: 1]
           forSeries: 0];
  y += rh + 6;

  b = box(NSMakeRect(8, y, half, nh), @"Totals", NSViewWidthSizable | NSViewMaxXMargin);
  [v addSubview: b];
  [self addRows: [NSArray arrayWithObjects: @"Handles", @"Threads", @"Processes",
                          @"Up Time", nil] to: b];
  b = box(NSMakeRect(14 + half, y, half, nh), @"Physical Memory (MB)",
          NSViewWidthSizable | NSViewMinXMargin);
  [v addSubview: b];
  [self addRows: [NSArray arrayWithObjects: @"Total", @"Available", @"Free",
                          @"File Cache", nil] to: b];
  y += nh + 4;
  b = box(NSMakeRect(8, y, half, nh), @"Commit Charge (MB)",
          NSViewWidthSizable | NSViewMaxXMargin);
  [v addSubview: b];
  [self addRows: [NSArray arrayWithObjects: @"Total", @"Limit", @"Peak",
                          @"Swap In Use", nil] to: b];
  b = box(NSMakeRect(14 + half, y, half, nh), @"Kernel Memory (MB)",
          NSViewWidthSizable | NSViewMinXMargin);
  [v addSubview: b];
  [self addRows: [NSArray arrayWithObjects: @"Total", @"Paged", @"Nonpaged",
                          @"Shared", nil] to: b];
  y += nh + 4;

  b = box(NSMakeRect(8, y, w - 16, 66), @"free -m", NSViewWidthSizable);
  freeText = label([[b contentView] bounds], @"", NSLeftTextAlignment);
  [freeText setFont: mono];
  [freeText setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [[b contentView] addSubview: freeText];
  [v addSubview: b];
  y += 70;

  b = box(NSMakeRect(8, y, w - 16, NSHeight(r) - y - 6), @"swapon --show",
          NSViewWidthSizable | NSViewHeightSizable);
  swapText = label([[b contentView] bounds], @"", NSLeftTextAlignment);
  [swapText setFont: mono];
  [swapText setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [[b contentView] addSubview: swapText];
  [v addSubview: b];

  [self applyGraphOptions];
  return v;
}

- (void) applyGraphOptions
{
  if (perCpu)
    [cpuHist showPanesFrom: 1 count: sys->ncpu];
  else
    [cpuHist showPanesFrom: 0 count: 1];
  [cpuHistBox setTitle: perCpu
     ? [NSString stringWithFormat: @"CPU Usage History (%d CPUs)", sys->ncpu]
     : [NSString stringWithFormat: @"CPU Usage History (all %d CPUs combined)",
                 sys->ncpu]];
  [cpuHist setSeries: 1 hidden: !showKernel];
}

- (void) buildWindow
{
  NSRect frame = NSMakeRect(100, 100, 620, 660);
  PRFlippedView *content;
  NSTabViewItem *ti;
  NSRect tr;
  float w = NSWidth(frame), h = NSHeight(frame), sw;
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSString *savedTab;

  window = [[NSWindow alloc] initWithContentRect: frame
    styleMask: NSTitledWindowMask | NSClosableWindowMask
             | NSMiniaturizableWindowMask | NSResizableWindowMask
      backing: NSBackingStoreBuffered defer: NO];
  [window setTitle: @"Processes"];
  [window setMinSize: NSMakeSize(560, 640)];
  [window setDelegate: self];
  content = [[[PRFlippedView alloc] initWithFrame: NSMakeRect(0, 0, w, h)] autorelease];
  [window setContentView: content];

  tabs = [[[NSTabView alloc] initWithFrame: NSMakeRect(6, 6, w - 12, h - 34)] autorelease];
  [tabs setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [tabs setFont: [NSFont systemFontOfSize: 11]];
  [tabs setDelegate: self];
  [content addSubview: tabs];
  savedTab = [[[ud stringForKey: @"PRTab"] copy] autorelease];
  tr = [tabs contentRect];
  tr.origin = NSZeroPoint;

  ti = [[[NSTabViewItem alloc] initWithIdentifier: @"apps"] autorelease];
  [ti setLabel: @"Applications"];
  [ti setView: [self buildApplicationsTab: tr]];
  [tabs addTabViewItem: ti];
  ti = [[[NSTabViewItem alloc] initWithIdentifier: @"procs"] autorelease];
  [ti setLabel: @"Processes"];
  [ti setView: [self buildProcessesTab: tr]];
  [tabs addTabViewItem: ti];
  ti = [[[NSTabViewItem alloc] initWithIdentifier: @"perf"] autorelease];
  [ti setLabel: @"Performance"];
  [ti setView: [self buildPerformanceTab: tr]];
  [tabs addTabViewItem: ti];

  /* status bar, three sunken panes as on NT */
  sw = (w - 16) / 3;
  statusProcs = label(NSMakeRect(6, h - 24, sw - 4, 19), @"", NSLeftTextAlignment);
  statusCpu = label(NSMakeRect(6 + sw, h - 24, sw - 4, 19), @"", NSLeftTextAlignment);
  statusMem = label(NSMakeRect(6 + 2 * sw, h - 24, sw + 4, 19), @"", NSLeftTextAlignment);
  [statusProcs setBezeled: YES];
  [statusCpu setBezeled: YES];
  [statusMem setBezeled: YES];
  [statusProcs setAutoresizingMask: PR_PIN_BOTTOM | NSViewWidthSizable | NSViewMaxXMargin];
  [statusCpu setAutoresizingMask: PR_PIN_BOTTOM | NSViewWidthSizable
                                  | NSViewMinXMargin | NSViewMaxXMargin];
  [statusMem setAutoresizingMask: PR_PIN_BOTTOM | NSViewWidthSizable | NSViewMinXMargin];
  [content addSubview: statusProcs];
  [content addSubview: statusCpu];
  [content addSubview: statusMem];

  [tabs selectTabViewItemWithIdentifier: savedTab ? savedTab : @"procs"];
  [window setFrameAutosaveName: @"ProcessesWindow"];
  [self windowDidResize: nil];
  if ([ud boolForKey: @"PRAlwaysOnTop"])
    [window setLevel: NSFloatingWindowLevel];
  [window makeKeyAndOrderFront: nil];
}

- (void) windowDidResize: (NSNotification *)n
{
  /* the Task column takes up the slack, as on NT */
  NSArray *cols = [appTable tableColumns];
  float w = NSWidth([[appTable enclosingScrollView] documentVisibleRect]) - 4;
  NSUInteger i;
  for (i = 1; i < [cols count]; i++)
    w -= [[cols objectAtIndex: i] width] + 3;
  if ([cols count])
    [[cols objectAtIndex: 0] setWidth: MAX(120, w)];
}

/* ---------- application ---------- */

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  if (![NSApp applicationIconImage] || ![[NSBundle mainBundle] pathForResource: @"Processes" ofType: @"tiff"])
    [NSApp setApplicationIconImage: PRAppIcon()];
  [self buildMenu];
  [sys sample];
  [self buildWindow];
  [self refresh: nil];
  [self restartTimer];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)a
{
  return YES;
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)ti
{
  [[NSUserDefaults standardUserDefaults] setObject: [ti identifier] forKey: @"PRTab"];
}

- (void) restartTimer
{
  [timer invalidate];
  timer = nil;
  if (interval > 0)
    {
      NSRunLoop *rl = [NSRunLoop currentRunLoop];
      timer = [NSTimer timerWithTimeInterval: interval target: self
                                    selector: @selector(tick:) userInfo: nil repeats: YES];
      [rl addTimer: timer forMode: NSDefaultRunLoopMode];
      [rl addTimer: timer forMode: NSModalPanelRunLoopMode];
      [rl addTimer: timer forMode: NSEventTrackingRunLoopMode];
    }
}

- (void) tick: (NSTimer *)t
{
  [sys sample];
  [self updateViews];
}

- (void) refresh: (id)sender
{
  if (sender)
    [sys sample];
  [self updateViews];
}

/* ---------- updating ---------- */

- (PRProcess *) selectedProcess
{
  NSInteger r = [procTable selectedRow];
  return (r >= 0 && r < (NSInteger)[rows count]) ? [rows objectAtIndex: r] : nil;
}

- (void) updateProcesses
{
  PRProcess *sel = [self selectedProcess];
  int selPid = sel ? sel->pid : -1;
  NSEnumerator *en = [[sys processes] objectEnumerator];
  PRProcess *p, *idle;
  uid_t me = getuid();
  NSUInteger i;

  [rows removeAllObjects];
  while ((p = [en nextObject]))
    if (allUsers || p->uid == (int)me)
      [rows addObject: p];

  /* NT's "System Idle Process" (PID 0): makes the CPU column add up to 100 */
  idle = [[PRProcess new] autorelease];
  idle->pid = 0;
  idle->name = [@"System Idle Process" retain];
  idle->user = [@"SYSTEM" retain];
  idle->cmdline = [@"" retain];
  idle->cpu = 100.0 * (1.0 - sys->cpuTotal);
  idle->threads = sys->ncpu;
  idle->state = 'R';
  [rows addObject: idle];

  sortKeyGlobal = sortKey;
  [rows sortUsingFunction: compareProc context: &sortAscending];
  [procTable reloadData];
  /* keep the selection on the same process, never on the same row index:
     if the process is gone, select nothing (a stale row would point at
     some other process, and End Process would hit that one) */
  [procTable deselectAll: nil];
  if (selPid >= 0)
    for (i = 0; i < [rows count]; i++)
      if (((PRProcess *)[rows objectAtIndex: i])->pid == selPid)
        {
          [procTable selectRow: i byExtendingSelection: NO];
          break;
        }
}

- (void) updateApplications
{
  PRXWin w[512];
  int n = prx_list(w, 512), i;
  NSInteger r = [appTable selectedRow];
  unsigned long selWid = (r >= 0 && r < (NSInteger)[apps count])
    ? [[[apps objectAtIndex: r] objectForKey: @"wid"] unsignedLongValue] : 0;

  [apps removeAllObjects];
  for (i = 0; i < n; i++)
    {
      PRProcess *p = w[i].pid ? [sys->procs objectForKey:
                                   [NSNumber numberWithInt: w[i].pid]] : nil;
      NSString *status = @"Running";
      if (w[i].iconic)
        status = @"Minimized";
      if (p && (p->state == 'T' || p->state == 't'))
        status = @"Not Responding";   /* stopped: cannot repaint */
      else if (p && p->state == 'Z')
        status = @"Zombie";
      [apps addObject: [NSDictionary dictionaryWithObjectsAndKeys:
        [NSString stringWithUTF8String: w[i].title] ?: @"?", @"task",
        status, @"status",
        [NSNumber numberWithInt: w[i].pid], @"pid",
        [NSNumber numberWithUnsignedLong: w[i].wid], @"wid", nil]];
    }
  [appTable reloadData];
  for (i = 0; i < (int)[apps count]; i++)
    if ([[[apps objectAtIndex: i] objectForKey: @"wid"] unsignedLongValue] == selWid)
      [appTable selectRow: i byExtendingSelection: NO];
}

- (void) set: (NSString *)key mb: (unsigned long long)k
{
  [[fields objectForKey: key] setStringValue: grp(k / 1024)];
}

- (void) updatePerformance
{
  PRMem *m = &sys->mem;
  double *v = malloc(sizeof(double) * (sys->ncpu + 1) * 2);
  double memv[2], swapv;
  int i;
  unsigned long long used = [sys memUsedK], swapUsed = [sys swapUsedK];

  v[0] = sys->cpuTotal;
  v[1] = sys->cpuKernel;
  for (i = 0; i < sys->ncpu; i++)
    {
      v[2 + i * 2] = sys->cpuPer[i];
      v[3 + i * 2] = sys->cpuPerKernel[i];
    }
  [cpuHist push: v];
  free(v);
  [cpuMeter setValue: sys->cpuTotal
               label: [NSString stringWithFormat: @"%d %%",
                                (int)(sys->cpuTotal * 100 + 0.5)]];

  memv[0] = m->memTotal ? (double)used / m->memTotal : 0;
  memv[1] = m->commitLimit ? (double)m->committed / m->commitLimit : 0;
  [memHist push: memv];
  [memMeter setValue: memv[0]
               label: [NSString stringWithFormat: @"%@ MB", grp(used / 1024)]];

  swapv = m->swapTotal ? (double)swapUsed / m->swapTotal : 0;
  [swapHist push: &swapv];
  [swapMeter setValue: swapv
                label: [NSString stringWithFormat: @"%@ MB", grp(swapUsed / 1024)]];

  [[fields objectForKey: @"Totals/Handles"] setStringValue: grp(sys->handles)];
  [[fields objectForKey: @"Totals/Threads"] setStringValue: grp(sys->threadsTotal)];
  [[fields objectForKey: @"Totals/Processes"] setStringValue: grp(sys->procCount)];
  [[fields objectForKey: @"Totals/Up Time"] setStringValue:
     [NSString stringWithFormat: @"%llud %@", (unsigned long long)sys->uptime / 86400,
               duration((unsigned long long)sys->uptime % 86400)]];
  [self set: @"Physical Memory (MB)/Total" mb: m->memTotal];
  [self set: @"Physical Memory (MB)/Available" mb: m->memAvail];
  [self set: @"Physical Memory (MB)/Free" mb: m->memFree];
  [self set: @"Physical Memory (MB)/File Cache" mb: [sys buffCacheK]];
  [self set: @"Commit Charge (MB)/Total" mb: m->committed];
  [self set: @"Commit Charge (MB)/Limit" mb: m->commitLimit];
  [self set: @"Commit Charge (MB)/Peak" mb: sys->commitPeak];
  [self set: @"Commit Charge (MB)/Swap In Use" mb: swapUsed];
  [self set: @"Kernel Memory (MB)/Total"
         mb: m->sreclaim + m->sunreclaim + m->kstack + m->pageTables];
  [self set: @"Kernel Memory (MB)/Paged" mb: m->sreclaim];
  [self set: @"Kernel Memory (MB)/Nonpaged" mb: m->sunreclaim + m->kstack + m->pageTables];
  [self set: @"Kernel Memory (MB)/Shared" mb: m->shmem];
  [freeText setStringValue: [sys freeText]];
  [swapText setStringValue: [sys swaponText]];
}

- (void) updateViews
{
  PRMem *m = &sys->mem;
  NSString *tab = [[tabs selectedTabViewItem] identifier];

  /* histories must be fed on every tick, even when not visible */
  [self updatePerformance];
  if ([tab isEqual: @"procs"])
    [self updateProcesses];
  else if ([tab isEqual: @"apps"])
    [self updateApplications];

  [statusProcs setStringValue: [NSString stringWithFormat: @" Processes: %d", sys->procCount]];
  [statusCpu setStringValue: [NSString stringWithFormat: @" CPU Usage: %d%%",
                                       (int)(sys->cpuTotal * 100 + 0.5)]];
  [statusMem setStringValue: [NSString stringWithFormat: @" Mem Usage: %@M / %@M",
                                       grp(([sys memUsedK] + [sys swapUsedK]) / 1024),
                                       grp((m->memTotal + m->swapTotal) / 1024)]];
}

- (void) tabView: (NSTabView *)tv willSelectTabViewItem: (NSTabViewItem *)ti
{
  if ([[ti identifier] isEqual: @"procs"])
    [self updateProcesses];
  else if ([[ti identifier] isEqual: @"apps"])
    [self updateApplications];
}

/* ---------- table data ---------- */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  return t == appTable ? [apps count] : [rows count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *k = [c identifier];
  PRProcess *p;

  if (t == appTable)
    {
      id v = [[apps objectAtIndex: row] objectForKey: k];
      if ([k isEqual: @"pid"] && [v intValue] == 0)
        return @"";
      return v;
    }
  if (row >= (NSInteger)[rows count])
    return @"";
  p = [rows objectAtIndex: row];
  if ([k isEqual: @"name"]) return p->name;
  if ([k isEqual: @"pid"]) return [NSString stringWithFormat: @"%d", p->pid];
  if ([k isEqual: @"user"]) return p->user;
  if ([k isEqual: @"cpu"]) return [NSString stringWithFormat: @"%.1f", p->cpu];
  if ([k isEqual: @"cputime"])
    return p->pid ? duration(p->ticks / sysconf(_SC_CLK_TCK)) : @"";
  if (p->pid == 0)
    return [k isEqual: @"threads"] ? [NSString stringWithFormat: @"%d", p->threads] : @"";
  if ([k isEqual: @"mem"]) return [grp(p->rssK) stringByAppendingString: @" K"];
  if ([k isEqual: @"peak"]) return [grp(p->peakK) stringByAppendingString: @" K"];
  if ([k isEqual: @"swap"]) return [grp(p->swapK) stringByAppendingString: @" K"];
  if ([k isEqual: @"vm"]) return [grp(p->vmK) stringByAppendingString: @" K"];
  if ([k isEqual: @"threads"]) return [NSString stringWithFormat: @"%d", p->threads];
  if ([k isEqual: @"pri"]) return [p priorityName];
  if ([k isEqual: @"nice"]) return [NSString stringWithFormat: @"%ld", p->nice];
  if ([k isEqual: @"faults"]) return grp(p->faults);
  if ([k isEqual: @"faultsd"]) return grp(p->faultDelta);
  if ([k isEqual: @"state"]) return [p stateName];
  if ([k isEqual: @"lastcpu"]) return [NSString stringWithFormat: @"%d", p->lastCpu];
  if ([k isEqual: @"ppid"]) return [NSString stringWithFormat: @"%d", p->ppid];
  if ([k isEqual: @"cmd"]) return p->cmdline;
  return @"";
}

- (BOOL) tableView: (NSTableView *)t shouldEditTableColumn: (NSTableColumn *)c
               row: (NSInteger)r
{
  return NO;
}

- (void) tableView: (NSTableView *)t didClickTableColumn: (NSTableColumn *)c
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSString *k = [c identifier];
  if (t != procTable)
    return;
  if ([k isEqual: sortKey])
    sortAscending = !sortAscending;
  else
    {
      ASSIGN(sortKey, k);
      /* numbers start largest-first, text A-Z */
      sortAscending = [k isEqual: @"name"] || [k isEqual: @"user"]
        || [k isEqual: @"cmd"] || [k isEqual: @"pid"] || [k isEqual: @"ppid"];
    }
  [ud setObject: sortKey forKey: @"PRSortKey"];
  [ud setBool: sortAscending forKey: @"PRSortAscending"];
  [self updateSortIndicator];
  [self updateProcesses];
}

/* ---------- modal panel helpers ---------- */

- (void) modalButton: (id)sender
{
  [NSApp stopModalWithCode: [sender tag]];
}

- (NSPanel *) panelTitled: (NSString *)t size: (NSSize)s
{
  NSPanel *p = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, s.width, s.height)
    styleMask: NSTitledWindowMask backing: NSBackingStoreBuffered defer: NO];
  [p setTitle: t];
  [p setContentView: [[[PRFlippedView alloc] initWithFrame:
                         NSMakeRect(0, 0, s.width, s.height)] autorelease]];
  [p center];
  return [p autorelease];
}

- (void) addOK: (NSString *)ok cancel: (NSString *)cancel to: (NSPanel *)p
{
  NSView *v = [p contentView];
  float w = NSWidth([v frame]), h = NSHeight([v frame]);
  NSButton *b = button(NSMakeRect(w - 196, h - 36, 90, 26), cancel, self,
                       @selector(modalButton:));
  [b setTag: 0];
  [b setKeyEquivalent: @"\e"];
  [v addSubview: b];
  b = button(NSMakeRect(w - 98, h - 36, 90, 26), ok, self, @selector(modalButton:));
  [b setTag: 1];
  [b setKeyEquivalent: @"\r"];
  [v addSubview: b];
}

- (void) fail: (NSString *)what pid: (int)pid
{
  NSRunAlertPanel(@"Unable to Complete Operation",
                  @"%@ (PID %d): %s.\n\nOperations on processes of other users, "
                  @"and raising priority, need root.",
                  @"OK", nil, nil, what, pid, strerror(errno));
}

/* ---------- process actions ---------- */

- (void) deleteKey: (id)sender
{
  if (sender == appTable)
    [self endTask: sender];
  else
    [self endProcess: sender];
}

/* YES if pid still is the process we showed (not exited, pid not reused) */
- (BOOL) stillSame: (PRProcess *)p
{
  char path[64], buf[4096], *rp, *tok;
  int fd, field = 2;
  ssize_t n;
  snprintf(path, sizeof path, "/proc/%d/stat", p->pid);
  if ((fd = open(path, O_RDONLY)) < 0)
    return NO;
  n = read(fd, buf, sizeof buf - 1);
  close(fd);
  if (n <= 0)
    return NO;
  buf[n] = 0;
  if (!(rp = strrchr(buf, ')')))
    return NO;
  for (tok = strtok(rp + 2, " "); tok; tok = strtok(NULL, " "))
    if (++field == 22)
      return strtoull(tok, NULL, 10) == p->startTime;
  return NO;
}

- (BOOL) checkSame: (PRProcess *)p
{
  if ([self stillSame: p])
    return YES;
  NSRunAlertPanel(@"Unable to Complete Operation",
                  @"\"%@\" (PID %d) has already exited.", @"OK", nil, nil,
                  p->name, p->pid);
  [self refresh: self];
  return NO;
}

- (BOOL) confirmKill: (PRProcess *)p tree: (BOOL)tree signal: (int *)sig
{
  NSInteger r = NSRunAlertPanel(@"Task Manager Warning",
    @"WARNING: Terminating a process can cause undesired results including "
    @"loss of data and system instability. The process will not be given the "
    @"chance to save its state or data before it is terminated.\n\n"
    @"Are you sure you want to %@ \"%@\" (PID %d)?",
    @"Terminate", @"Cancel", @"Kill (SIGKILL)",
    tree ? @"terminate the tree of" : @"terminate", p->name, p->pid);
  if (r == NSAlertAlternateReturn)
    return NO;
  *sig = (r == NSAlertOtherReturn) ? SIGKILL : SIGTERM;
  return YES;
}

- (void) endProcess: (id)sender
{
  PRProcess *p = [self selectedProcess];
  int sig;
  if (!p || p->pid == 0)
    return;
  if (![self confirmKill: p tree: NO signal: &sig] || ![self checkSame: p])
    return;
  if (kill(p->pid, sig) != 0)
    [self fail: @"Cannot terminate" pid: p->pid];
  [self refresh: self];
}

- (void) collect: (int)pid into: (NSMutableArray *)list
{
  NSEnumerator *en = [[sys processes] objectEnumerator];
  PRProcess *c;
  while ((c = [en nextObject]))
    if (c->ppid == pid && c->pid != pid)
      [self collect: c->pid into: list];
  [list addObject: [NSNumber numberWithInt: pid]];   /* children first */
}

- (void) endProcessTree: (id)sender
{
  PRProcess *p = [self selectedProcess];
  NSMutableArray *list = [NSMutableArray array];
  NSEnumerator *en;
  NSNumber *n;
  int sig, failed = 0;
  if (!p || p->pid <= 1)
    return;
  if (![self confirmKill: p tree: YES signal: &sig] || ![self checkSame: p])
    return;
  [self collect: p->pid into: list];
  en = [list objectEnumerator];
  while ((n = [en nextObject]))
    if (kill([n intValue], sig) != 0)
      failed = [n intValue];
  if (failed)
    [self fail: @"Cannot terminate" pid: failed];
  [self refresh: self];
}

- (void) setPriority: (id)sender
{
  PRProcess *p = [self selectedProcess];
  NSInteger t = [sender tag];
  if (!p || p->pid == 0 || ![self checkSame: p])
    return;
  if (t == 100)
    {
      struct sched_param sp;
      sp.sched_priority = 1;
      if (sched_setscheduler(p->pid, SCHED_RR, &sp) != 0)
        [self fail: @"Cannot set realtime priority" pid: p->pid];
    }
  else
    {
      if (p->policy == SCHED_FIFO || p->policy == SCHED_RR)
        {
          struct sched_param sp;
          sp.sched_priority = 0;
          sched_setscheduler(p->pid, SCHED_OTHER, &sp);
        }
      if (setpriority(PRIO_PROCESS, p->pid, (int)t) != 0)
        [self fail: @"Cannot change priority" pid: p->pid];
    }
  [self refresh: self];
}

- (void) setAffinity: (id)sender
{
  PRProcess *p = [self selectedProcess];
  NSMutableArray *checks = [NSMutableArray array];
  NSPanel *panel;
  NSView *v;
  cpu_set_t set;
  int n = sys->ncpu, cols = 4, rowsN, i;
  float h;

  if (!p || p->pid == 0)
    return;
  CPU_ZERO(&set);
  if (sched_getaffinity(p->pid, sizeof set, &set) != 0)
    {
      [self fail: @"Cannot read affinity" pid: p->pid];
      return;
    }
  rowsN = (n + cols - 1) / cols;
  h = 64 + rowsN * 22 + 44;
  panel = [self panelTitled: @"Processor Affinity" size: NSMakeSize(380, h)];
  v = [panel contentView];
  [v addSubview: label(NSMakeRect(10, 10, 360, 44),
    [NSString stringWithFormat: @"The Processor Affinity setting controls which "
              @"CPUs \"%@\" (PID %d) will be allowed to execute on.", p->name, p->pid],
    NSLeftTextAlignment)];
  for (i = 0; i < n; i++)
    {
      NSButton *c = [[[NSButton alloc] initWithFrame:
        NSMakeRect(14 + (i % cols) * 90, 60 + (i / cols) * 22, 88, 20)] autorelease];
      [c setButtonType: NSSwitchButton];
      [c setTitle: [NSString stringWithFormat: @"CPU %d", i]];
      [c setState: CPU_ISSET(i, &set) ? NSOnState : NSOffState];
      [v addSubview: c];
      [checks addObject: c];
    }
  [self addOK: @"OK" cancel: @"Cancel" to: panel];
  if ([NSApp runModalForWindow: panel] == 1)
    {
      CPU_ZERO(&set);
      for (i = 0; i < n; i++)
        if ([[checks objectAtIndex: i] state] == NSOnState)
          CPU_SET(i, &set);
      if (CPU_COUNT(&set) == 0)
        NSRunAlertPanel(@"Invalid Option",
                        @"The process must have affinity with at least one processor.",
                        @"OK", nil, nil);
      else if (![self checkSame: p])
        ;
      else if (sched_setaffinity(p->pid, sizeof set, &set) != 0)
        [self fail: @"Cannot change affinity" pid: p->pid];
    }
  [panel orderOut: nil];
}

/* ---------- view options ---------- */

- (void) selectColumns: (id)sender
{
  NSArray *cur = [[NSUserDefaults standardUserDefaults] arrayForKey: @"PRColumns"];
  NSMutableArray *checks = [NSMutableArray array], *sel;
  NSPanel *panel;
  NSView *v;
  int i, n;

  for (n = 0; COLS[n].ident; n++)
    ;
  panel = [self panelTitled: @"Select Columns"
                       size: NSMakeSize(380, 56 + ((n + 1) / 2) * 22 + 44)];
  v = [panel contentView];
  [v addSubview: label(NSMakeRect(10, 10, 360, 40),
    @"Select the columns that will appear on the Process page of the "
    @"Task Manager.", NSLeftTextAlignment)];
  for (i = 0; i < n; i++)
    {
      NSString *ident = [NSString stringWithUTF8String: COLS[i].ident];
      NSButton *c = [[[NSButton alloc] initWithFrame:
        NSMakeRect(14 + (i % 2) * 180, 52 + (i / 2) * 22, 176, 20)] autorelease];
      [c setButtonType: NSSwitchButton];
      [c setTitle: [NSString stringWithUTF8String: COLS[i].title]];
      [c setState: (i == 0 || [cur containsObject: ident]) ? NSOnState : NSOffState];
      [c setEnabled: i != 0];
      [v addSubview: c];
      [checks addObject: c];
    }
  [self addOK: @"OK" cancel: @"Cancel" to: panel];
  if ([NSApp runModalForWindow: panel] == 1)
    {
      sel = [NSMutableArray array];
      for (i = 0; i < n; i++)
        if ([[checks objectAtIndex: i] state] == NSOnState)
          [sel addObject: [NSString stringWithUTF8String: COLS[i].ident]];
      [[NSUserDefaults standardUserDefaults] setObject: sel forKey: @"PRColumns"];
      [self applyColumns];
      [self updateProcesses];
    }
  [panel orderOut: nil];
}

- (void) setSpeed: (id)sender
{
  interval = [sender tag] / 1000.0;
  [[NSUserDefaults standardUserDefaults] setFloat: interval forKey: @"PRInterval"];
  [self restartTimer];
}

- (void) setCpuGraphs: (id)sender
{
  perCpu = [sender tag] == 1;
  [[NSUserDefaults standardUserDefaults] setBool: perCpu forKey: @"PRPerCPU"];
  [self applyGraphOptions];
}

- (void) toggleKernel: (id)sender
{
  showKernel = !showKernel;
  [[NSUserDefaults standardUserDefaults] setBool: showKernel forKey: @"PRShowKernel"];
  [self applyGraphOptions];
}

- (void) toggleAllUsers: (id)sender
{
  allUsers = (sender == allUsersCheck) ? ([allUsersCheck state] == NSOnState) : !allUsers;
  [allUsersCheck setState: allUsers];
  [[NSUserDefaults standardUserDefaults] setBool: allUsers forKey: @"PRAllUsers"];
  [self updateProcesses];
}

- (void) toggleOnTop: (id)sender
{
  BOOL on = [window level] != NSFloatingWindowLevel;
  [window setLevel: on ? NSFloatingWindowLevel : NSNormalWindowLevel];
  [[NSUserDefaults standardUserDefaults] setBool: on forKey: @"PRAlwaysOnTop"];
}

- (BOOL) validateMenuItem: (id)mi
{
  SEL a = [mi action];
  NSString *tab = [[tabs selectedTabViewItem] identifier];
  PRProcess *p;

  if (a == @selector(setSpeed:))
    [mi setState: fabs([mi tag] / 1000.0 - interval) < 0.01];
  else if (a == @selector(setCpuGraphs:))
    [mi setState: ([mi tag] == 1) == perCpu];
  else if (a == @selector(toggleKernel:))
    [mi setState: showKernel];
  else if (a == @selector(toggleAllUsers:))
    [mi setState: allUsers];
  else if (a == @selector(toggleOnTop:))
    [mi setState: [window level] == NSFloatingWindowLevel];
  else if (a == @selector(endProcess:) || a == @selector(endProcessTree:)
           || a == @selector(setAffinity:) || a == @selector(setPriority:))
    {
      p = [tab isEqual: @"procs"] ? [self selectedProcess] : nil;
      if (!p || p->pid == 0)
        return NO;
      if (a == @selector(setPriority:))
        {
          NSInteger t = [mi tag];
          BOOL rt = p->policy == SCHED_FIFO || p->policy == SCHED_RR;
          [mi setState: t == 100 ? rt
                      : (!rt && [[mi title] isEqual: [p priorityName]])];
        }
    }
  else if (a == @selector(switchTo:) || a == @selector(endTask:)
           || a == @selector(minimizeApp:) || a == @selector(maximizeApp:)
           || a == @selector(goToProcess:))
    return [tab isEqual: @"apps"] && [appTable selectedRow] >= 0;
  return YES;
}

/* ---------- applications tab ---------- */

- (NSDictionary *) selectedApp
{
  NSInteger r = [appTable selectedRow];
  return (r >= 0 && r < (NSInteger)[apps count]) ? [apps objectAtIndex: r] : nil;
}

- (void) switchTo: (id)sender
{
  NSDictionary *a = [self selectedApp];
  if (a)
    prx_activate([[a objectForKey: @"wid"] unsignedLongValue]);
}

- (void) minimizeApp: (id)sender
{
  NSDictionary *a = [self selectedApp];
  if (a)
    prx_minimize([[a objectForKey: @"wid"] unsignedLongValue]);
}

- (void) maximizeApp: (id)sender
{
  NSDictionary *a = [self selectedApp];
  if (a)
    prx_maximize([[a objectForKey: @"wid"] unsignedLongValue]);
}

- (void) endTask: (id)sender
{
  NSDictionary *a = [self selectedApp];
  if (a)
    prx_close([[a objectForKey: @"wid"] unsignedLongValue]);
  [self updateApplications];
}

- (void) goToProcess: (id)sender
{
  NSDictionary *a = [self selectedApp];
  int pid = [[a objectForKey: @"pid"] intValue];
  NSUInteger i;
  if (!a || pid <= 0)
    {
      NSBeep();
      return;
    }
  [tabs selectTabViewItemWithIdentifier: @"procs"];
  [self updateProcesses];
  for (i = 0; i < [rows count]; i++)
    if (((PRProcess *)[rows objectAtIndex: i])->pid == pid)
      {
        [procTable selectRow: i byExtendingSelection: NO];
        [procTable scrollRowToVisible: i];
        [window makeFirstResponder: procTable];
        break;
      }
}

- (void) browse: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  [op setCanChooseDirectories: NO];
  if ([op runModal] == NSOKButton)
    [runField setStringValue: [op filename]];
}

- (void) newTask: (id)sender
{
  NSPanel *panel = [self panelTitled: @"Create New Task" size: NSMakeSize(420, 150)];
  NSView *v = [panel contentView];
  NSButton *b;
  NSString *cmd;

  [v addSubview: label(NSMakeRect(10, 10, 400, 32),
    @"Type the name of a program or application, and Processes will start it "
    @"for you.", NSLeftTextAlignment)];
  [v addSubview: label(NSMakeRect(10, 54, 50, 20), @"Open:", NSLeftTextAlignment)];
  runField = [[[NSTextField alloc] initWithFrame: NSMakeRect(60, 52, 350, 22)] autorelease];
  [runField setStringValue: [[NSUserDefaults standardUserDefaults]
                               stringForKey: @"PRLastRun"] ?: @""];
  [v addSubview: runField];
  [self addOK: @"OK" cancel: @"Cancel" to: panel];
  b = button(NSMakeRect(10, 114, 90, 26), @"Browse...", self, @selector(browse:));
  [v addSubview: b];
  [panel makeFirstResponder: runField];
  if ([NSApp runModalForWindow: panel] == 1)
    {
      cmd = [[runField stringValue] stringByTrimmingCharactersInSet:
               [NSCharacterSet whitespaceCharacterSet]];
      if ([cmd length])
        {
          [[NSUserDefaults standardUserDefaults] setObject: cmd forKey: @"PRLastRun"];
          if ([[cmd pathExtension] isEqual: @"app"])
            [[NSWorkspace sharedWorkspace] launchApplication: cmd];
          else
            NS_DURING
              [NSTask launchedTaskWithLaunchPath: @"/bin/sh"
                arguments: [NSArray arrayWithObjects: @"-c",
                  [NSString stringWithFormat: @"exec setsid %@ </dev/null", cmd], nil]];
            NS_HANDLER
              NSRunAlertPanel(@"Create New Task", @"Cannot start \"%@\".",
                              @"OK", nil, nil, cmd);
            NS_ENDHANDLER
        }
    }
  runField = nil;
  [panel orderOut: nil];
}
@end
