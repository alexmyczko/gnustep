#import "SSFilterPanel.h"
#import "SSUnpaper.h"
#import "SSIcons.h"

static SSFilterPanel *shared = nil;
static NSString *const kSettings = @"SSUnpaperSettings";
static NSString *const kPresets = @"SSUnpaperPresets";
static NSString *const kAuto = @"SSUnpaperAuto";

#define PW 640
#define PH 600

@interface NSObject (SSUnpaperDocument)
- (void) unpaperPreview: (id)sender;
- (void) unpaperPage: (id)sender;
- (void) unpaperAllPages: (id)sender;
- (void) endUnpaperPreview: (id)sender;
@end

@implementation SSFilterPanel

+ (SSFilterPanel *) shared
{
  if (shared == nil)
    shared = [SSFilterPanel new];
  return shared;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      NSDictionary *d = [[NSUserDefaults standardUserDefaults]
                          dictionaryForKey: kSettings];
      settings = [[NSMutableDictionary alloc] initWithDictionary:
                    d ? d : [NSDictionary dictionary]];
      pageViews = [NSMutableArray new];
    }
  return self;
}

- (NSDictionary *) settings { return settings; }

- (void) setSettings: (NSDictionary *)d
{
  [settings setDictionary: d ? d : [NSDictionary dictionary]];
  [[NSUserDefaults standardUserDefaults] setObject: settings forKey: kSettings];
  [binder reload];
  [cmdField setStringValue: [self commandLine]];
}

- (BOOL) autoRun
{
  return [[NSUserDefaults standardUserDefaults] boolForKey: kAuto];
}

- (void) setAutoRun: (BOOL)f
{
  [[NSUserDefaults standardUserDefaults] setBool: f forKey: kAuto];
  [autoSwitch setState: f ? NSOnState : NSOffState];
}

- (NSString *) commandLine
{
  return [SSUnpaper commandLineForSettings: settings];
}

- (void) binderDidChange: (SSBinder *)b key: (NSString *)key
{
  [[NSUserDefaults standardUserDefaults] setObject: settings forKey: kSettings];
  [cmdField setStringValue: [self commandLine]];
}

- (void) showLog: (NSString *)text
{
  [self panel];
  [log setString: text ? text : @""];
  [log scrollRangeToVisible: NSMakeRange([[log string] length], 0)];
}

/* ------------------------------------------------------------------ */
/* presets                                                            */

- (NSDictionary *) builtinPresets
{
  NSDictionary *off = [NSDictionary dictionaryWithObjectsAndKeys:
    @"1", @"no-blackfilter", @"1", @"no-noisefilter", @"1", @"no-blurfilter",
    @"1", @"no-grayfilter", @"1", @"no-mask-scan", @"1", @"no-mask-center",
    @"1", @"no-deskew", @"1", @"no-border-scan", @"1", @"no-border-align", nil];
  return [NSDictionary dictionaryWithObjectsAndKeys:
    [NSDictionary dictionary], @"unpaper defaults",
    [NSDictionary dictionaryWithObjectsAndKeys: @"1", @"no-blackfilter",
       @"1", @"no-mask-center", nil], @"Gentle (keep layout)",
    [NSDictionary dictionaryWithObjectsAndKeys: @"double", @"layout",
       @"2", @"output-pages", nil], @"Book: split double pages",
    off, @"Deskew only",
    [NSDictionary dictionaryWithObjectsAndKeys:
       @"1", @"no-blackfilter", @"1", @"no-noisefilter", @"1", @"no-blurfilter",
       @"1", @"no-grayfilter", @"1", @"no-mask-scan", @"1", @"no-mask-center",
       @"1", @"no-deskew", @"1", @"no-border-scan", @"1", @"no-border-align",
       @"1", @"no-wipe", @"1", @"no-border", nil], @"Everything off",
    nil];
}

