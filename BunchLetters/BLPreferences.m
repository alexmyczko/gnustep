#import "BLPreferences.h"
#import "BLStyles.h"

NSString *BLPreferencesChangedNotification = @"BLPreferencesChanged";

static BLPreferences *shared = nil;

static NSDictionary *factoryDefaults(void)
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
    @"NO", @"BLOpenToolBox",
    @"NO", @"BLOpenInspector",
    @"YES", @"BLCreateNewDocument",
    @"", @"BLStartupDocument",
    @"A4", @"BLPaperName",
    @"YES", @"BLShowRuler",
    @"YES", @"BLPageNumbers",
    @"1.0", @"BLDefaultZoom",
    @"NO", @"BLUndoDisabled",
    @"100", @"BLUndoLevels",
    @"", @"BLFontName",
    @"12", @"BLFontSize",
    @"NO", @"BLAutosave",
    @"5", @"BLAutosaveMinutes",
    nil];
}

static NSTextField *plabel(NSView *v, NSString *s, NSRect r, NSTextAlignment a)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: s];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setDrawsBackground: NO];
  [f setAlignment: a];
  [v addSubview: f];
  return f;
}

static NSButton *pswitch(NSView *v, NSString *s, NSRect r)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: s];
  [v addSubview: b];
  return b;
}

static NSBox *pbox(NSView *v, NSString *title, NSRect r)
{
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setTitlePosition: NSAtTop];
  [b setBorderType: NSGrooveBorder];
  [v addSubview: b];
  return b;
}

/* icons for the pane selector, drawn at run time */
static NSImage *paneIcon(int i)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(28, 28)]
                   autorelease];
  NSBezierPath *p;
  int k;

  [img lockFocus];
  switch (i)
    {
    case 0:                     /* launch: power-on disc */
      [[NSColor colorWithCalibratedRed: 0.15 green: 0.2 blue: 0.6 alpha: 1] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(3, 3, 22, 22)] fill];
      [[NSColor whiteColor] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(9, 7, 10, 14)] stroke];
      NSRectFill(NSMakeRect(13, 11, 2, 12));
      break;
    case 1:                     /* misc: screw */
      [[NSColor grayColor] set];
      NSRectFill(NSMakeRect(4, 11, 20, 6));
      [[NSColor darkGrayColor] set];
      for (k = 6; k < 24; k += 3)
        NSRectFill(NSMakeRect(k, 10, 1, 8));
      [[NSColor blackColor] set];
      NSRectFill(NSMakeRect(2, 8, 4, 12));
      break;
    case 2:                     /* undo / redo arrows */
      [[NSColor colorWithCalibratedRed: 0.15 green: 0.2 blue: 0.6 alpha: 1] set];
      p = [NSBezierPath bezierPath];
      [p setLineWidth: 2.5];
      [p appendBezierPathWithArcWithCenter: NSMakePoint(9, 14) radius: 6
                                startAngle: 90 endAngle: 270];
      [p moveToPoint: NSMakePoint(19, 20)];
      [p appendBezierPathWithArcWithCenter: NSMakePoint(19, 14) radius: 6
                                startAngle: 90 endAngle: -90 clockwise: YES];
      [p moveToPoint: NSMakePoint(9, 20)];
      [p lineToPoint: NSMakePoint(19, 8)];
      [p stroke];
      break;
    case 3:                     /* fonts: big T */
      [@"T" drawAtPoint: NSMakePoint(6, 0)
         withAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
            [BLStyles serifFontOfSize: 26 traits: NSBoldFontMask],
            NSFontAttributeName,
            [NSColor colorWithCalibratedRed: 0.15 green: 0.2 blue: 0.6
                                      alpha: 1],
            NSForegroundColorAttributeName, nil]];
      break;
    case 4:                     /* autosave: hourglass */
      [[NSColor brownColor] set];
      NSRectFill(NSMakeRect(6, 2, 16, 3));
      NSRectFill(NSMakeRect(6, 23, 16, 3));
      p = [NSBezierPath bezierPath];
      [p moveToPoint: NSMakePoint(8, 5)];
      [p lineToPoint: NSMakePoint(20, 23)];
      [p lineToPoint: NSMakePoint(8, 23)];
      [p lineToPoint: NSMakePoint(20, 5)];
      [p closePath];
      [[NSColor colorWithCalibratedRed: 0.95 green: 0.85 blue: 0.6 alpha: 1] set];
      [p fill];
      [[NSColor blackColor] set];
      [p stroke];
      break;
    }
  [img unlockFocus];
  return img;
}

