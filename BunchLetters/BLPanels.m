#import "BLPanels.h"
#import "BLDocument.h"
#import "BLPagesView.h"
#import "BLStyles.h"
#import "BLFields.h"

static BLPanels *shared = nil;

CGFloat BLUnitFactor(void)
{
  NSString *u = [[NSUserDefaults standardUserDefaults] stringForKey: @"BLUnits"];
  if ([u isEqualToString: @"cm"])
    return 72.0 / 2.54;
  if ([u isEqualToString: @"in"])
    return 72.0;
  return 1.0;
}

NSString *BLUnitName(void)
{
  NSString *u = [[NSUserDefaults standardUserDefaults] stringForKey: @"BLUnits"];
  return [u length] ? u : @"pt";
}

static NSString *fmtUnits(CGFloat pts)
{
  return [NSString stringWithFormat: @"%.4g", (double)(pts / BLUnitFactor())];
}

static NSTextField *lab(NSView *v, NSString *s, NSRect r, NSTextAlignment a)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: s];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setDrawsBackground: NO];
  [f setAlignment: a];
  [f setFont: [NSFont systemFontOfSize: 11]];
  [v addSubview: f];
  return f;
}

static NSTextField *fld(NSView *v, NSRect r)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setFont: [NSFont systemFontOfSize: 11]];
  [v addSubview: f];
  return f;
}

static NSButton *btn(NSView *v, NSString *t, NSRect r, id target, SEL s)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: t];
  [b setTarget: target];
  [b setAction: s];
  [v addSubview: b];
  return b;
}

static NSButton *chk(NSView *v, NSString *t, NSRect r)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: t];
  [b setFont: [NSFont systemFontOfSize: 11]];
  [v addSubview: b];
  return b;
}

static NSBox *box(NSView *v, NSString *t, NSRect r)
{
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: t];
  [b setBorderType: NSGrooveBorder];
  [v addSubview: b];
  return b;
}

static NSMatrix *radios(NSView *v, NSRect r, NSArray *titles)
{
  NSButtonCell *proto = [[[NSButtonCell alloc] init] autorelease];
  NSMatrix *m;
  NSUInteger i;
  [proto setButtonType: NSRadioButton];
  [proto setFont: [NSFont systemFontOfSize: 11]];
  m = [[[NSMatrix alloc] initWithFrame: r mode: NSRadioModeMatrix
                             prototype: proto numberOfRows: [titles count]
                          numberOfColumns: 1] autorelease];
  [m setCellSize: NSMakeSize(NSWidth(r), 18)];
  [m setIntercellSpacing: NSMakeSize(0, 0)];
  for (i = 0; i < [titles count]; i++)
    [[m cellAtRow: i column: 0] setTitle: [titles objectAtIndex: i]];
  [m sizeToCells];
  [m selectCellAtRow: 0 column: 0];
  [[m cellAtRow: 0 column: 0] setState: NSOnState];
  [v addSubview: m];
  return m;
}

static NSPanel *panelNamed(NSString *title, NSSize s)
{
  NSPanel *p = [[NSPanel alloc]
                 initWithContentRect: NSMakeRect(400, 300, s.width, s.height)
                           styleMask: NSTitledWindowMask | NSClosableWindowMask
                             backing: NSBackingStoreBuffered
                               defer: YES];
  [p setTitle: title];
  [p setBecomesKeyOnlyIfNeeded: NO];
  [p setHidesOnDeactivate: YES];
  [p setFloatingPanel: YES];
  return p;
}

static BLDocument *docOrBeep(void)
{
  BLDocument *d = [BLDocument currentDocument];
  if (d == nil)
    NSBeep();
  return d;
}

@interface BLPanels (Private)
- (void) tableViewSelectionDidChange: (NSNotification *)n;
@end

@implementation BLPanels

+ (BLPanels *) sharedPanels
{
  if (shared == nil)
    {
      shared = [BLPanels new];
      [[NSNotificationCenter defaultCenter]
        addObserver: shared selector: @selector(mainChanged:)
               name: NSWindowDidBecomeMainNotification object: nil];
    }
  return shared;
}

- (void) mainChanged: (NSNotification *)n
{
  [self refreshForCurrentDocument];
}

/* ================================================================ */
/* Insert > Date / Time...                                          */