- (NSDictionary *) userPresets
{
  NSDictionary *d = [[NSUserDefaults standardUserDefaults]
                      dictionaryForKey: kPresets];
  return d ? d : [NSDictionary dictionary];
}

- (void) reloadPresets
{
  NSArray *b = [[[self builtinPresets] allKeys]
                 sortedArrayUsingSelector: @selector(compare:)];
  NSArray *u = [[[self userPresets] allKeys]
                 sortedArrayUsingSelector: @selector(compare:)];
  [presets removeAllItems];
  [presets addItemWithTitle: @"Presets..."];
  [presets addItemsWithTitles: b];
  if ([u count])
    {
      [[presets menu] addItem: [NSMenuItem separatorItem]];
      [presets addItemsWithTitles: u];
    }
  [presets selectItemAtIndex: 0];
}

- (void) presetChosen: (id)sender
{
  NSString *t = [presets titleOfSelectedItem];
  NSDictionary *p = [[self userPresets] objectForKey: t];
  if (p == nil)
    p = [[self builtinPresets] objectForKey: t];
  if (p)
    [self setSettings: p];
  [presets selectItemAtIndex: 0];
}

- (void) savePreset: (id)sender
{
  NSString *name = SSAskString(@"Save Preset", @"Name of the new preset:", @"");
  NSMutableDictionary *u;
  if ([name length] == 0)
    return;
  u = [NSMutableDictionary dictionaryWithDictionary: [self userPresets]];
  [u setObject: [[settings copy] autorelease] forKey: name];
  [[NSUserDefaults standardUserDefaults] setObject: u forKey: kPresets];
  [self reloadPresets];
}

- (void) deletePreset: (id)sender
{
  NSArray *names = [[[self userPresets] allKeys]
                     sortedArrayUsingSelector: @selector(compare:)];
  NSString *name;
  NSMutableDictionary *u;
  if ([names count] == 0)
    {
      SSAlert(@"Delete Preset", @"There are no saved presets (built-in ones cannot be deleted).");
      return;
    }
  name = SSAskString(@"Delete Preset",
                     [NSString stringWithFormat: @"Preset to delete (%@):",
                               [names componentsJoinedByString: @", "]],
                     [names objectAtIndex: 0]);
  if (name == nil || [[self userPresets] objectForKey: name] == nil)
    return;
  u = [NSMutableDictionary dictionaryWithDictionary: [self userPresets]];
  [u removeObjectForKey: name];
  [[NSUserDefaults standardUserDefaults] setObject: u forKey: kPresets];
  [self reloadPresets];
}

- (void) reset: (id)sender
{
  [self setSettings: [NSDictionary dictionary]];
}

- (void) autoChanged: (id)sender
{
  [self setAutoRun: [sender state] == NSOnState];
}

/* ------------------------------------------------------------------ */
/* actions on the current document                                    */

- (id) document
{
  return [[NSDocumentController sharedDocumentController] currentDocument];
}

- (void) preview: (id)sender
{
  id d = [self document];
  if (d)
    [d unpaperPreview: sender];
  else
    NSBeep();
}

- (void) apply: (id)sender
{
  id d = [self document];
  if (d)
    [d unpaperPage: sender];
  else
    NSBeep();
}

- (void) applyAll: (id)sender
{
  id d = [self document];
  if (d)
    [d unpaperAllPages: sender];
  else
    NSBeep();
}

- (void) copyCommand: (id)sender
{
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
  [pb setString: [self commandLine] forType: NSStringPboardType];
}

/* ------------------------------------------------------------------ */
/* building                                                           */