@interface BLPreferences (Private)
- (void) selectPane: (id)sender;
@end

@implementation BLPreferences

+ (void) registerDefaults
{
  [[NSUserDefaults standardUserDefaults] registerDefaults: factoryDefaults()];
}

+ (BLPreferences *) sharedPreferences
{
  if (shared == nil)
    shared = [BLPreferences new];
  return shared;
}

- (void) dealloc
{
  [panel release];
  [paneButtons release];
  [panes release];
  [pendingFont release];
  [super dealloc];
}

/* ---------------------------------------------------------------- */

- (NSView *) launchPane: (NSRect)r
{
  NSView *v = [[[NSView alloc] initWithFrame: r] autorelease];
  NSBox *b;
  NSView *c;
  NSButton *set;

  b = pbox(v, @"When Launched", NSMakeRect(20, 120, r.size.width - 40, 84));
  c = [b contentView];
  openToolBox = pswitch(c, @"Open Tool Box", NSMakeRect(60, 30, 200, 20));
  openInspector = pswitch(c, @"Open Inspector", NSMakeRect(60, 6, 200, 20));

  b = pbox(v, @"Startup Document", NSMakeRect(20, 10, r.size.width - 40, 100));
  c = [b contentView];
  createNew = pswitch(c, @"Create New Document", NSMakeRect(10, 46, 200, 20));
  plabel(c, @"or open:", NSMakeRect(210, 48, 60, 18), NSLeftTextAlignment);
  plabel(c, @"StartUp Document:", NSMakeRect(0, 14, 130, 18),
         NSRightTextAlignment);
  startupDoc = [[[NSTextField alloc] initWithFrame:
                                       NSMakeRect(134, 12, 150, 22)]
                 autorelease];
  [c addSubview: startupDoc];
  set = [[[NSButton alloc] initWithFrame: NSMakeRect(290, 10, 54, 26)]
          autorelease];
  [set setTitle: @"Set..."];
  [set setTarget: self];
  [set setAction: @selector(chooseStartupDocument:)];
  [c addSubview: set];
  return v;
}

- (NSView *) miscPane: (NSRect)r
{
  NSView *v = [[[NSView alloc] initWithFrame: r] autorelease];
  NSBox *b;
  NSView *c;

  b = pbox(v, @"New Documents", NSMakeRect(20, 60, r.size.width - 40, 144));
  c = [b contentView];
  plabel(c, @"Paper:", NSMakeRect(10, 92, 100, 18), NSRightTextAlignment);
  paperPopup = [[[NSPopUpButton alloc] initWithFrame:
                                         NSMakeRect(114, 88, 130, 24)
                                           pullsDown: NO] autorelease];
  [paperPopup addItemsWithTitles: [NSArray arrayWithObjects: @"A4", @"A5",
      @"Letter", @"Legal", @"Executive", @"B5", nil]];
  [c addSubview: paperPopup];
  plabel(c, @"Zoom:", NSMakeRect(10, 60, 100, 18), NSRightTextAlignment);
  zoomPopup = [[[NSPopUpButton alloc] initWithFrame:
                                        NSMakeRect(114, 56, 130, 24)
                                          pullsDown: NO] autorelease];
  [zoomPopup addItemsWithTitles: [NSArray arrayWithObjects: @"50%", @"75%",
      @"100%", @"125%", @"150%", @"200%", nil]];
  [c addSubview: zoomPopup];
  showRuler = pswitch(c, @"Show ruler", NSMakeRect(114, 28, 200, 20));
  pageNumbers = pswitch(c, @"Show page numbers", NSMakeRect(114, 4, 200, 20));
  return v;
}