static NSArray *dateFormats(void)
{
  return [NSArray arrayWithObjects: @"%B %e, %Y", @"%e %B %Y",
                  @"%A, %B %e, %Y", @"%a %b %e %Y", @"%Y-%m-%d",
                  @"%m/%d/%Y", @"%d.%m.%Y", @"%H:%M", @"%I:%M %p",
                  @"%Y-%m-%d %H:%M", nil];
}

- (void) showDateTime
{
  if (datePanel == nil)
    {
      NSView *cv;
      NSMutableArray *ex = [NSMutableArray array];
      NSEnumerator *e = [dateFormats() objectEnumerator];
      NSString *f;
      NSCalendarDate *now = [NSCalendarDate calendarDate];
      NSButton *b;

      while ((f = [e nextObject]) != nil)
        [ex addObject: [now descriptionWithCalendarFormat: f]];
      datePanel = panelNamed(@"Date / Time", NSMakeSize(280, 280));
      cv = [datePanel contentView];
      box(cv, @"Format", NSMakeRect(8, 46, 264, 228));
      dateMatrix = radios(cv, NSMakeRect(24, 58, 236, 180), ex);
      btn(cv, @"Cancel", NSMakeRect(96, 10, 80, 26), datePanel,
          @selector(orderOut:));
      b = btn(cv, @"Insert", NSMakeRect(184, 10, 88, 26), self,
              @selector(insertDate:));
      [b setKeyEquivalent: @"\r"];
    }
  else
    {
      /* refresh examples */
      NSCalendarDate *now = [NSCalendarDate calendarDate];
      NSUInteger i;
      for (i = 0; i < [dateFormats() count]; i++)
        [[dateMatrix cellAtRow: i column: 0]
          setTitle: [now descriptionWithCalendarFormat:
                           [dateFormats() objectAtIndex: i]]];
    }
  [datePanel makeKeyAndOrderFront: nil];
}

- (void) insertDate: (id)sender
{
  BLDocument *d = docOrBeep();
  NSString *s;
  if (d == nil)
    return;
  s = [[NSCalendarDate calendarDate] descriptionWithCalendarFormat:
         [dateFormats() objectAtIndex: [dateMatrix selectedRow]]];
  [d insertAttributedString: [[[NSAttributedString alloc]
                                initWithString: s
                                    attributes: [[d textView]
                                                  typingAttributes]]
                               autorelease]];
  [datePanel orderOut: nil];
}

/* ================================================================ */
/* Insert > Page Number...                                          */

- (void) showPageNumber
{
  if (numberPanel == nil)
    {
      NSView *cv;
      NSButton *b;
      numberPanel = panelNamed(@"Page number", NSMakeSize(250, 290));
      cv = [numberPanel contentView];
      box(cv, @"Display format", NSMakeRect(8, 160, 234, 124));
      numberFormat = radios(cv, NSMakeRect(28, 172, 200, 90),
        [NSArray arrayWithObjects: @"1, 2, 3, 4, ...", @"a, b, c, d, ...",
                 @"A, B, C, D, ...", @"i, ii, iii, iv, ...",
                 @"I, II, III, IV, ...", nil]);
      box(cv, @"Field type", NSMakeRect(8, 46, 234, 110));
      numberKind = radios(cv, NSMakeRect(28, 58, 200, 72),
        [NSArray arrayWithObjects: @"Current page", @"First page",
                 @"Last page", @"No. of pages", nil]);
      btn(cv, @"Cancel", NSMakeRect(56, 10, 86, 26), numberPanel,
          @selector(orderOut:));
      b = btn(cv, @"Insert", NSMakeRect(150, 10, 92, 26), self,
              @selector(insertPageNumber:));
      [b setKeyEquivalent: @"\r"];
    }
  [numberPanel makeKeyAndOrderFront: nil];
}

- (void) insertPageNumber: (id)sender
{
  BLDocument *d = docOrBeep();
  if (d == nil)
    return;
  [d insertAttributedString:
       BLPageNumberString([numberFormat selectedRow], [numberKind selectedRow],
                          [[d textView] typingAttributes])];
  [numberPanel orderOut: nil];
}

/* ================================================================ */
/* Display > Show Header / Show Footer                              */

static NSPopUpButton *alignPopup(NSView *v, NSRect r)
{
  NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame: r pullsDown: NO]
                       autorelease];
  [p addItemsWithTitles: [NSArray arrayWithObjects: @"Left", @"Center",
                                  @"Right", nil]];
  [v addSubview: p];
  return p;
}