- (NSView *) pageForGroup: (NSString *)g size: (NSSize)size
{
  NSArray *opts = [SSUnpaper optionsInGroup: g];
  float rowH = 30, h = [opts count] * rowH + 16;
  SSFlippedView *c;
  NSScrollView *sv = SSScrollingPage(NSMakeRect(0, 0, size.width, size.height),
                                     h, &c);
  NSEnumerator *e = [opts objectEnumerator];
  SSUPOption *o;
  float y = 8;

  while ((o = [e nextObject]) != nil)
    {
      NSString *tip = [NSString stringWithFormat: @"--%@\n%@", [o key], [o help]];
      NSTextField *l;
      id ctl = nil;
      if ([o kind] == SSUPSheetOff || [o kind] == SSUPFlag)
        {
          NSButton *sw = SSSwitch(c, [o title], NSMakeRect(12, y + 2, 230, 20), nil, NULL);
          [binder bind: sw key: [o key]];
          ctl = sw;
          if ([o kind] == SSUPSheetOff)
            {
              NSTextField *f;
              SSSmallLabel(c, @"sheets:", NSMakeRect(250, y + 6, 44, 14));
              f = SSField(c, @"", NSMakeRect(296, y, 110, 22));
              [binder bind: f key: [[o key] stringByAppendingString: @".range"]];
              [f setToolTip: @"Empty = all sheets, or a range like 1-3,7"];
            }
        }
      else
        {
          l = SSLabel(c, [[o title] stringByAppendingString: @":"],
                      NSMakeRect(12, y + 4, 150, 18));
          [l setToolTip: tip];
          if ([o kind] == SSUPEnum)
            {
              NSMutableArray *items = [NSMutableArray arrayWithObject: @"(default)"];
              [items addObjectsFromArray: [o values]];
              ctl = SSPopup(c, items, NSMakeRect(166, y, 240, 24), nil, NULL);
            }
          else
            ctl = SSField(c, @"", NSMakeRect(166, y, 240, 22));
          [binder bind: ctl key: [o key]];
        }
      [ctl setToolTip: tip];
      if ([o hint])
        SSSmallLabel(c, [o hint], NSMakeRect(414, y + 6, size.width - 430, 14));
      y += rowH;
    }
  return sv;
}

- (void) stripClicked: (id)sender
{
  [self selectGroup: (int)[[strip selectedCell] tag]];
}

- (void) selectGroup: (int)i
{
  NSArray *g = [SSUnpaper groups];
  NSView *page;
  if (i < 0 || i >= (int)[pageViews count])
    return;
  current = i;
  [[pageHolder subviews] makeObjectsPerformSelector: @selector(removeFromSuperview)];
  page = [pageViews objectAtIndex: i];
  [page setFrame: [pageHolder bounds]];
  [pageHolder addSubview: page];
  [groupTitle setStringValue: [NSString stringWithFormat: @"unpaper: %@",
                                        [g objectAtIndex: 2 * i + 1]]];
  [strip selectCellWithTag: i];
}