- (NSView *) undoPane: (NSRect)r
{
  NSView *v = [[[NSView alloc] initWithFrame: r] autorelease];
  NSBox *b = pbox(v, @"Undo / Redo", NSMakeRect(20, 100, r.size.width - 40,
                                                104));
  NSView *c = [b contentView];
  undoEnabled = pswitch(c, @"Enable undo", NSMakeRect(60, 50, 200, 20));
  plabel(c, @"Levels of undo:", NSMakeRect(10, 16, 150, 18),
         NSRightTextAlignment);
  undoLevels = [[[NSTextField alloc] initWithFrame:
                                       NSMakeRect(164, 14, 60, 22)]
                 autorelease];
  [c addSubview: undoLevels];
  plabel(v, @"0 = unlimited. Applies to documents opened from now on.",
         NSMakeRect(20, 70, r.size.width - 40, 18), NSCenterTextAlignment);
  return v;
}

- (NSView *) fontsPane: (NSRect)r
{
  NSView *v = [[[NSView alloc] initWithFrame: r] autorelease];
  NSBox *b = pbox(v, @"Default Font (style \"Normal\")",
                  NSMakeRect(20, 80, r.size.width - 40, 124));
  NSView *c = [b contentView];
  NSButton *set;

  fontSample = [[[NSTextField alloc] initWithFrame:
                                       NSMakeRect(10, 40, r.size.width - 64,
                                                  50)] autorelease];
  [fontSample setEditable: NO];
  [fontSample setSelectable: NO];
  [fontSample setAlignment: NSCenterTextAlignment];
  [c addSubview: fontSample];
  set = [[[NSButton alloc] initWithFrame: NSMakeRect(110, 4, 120, 26)]
          autorelease];
  [set setTitle: @"Set Font..."];
  [set setTarget: self];
  [set setAction: @selector(chooseFont:)];
  [c addSubview: set];
  plabel(v, @"Headings and other styles are derived from this size.",
         NSMakeRect(20, 50, r.size.width - 40, 18), NSCenterTextAlignment);
  return v;
}

- (NSView *) autosavePane: (NSRect)r
{
  NSView *v = [[[NSView alloc] initWithFrame: r] autorelease];
  NSBox *b = pbox(v, @"Autosave", NSMakeRect(20, 100, r.size.width - 40, 104));
  NSView *c = [b contentView];
  autosave = pswitch(c, @"Save edited documents automatically",
                     NSMakeRect(30, 50, 300, 20));
  plabel(c, @"every", NSMakeRect(30, 16, 60, 18), NSRightTextAlignment);
  autosaveMinutes = [[[NSTextField alloc] initWithFrame:
                                            NSMakeRect(94, 14, 50, 22)]
                      autorelease];
  [c addSubview: autosaveMinutes];
  plabel(c, @"minutes", NSMakeRect(150, 16, 80, 18), NSLeftTextAlignment);
  plabel(v, @"Untitled documents are never autosaved.",
         NSMakeRect(20, 70, r.size.width - 40, 18), NSCenterTextAlignment);
  return v;
}