- (void) showHeaderFooter: (BOOL)footer
{
  if (hfPanel == nil)
    {
      NSView *cv;
      NSButton *b;
      hfPanel = panelNamed(@"Header & Footer", NSMakeSize(380, 270));
      cv = [hfPanel contentView];
      box(cv, @"Header", NSMakeRect(8, 192, 364, 72));
      headerField = fld(cv, NSMakeRect(20, 206, 240, 24));
      headerAlign = alignPopup(cv, NSMakeRect(268, 205, 92, 24));
      box(cv, @"Footer", NSMakeRect(8, 116, 364, 72));
      footerField = fld(cv, NSMakeRect(20, 130, 240, 24));
      footerAlign = alignPopup(cv, NSMakeRect(268, 129, 92, 24));
      hfShow = chk(cv, @"Show header & footer", NSMakeRect(16, 90, 200, 20));
      hfSkipFirst = chk(cv, @"Not on first page", NSMakeRect(16, 68, 170, 20));
      hfMirror = chk(cv, @"Odd/Even (mirror)", NSMakeRect(196, 68, 170, 20));
      lab(cv, @"#p page   #n pages   #d date   #t title",
          NSMakeRect(8, 44, 364, 18), NSCenterTextAlignment);
      btn(cv, @"Revert", NSMakeRect(180, 10, 90, 26), self,
          @selector(refreshForCurrentDocument));
      b = btn(cv, @"Apply", NSMakeRect(278, 10, 94, 26), self,
              @selector(applyHeaderFooter:));
      [b setKeyEquivalent: @"\r"];
    }
  [self refreshForCurrentDocument];
  [hfPanel makeKeyAndOrderFront: nil];
  [hfPanel makeFirstResponder: footer ? footerField : headerField];
}

- (void) applyHeaderFooter: (id)sender
{
  BLDocument *d = docOrBeep();
  if (d == nil)
    return;
  [d setHeaderFooter: [NSDictionary dictionaryWithObjectsAndKeys:
     [headerField stringValue], @"Header",
     [footerField stringValue], @"Footer",
     [NSString stringWithFormat: @"%d", (int)[headerAlign indexOfSelectedItem]],
     @"HeaderAlign",
     [NSString stringWithFormat: @"%d", (int)[footerAlign indexOfSelectedItem]],
     @"FooterAlign",
     [hfShow state] ? @"YES" : @"NO", @"Show",
     [hfSkipFirst state] ? @"YES" : @"NO", @"SkipFirst",
     [hfMirror state] ? @"YES" : @"NO", @"Mirror",
     nil]];
}

/* ================================================================ */
/* Format > Document Layout...                                      */

static NSArray *paperNames(void)
{
  return [NSArray arrayWithObjects: @"A4", @"A5", @"Letter", @"Legal",
                  @"Executive", @"B5", @"Custom", nil];
}