- (void) build
{
  SSFlippedView *v = [[[SSFlippedView alloc]
                        initWithFrame: NSMakeRect(0, 0, PW, PH)] autorelease];
  NSArray *g = [SSUnpaper groups];
  int n = (int)[g count] / 2, i;
  NSButtonCell *proto;
  NSScrollView *sv;
  NSString *ver;

  binder = [[SSBinder alloc] initWithDelegate: self];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, PW, PH)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                       backing: NSBackingStoreBuffered defer: YES];
  [panel setTitle: @"Filter"];
  [panel setContentView: v];
  [panel setHidesOnDeactivate: NO];
  [panel setFrameAutosaveName: @"SSFilterPanel"];

  /* ScanOmatic style icon strip */
  proto = [[[NSButtonCell alloc] init] autorelease];
  [proto setButtonType: NSOnOffButton];
  [proto setImagePosition: NSImageOnly];
  [proto setBordered: YES];
  strip = [[[NSMatrix alloc] initWithFrame: NSMakeRect(8, 8, n * 52, 52)
                                      mode: NSRadioModeMatrix
                                 prototype: proto
                              numberOfRows: 1 numberOfColumns: n] autorelease];
  [strip setCellSize: NSMakeSize(52, 52)];
  [strip setIntercellSpacing: NSMakeSize(0, 0)];
  for (i = 0; i < n; i++)
    {
      NSButtonCell *cell = [strip cellAtRow: 0 column: i];
      [cell setImage: SSFilterIcon([g objectAtIndex: 2 * i])];
      [cell setTag: i];
      [strip setToolTip: [g objectAtIndex: 2 * i + 1] forCell: cell];
    }
  [strip setTarget: self];
  [strip setAction: @selector(stripClicked:)];
  [v addSubview: strip];

  groupTitle = SSLabel(v, @"", NSMakeRect(8, 66, 300, 18));
  [groupTitle setFont: [NSFont boldSystemFontOfSize: 12]];
  ver = [SSUnpaper version];
  versionLabel = SSSmallLabel(v, ver ? ver : @"unpaper not found - apt install unpaper",
                              NSMakeRect(PW - 220, 70, 212, 14));
  [versionLabel setAlignment: NSRightTextAlignment];

  pageHolder = [[[NSBox alloc] initWithFrame: NSMakeRect(8, 88, PW - 16, 300)] autorelease];
  [(NSBox *)pageHolder setTitlePosition: NSNoTitle];
  [(NSBox *)pageHolder setBorderType: NSBezelBorder];
  [(NSBox *)pageHolder setContentViewMargins: NSMakeSize(0, 0)];
  [v addSubview: pageHolder];
  pageHolder = [(NSBox *)pageHolder contentView];
  for (i = 0; i < n; i++)
    [pageViews addObject: [self pageForGroup: [g objectAtIndex: 2 * i]
                                        size: [pageHolder bounds].size]];

  SSSmallLabel(v, @"Command line:", NSMakeRect(8, 398, 90, 14));
  cmdField = SSField(v, @"", NSMakeRect(8, 414, PW - 96, 22));
  [cmdField setEditable: NO];
  [cmdField setFont: [NSFont userFixedPitchFontOfSize: 10]];
  SSButton(v, @"Copy", NSMakeRect(PW - 84, 413, 76, 24), self, @selector(copyCommand:));

  SSSmallLabel(v, @"Log:", NSMakeRect(8, 442, 60, 14));
  log = SSTextArea(v, NSMakeRect(8, 458, PW - 16, 70), NO, YES);
  sv = [log enclosingScrollView];
  (void)sv;

  presets = SSPopup(v, [NSArray array], NSMakeRect(8, 536, 190, 24), self,
                    @selector(presetChosen:));
  [self reloadPresets];
  SSButton(v, @"Save...", NSMakeRect(204, 536, 70, 24), self, @selector(savePreset:));
  SSButton(v, @"Delete...", NSMakeRect(278, 536, 70, 24), self, @selector(deletePreset:));
  SSButton(v, @"Reset", NSMakeRect(352, 536, 60, 24), self, @selector(reset:));

  autoSwitch = SSSwitch(v, @"Run on every new scan", NSMakeRect(8, 568, 200, 20),
                        self, @selector(autoChanged:));
  [autoSwitch setState: [self autoRun] ? NSOnState : NSOffState];

  SSButton(v, @"Preview", NSMakeRect(PW - 312, 564, 90, 26), self, @selector(preview:));
  SSButton(v, @"Apply to All", NSMakeRect(PW - 216, 564, 100, 26), self, @selector(applyAll:));
  [[SSButton(v, @"Apply", NSMakeRect(PW - 110, 564, 102, 26), self, @selector(apply:))
     cell] setKeyEquivalent: @"\r"];

  [binder setDictionary: settings prefix: @""];
  [cmdField setStringValue: [self commandLine]];
  [self selectGroup: 0];
  [panel center];
}

- (NSPanel *) panel
{
  if (panel == nil)
    [self build];
  return panel;
}

- (void) show: (id)sender
{
  [[self panel] makeKeyAndOrderFront: sender];
}

@end