- (void) buildPanel
{
  const char *names[] = { "Launch", "Misc", "Undo/Redo", "Fonts", "Autosave" };
  NSView *cv;
  NSRect pr;
  NSButton *b;
  int i;

  panel = [[NSPanel alloc]
            initWithContentRect: NSMakeRect(300, 200, 400, 400)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: YES];
  [panel setTitle: @"Preferences"];
  [panel setDelegate: self];
  cv = [panel contentView];

  paneButtons = [NSMutableArray new];
  for (i = 0; i < 5; i++)
    {
      b = [[[NSButton alloc] initWithFrame:
                               NSMakeRect(i * 80, 340, 80, 60)] autorelease];
      [b setButtonType: NSOnOffButton];
      [b setTitle: [NSString stringWithUTF8String: names[i]]];
      [b setImage: paneIcon(i)];
      [b setImagePosition: NSImageAbove];
      [b setFont: [NSFont systemFontOfSize: 10]];
      [b setTag: i];
      [b setTarget: self];
      [b setAction: @selector(selectPane:)];
      [cv addSubview: b];
      [paneButtons addObject: b];
    }

  paneBox = [[[NSBox alloc] initWithFrame: NSMakeRect(0, 50, 400, 288)]
              autorelease];
  [paneBox setTitlePosition: NSNoTitle];
  [paneBox setBorderType: NSNoBorder];
  [paneBox setContentViewMargins: NSZeroSize];
  [cv addSubview: paneBox];

  pr = NSMakeRect(0, 0, 400, 288);
  panes = [[NSMutableArray alloc] initWithObjects:
                                    [self launchPane: pr], [self miscPane: pr],
                                  [self undoPane: pr], [self fontsPane: pr],
                                  [self autosavePane: pr], nil];

  b = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 10, 110, 28)]
        autorelease];
  [b setTitle: @"Set Default"];
  [b setTarget: self];
  [b setAction: @selector(setDefault:)];
  [cv addSubview: b];
  b = [[[NSButton alloc] initWithFrame: NSMakeRect(146, 10, 110, 28)]
        autorelease];
  [b setTitle: @"Revert"];
  [b setTarget: self];
  [b setAction: @selector(revert:)];
  [cv addSubview: b];
  b = [[[NSButton alloc] initWithFrame: NSMakeRect(280, 10, 110, 28)]
        autorelease];
  [b setTitle: @"OK"];
  [b setImage: [NSImage imageNamed: @"common_ret"]];
  [b setImagePosition: NSImageRight];
  [b setKeyEquivalent: @"\r"];
  [b setTarget: self];
  [b setAction: @selector(ok:)];
  [cv addSubview: b];

  [self selectPane: [paneButtons objectAtIndex: 0]];
}

- (void) selectPane: (id)sender
{
  int idx = [sender tag];
  NSUInteger i;
  for (i = 0; i < [paneButtons count]; i++)
    [[paneButtons objectAtIndex: i] setState: (i == (NSUInteger)idx)
                                    ? NSOnState : NSOffState];
  [paneBox setContentView: [panes objectAtIndex: idx]];
  [panel setTitle: [NSString stringWithFormat: @"Preferences (%@)",
                             [sender title]]];
}

/* ---------------------------------------------------------------- */
/* load / store                                                      */

- (void) showFont: (NSFont *)f
{
  ASSIGN(pendingFont, f);
  [fontSample setFont: [NSFont fontWithName: [f fontName]
                                       size: MIN([f pointSize], 24)]];
  [fontSample setStringValue: [NSString stringWithFormat: @"%@ %g pt",
                                        [f displayName],
                                        (double)[f pointSize]]];
}

- (void) loadFrom: (NSDictionary *)d
{
  NSString *zoom;
  NSFont *f;

  [openToolBox setState: [[d objectForKey: @"BLOpenToolBox"] boolValue]];
  [openInspector setState: [[d objectForKey: @"BLOpenInspector"] boolValue]];
  [createNew setState: [[d objectForKey: @"BLCreateNewDocument"] boolValue]];
  [startupDoc setStringValue: [d objectForKey: @"BLStartupDocument"]
              ? [d objectForKey: @"BLStartupDocument"] : @""];
  if ([paperPopup indexOfItemWithTitle: [d objectForKey: @"BLPaperName"]] >= 0)
    [paperPopup selectItemWithTitle: [d objectForKey: @"BLPaperName"]];
  zoom = [NSString stringWithFormat: @"%d%%",
                   (int)floor([[d objectForKey: @"BLDefaultZoom"] floatValue]
                              * 100 + 0.5)];
  if ([zoomPopup indexOfItemWithTitle: zoom] >= 0)
    [zoomPopup selectItemWithTitle: zoom];
  else
    [zoomPopup selectItemWithTitle: @"100%"];
  [showRuler setState: [[d objectForKey: @"BLShowRuler"] boolValue]];
  [pageNumbers setState: [[d objectForKey: @"BLPageNumbers"] boolValue]];
  [undoEnabled setState: ![[d objectForKey: @"BLUndoDisabled"] boolValue]];
  [undoLevels setIntValue: [[d objectForKey: @"BLUndoLevels"] intValue]];
  [autosave setState: [[d objectForKey: @"BLAutosave"] boolValue]];
  [autosaveMinutes setIntValue: [[d objectForKey: @"BLAutosaveMinutes"]
                                  intValue]];

  f = nil;
  if ([[d objectForKey: @"BLFontName"] length])
    f = [NSFont fontWithName: [d objectForKey: @"BLFontName"]
                        size: [[d objectForKey: @"BLFontSize"] floatValue]];
  if (f == nil)
    f = [BLStyles serifFontOfSize: [[d objectForKey: @"BLFontSize"] floatValue]
                    > 3 ? [[d objectForKey: @"BLFontSize"] floatValue] : 12
                           traits: 0];
  [self showFont: f];
}