- (void) showDocumentLayout
{
  if (layoutPanel == nil)
    {
      NSView *cv, *c;
      NSBox *b;
      NSButton *ok;

      layoutPanel = panelNamed(@"Document Layout", NSMakeSize(330, 330));
      cv = [layoutPanel contentView];
      b = box(cv, @"Paper", NSMakeRect(8, 176, 314, 148));
      c = [b contentView];
      lab(c, @"Size:", NSMakeRect(0, 98, 80, 18), NSRightTextAlignment);
      paperPopup = [[[NSPopUpButton alloc] initWithFrame:
                                             NSMakeRect(84, 94, 120, 24)
                                               pullsDown: NO] autorelease];
      [paperPopup addItemsWithTitles: paperNames()];
      [paperPopup setTarget: self];
      [paperPopup setAction: @selector(paperChosen:)];
      [c addSubview: paperPopup];
      lab(c, @"Orientation:", NSMakeRect(0, 66, 80, 18), NSRightTextAlignment);
      orientPopup = [[[NSPopUpButton alloc] initWithFrame:
                                              NSMakeRect(84, 62, 120, 24)
                                                pullsDown: NO] autorelease];
      [orientPopup addItemsWithTitles: [NSArray arrayWithObjects:
                                                  @"Portrait", @"Landscape",
                                                nil]];
      [orientPopup setTarget: self];
      [orientPopup setAction: @selector(paperChosen:)];
      [c addSubview: orientPopup];
      lab(c, @"Width:", NSMakeRect(0, 32, 80, 18), NSRightTextAlignment);
      paperW = fld(c, NSMakeRect(84, 30, 70, 22));
      lab(c, @"Height:", NSMakeRect(156, 32, 50, 18), NSRightTextAlignment);
      paperH = fld(c, NSMakeRect(210, 30, 70, 22));
      lab(c, @"Units:", NSMakeRect(0, 4, 80, 18), NSRightTextAlignment);
      unitsPopup = [[[NSPopUpButton alloc] initWithFrame:
                                             NSMakeRect(84, 0, 120, 24)
                                               pullsDown: NO] autorelease];
      [unitsPopup addItemsWithTitles: [NSArray arrayWithObjects:
                                                 @"Points", @"Centimeters",
                                               @"Inches", nil]];
      [unitsPopup setTarget: self];
      [unitsPopup setAction: @selector(unitsChosen:)];
      [c addSubview: unitsPopup];

      b = box(cv, @"Margins", NSMakeRect(8, 46, 314, 124));
      c = [b contentView];
      lab(c, @"Top:", NSMakeRect(60, 72, 50, 18), NSRightTextAlignment);
      marginT = fld(c, NSMakeRect(114, 70, 70, 22));
      lab(c, @"Left:", NSMakeRect(0, 40, 50, 18), NSRightTextAlignment);
      marginL = fld(c, NSMakeRect(54, 38, 70, 22));
      lab(c, @"Right:", NSMakeRect(130, 40, 50, 18), NSRightTextAlignment);
      marginR = fld(c, NSMakeRect(184, 38, 70, 22));
      lab(c, @"Bottom:", NSMakeRect(60, 8, 50, 18), NSRightTextAlignment);
      marginB = fld(c, NSMakeRect(114, 6, 70, 22));

      btn(cv, @"Printer...", NSMakeRect(8, 10, 90, 26), nil,
          @selector(runPageLayout:));
      btn(cv, @"Revert", NSMakeRect(130, 10, 90, 26), self,
          @selector(refreshForCurrentDocument));
      ok = btn(cv, @"OK", NSMakeRect(228, 10, 94, 26), self,
               @selector(applyLayout:));
      [ok setKeyEquivalent: @"\r"];
    }
  [self refreshForCurrentDocument];
  [layoutPanel makeKeyAndOrderFront: nil];
}

- (void) unitsChosen: (id)sender
{
  const char *u[] = { "pt", "cm", "in" };
  /* convert current entries to points with the old unit first */
  CGFloat f = BLUnitFactor();
  CGFloat v[6];
  NSTextField *fs[6];
  int i;
  fs[0] = paperW; fs[1] = paperH; fs[2] = marginL; fs[3] = marginR;
  fs[4] = marginT; fs[5] = marginB;
  for (i = 0; i < 6; i++)
    v[i] = [fs[i] floatValue] * f;
  [[NSUserDefaults standardUserDefaults]
    setObject: [NSString stringWithUTF8String: u[[sender indexOfSelectedItem]]]
       forKey: @"BLUnits"];
  for (i = 0; i < 6; i++)
    [fs[i] setStringValue: fmtUnits(v[i])];
}

- (void) paperChosen: (id)sender
{
  NSString *name = [paperPopup titleOfSelectedItem];
  NSSize s;
  if ([name isEqualToString: @"Custom"])
    return;
  s = BLPaperSize(name);
  if (s.width <= 0)
    return;
  if ([orientPopup indexOfSelectedItem] == 1)
    s = NSMakeSize(s.height, s.width);
  [paperW setStringValue: fmtUnits(s.width)];
  [paperH setStringValue: fmtUnits(s.height)];
}

- (void) applyLayout: (id)sender
{
  BLDocument *d = docOrBeep();
  NSPrintInfo *pi;
  CGFloat f = BLUnitFactor();
  NSSize s;

  if (d == nil)
    return;
  pi = [[[d printInfo] copy] autorelease];
  s = NSMakeSize([paperW floatValue] * f, [paperH floatValue] * f);
  if (s.width < 144 || s.height < 144)
    {
      NSBeep();
      return;
    }
  if (![[paperPopup titleOfSelectedItem] isEqualToString: @"Custom"])
    [[pi dictionary] setObject: [paperPopup titleOfSelectedItem]
                        forKey: NSPrintPaperName];
  [pi setPaperSize: s];
  [pi setOrientation: [orientPopup indexOfSelectedItem] == 1
      ? NSLandscapeOrientation : NSPortraitOrientation];
  [pi setLeftMargin: MAX(0, [marginL floatValue] * f)];
  [pi setRightMargin: MAX(0, [marginR floatValue] * f)];
  [pi setTopMargin: MAX(0, [marginT floatValue] * f)];
  [pi setBottomMargin: MAX(0, [marginB floatValue] * f)];
  if ([pi leftMargin] + [pi rightMargin] > s.width - 72
      || [pi topMargin] + [pi bottomMargin] > s.height - 72)
    {
      NSRunAlertPanel(@"Document Layout",
                      @"The margins leave no room for text.",
                      @"OK", nil, nil);
      return;
    }
  [d setPrintInfo: pi];
  [d updateChangeCount: NSChangeDone];
  [layoutPanel orderOut: nil];
}

/* ================================================================ */
/* Format > Styles... / Change Style...                             */

- (void) showStyles: (BOOL)changeMode
{
  if (stylePanel == nil)
    {
      NSView *cv;
      NSScrollView *sv;
      NSTableColumn *col;
      NSButton *b;

      stylePanel = panelNamed(@"Styles", NSMakeSize(300, 330));
      cv = [stylePanel contentView];
      sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(8, 150, 284, 172)]
             autorelease];
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      styleTable = [[[NSTableView alloc] initWithFrame:
                                           NSMakeRect(0, 0, 266, 172)]
                     autorelease];
      col = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];
      [[col headerCell] setStringValue: @"Style"];
      [col setWidth: 262];
      [col setEditable: NO];
      [styleTable addTableColumn: col];
      [styleTable setDataSource: self];
      [styleTable setDelegate: self];
      [styleTable setTarget: self];
      [styleTable setDoubleAction: @selector(applyStyle:)];
      [sv setDocumentView: styleTable];
      [cv addSubview: sv];

      styleSample = [[[NSTextField alloc] initWithFrame:
                                            NSMakeRect(8, 96, 284, 48)]
                      autorelease];
      [styleSample setEditable: NO];
      [styleSample setSelectable: NO];
      [styleSample setStringValue: @"The quick brown fox"];
      [cv addSubview: styleSample];
      styleInfo = lab(cv, @"", NSMakeRect(8, 74, 284, 18),
                      NSCenterTextAlignment);

      btn(cv, @"Reset to Default", NSMakeRect(8, 42, 140, 26), self,
          @selector(resetStyle:));
      btn(cv, @"Redefine from Selection", NSMakeRect(8, 10, 180, 26),
          self, @selector(redefineStyle:));
      b = btn(cv, @"Apply", NSMakeRect(196, 10, 96, 26), self,
              @selector(applyStyle:));
      [b setKeyEquivalent: @"\r"];
    }
  [styleTable reloadData];
  {
    /* select the style at the insertion point */
    BLDocument *d = [BLDocument currentDocument];
    NSTextView *tv = [d textView];
    if (tv != nil)
      {
        NSDictionary *a = [[tv textStorage] length]
          && [tv selectedRange].location < [[tv textStorage] length]
          ? [[tv textStorage] attributesAtIndex: [tv selectedRange].location
                                 effectiveRange: NULL]
          : [tv typingAttributes];
        NSInteger row = [[BLStyles styleNames]
                          indexOfObject: [BLStyles styleNameForAttributes: a]];
        if (row != NSNotFound)
          [styleTable selectRow: row byExtendingSelection: NO];
      }
  }
  [self tableViewSelectionDidChange: nil];
  [stylePanel setTitle: changeMode ? @"Change Style" : @"Styles"];
  [stylePanel makeKeyAndOrderFront: nil];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return [[BLStyles styleNames] count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  NSString *n = [[BLStyles styleNames] objectAtIndex: row];
  return [BLStyles isRedefined: n] ? [n stringByAppendingString: @"  *"] : n;
}