- (NSDictionary *) currentDefaults
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSEnumerator *e = [factoryDefaults() keyEnumerator];
  NSString *k;
  while ((k = [e nextObject]) != nil)
    {
      id v = [ud objectForKey: k];
      if (v != nil)
        [d setObject: [v description] forKey: k];
    }
  return d;
}

- (void) store
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  int mins = [autosaveMinutes intValue];

  [ud setBool: [openToolBox state] forKey: @"BLOpenToolBox"];
  [ud setBool: [openInspector state] forKey: @"BLOpenInspector"];
  [ud setBool: [createNew state] forKey: @"BLCreateNewDocument"];
  [ud setObject: [startupDoc stringValue] forKey: @"BLStartupDocument"];
  [ud setObject: [paperPopup titleOfSelectedItem] forKey: @"BLPaperName"];
  [ud setFloat: [[zoomPopup titleOfSelectedItem] floatValue] / 100.0
        forKey: @"BLDefaultZoom"];
  [ud setBool: [showRuler state] forKey: @"BLShowRuler"];
  [ud setBool: [pageNumbers state] forKey: @"BLPageNumbers"];
  [ud setBool: ![undoEnabled state] forKey: @"BLUndoDisabled"];
  [ud setInteger: MAX(0, [undoLevels intValue]) forKey: @"BLUndoLevels"];
  [ud setBool: [autosave state] forKey: @"BLAutosave"];
  [ud setInteger: mins < 1 ? 1 : mins forKey: @"BLAutosaveMinutes"];
  if (pendingFont != nil)
    {
      [ud setObject: [pendingFont fontName] forKey: @"BLFontName"];
      [ud setFloat: [pendingFont pointSize] forKey: @"BLFontSize"];
    }
  [ud synchronize];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: BLPreferencesChangedNotification object: self];
}

/* ---------------------------------------------------------------- */
/* actions                                                           */

- (void) show
{
  if (panel == nil)
    [self buildPanel];
  [self loadFrom: [self currentDefaults]];
  [panel center];
  [panel makeKeyAndOrderFront: nil];
}

- (void) setDefault: (id)sender
{
  [self loadFrom: factoryDefaults()];
}

- (void) revert: (id)sender
{
  [self loadFrom: [self currentDefaults]];
}

- (void) ok: (id)sender
{
  [self store];
  [panel orderOut: nil];
}

- (void) chooseStartupDocument: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  [op setTitle: @"StartUp Document"];
  if ([op runModalForTypes: [NSArray arrayWithObjects: @"rtfd", @"rtf",
                                     @"txt", nil]] == NSOKButton)
    [startupDoc setStringValue: [op filename]];
}

- (void) chooseFont: (id)sender
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  [panel makeFirstResponder: nil];
  [fm setSelectedFont: pendingFont isMultiple: NO];
  [fm orderFrontFontPanel: self];
}

/* the font panel sends changeFont: up the responder chain; the panel's
 * delegate (us) gets it when the Preferences panel is key */
- (void) changeFont: (id)sender
{
  NSFont *f = [sender convertFont: pendingFont ? pendingFont
                         : [NSFont userFontOfSize: 12]];
  if (f != nil)
    [self showFont: f];
}

@end