- (NSString *) selectedStyle
{
  NSInteger r = [styleTable selectedRow];
  if (r < 0)
    return nil;
  return [[BLStyles styleNames] objectAtIndex: r];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  NSString *s = [self selectedStyle];
  NSDictionary *a;
  NSFont *f;
  NSParagraphStyle *p;
  if (s == nil)
    return;
  a = [BLStyles attributesForStyle: s];
  f = [a objectForKey: NSFontAttributeName];
  p = [a objectForKey: NSParagraphStyleAttributeName];
  [styleSample setFont: f];
  [styleSample setAlignment: [p alignment]];
  [styleInfo setStringValue:
     [NSString stringWithFormat: @"%@ %gpt, indent %g/%g, after %g%@",
               [f familyName], (double)[f pointSize],
               (double)[p firstLineHeadIndent], (double)[p headIndent],
               (double)[p paragraphSpacing],
               [BLStyles isRedefined: s] ? @" (redefined)" : @""]];
}

- (void) applyStyle: (id)sender
{
  BLDocument *d = docOrBeep();
  if (d != nil && [self selectedStyle] != nil)
    [d applyStyleNamed: [self selectedStyle]];
}

- (void) redefineStyle: (id)sender
{
  BLDocument *d = docOrBeep();
  NSTextView *tv = [d textView];
  NSString *name = [self selectedStyle];
  NSDictionary *old, *sel;

  if (tv == nil || name == nil)
    return;
  sel = [[tv textStorage] length]
    && [tv selectedRange].location < [[tv textStorage] length]
    ? [[tv textStorage] attributesAtIndex: [tv selectedRange].location
                           effectiveRange: NULL]
    : [tv typingAttributes];
  old = [BLStyles attributesForStyle: name];
  [BLStyles redefineStyle: name fromAttributes: sel];
  [BLStyles restyleParagraphsIn: tv from: old to: name];
  [styleTable reloadData];
  [self tableViewSelectionDidChange: nil];
  [d updateStatus];
}

- (void) resetStyle: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  NSString *name = [self selectedStyle];
  NSDictionary *old;
  if (name == nil)
    return;
  old = [BLStyles attributesForStyle: name];
  [BLStyles resetStyle: name];
  if ([d textView] != nil)
    [BLStyles restyleParagraphsIn: [d textView] from: old to: name];
  [styleTable reloadData];
  [self tableViewSelectionDidChange: nil];
}

/* ================================================================ */

- (void) refreshForCurrentDocument
{
  BLDocument *d = [BLDocument currentDocument];
  if (d == nil)
    return;
  if (hfPanel != nil)
    {
      NSDictionary *hf = [d headerFooter];
      [headerField setStringValue: [hf objectForKey: @"Header"]
                   ? [hf objectForKey: @"Header"] : @""];
      [footerField setStringValue: [hf objectForKey: @"Footer"]
                   ? [hf objectForKey: @"Footer"] : @""];
      [headerAlign selectItemAtIndex: [[hf objectForKey: @"HeaderAlign"]
                                        intValue]];
      [footerAlign selectItemAtIndex: [[hf objectForKey: @"FooterAlign"]
                                        intValue]];
      [hfShow setState: [[hf objectForKey: @"Show"] boolValue]];
      [hfSkipFirst setState: [[hf objectForKey: @"SkipFirst"] boolValue]];
      [hfMirror setState: [[hf objectForKey: @"Mirror"] boolValue]];
    }
  if (layoutPanel != nil)
    {
      NSPrintInfo *pi = [d printInfo];
      NSSize s = [pi paperSize];
      NSString *u = BLUnitName();
      NSInteger idx = [paperNames() indexOfObject: [pi paperName]];
      [paperPopup selectItemAtIndex: idx == NSNotFound
                  ? [paperNames() count] - 1 : idx];
      [orientPopup selectItemAtIndex: s.width > s.height ? 1 : 0];
      [unitsPopup selectItemAtIndex: [u isEqualToString: @"cm"] ? 1
                  : ([u isEqualToString: @"in"] ? 2 : 0)];
      [paperW setStringValue: fmtUnits(s.width)];
      [paperH setStringValue: fmtUnits(s.height)];
      [marginL setStringValue: fmtUnits([pi leftMargin])];
      [marginR setStringValue: fmtUnits([pi rightMargin])];
      [marginT setStringValue: fmtUnits([pi topMargin])];
      [marginB setStringValue: fmtUnits([pi bottomMargin])];
    }
}

@end
