#import "BLInspector.h"
#import "BLDocument.h"
#import "BLPagesView.h"
#import "BLStyles.h"
#import "BLPanels.h"

static BLInspector *shared = nil;

static NSTextField *ilabel(NSView *v, NSString *s, NSRect r)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: s];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setDrawsBackground: NO];
  [f setAlignment: NSRightTextAlignment];
  [f setFont: [NSFont systemFontOfSize: 11]];
  [v addSubview: f];
  return f;
}

static NSTextField *ifield(NSView *v, NSRect r, id target)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setFont: [NSFont systemFontOfSize: 11]];
  [f setTarget: target];
  [f setAction: @selector(apply:)];
  [v addSubview: f];
  return f;
}

static NSButton *ibox(NSView *v, NSString *t, NSRect r, id target)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: t];
  [b setFont: [NSFont systemFontOfSize: 11]];
  [b setTarget: target];
  [b setAction: @selector(apply:)];
  [v addSubview: b];
  return b;
}

static NSButton *ibutton(NSView *v, NSString *t, NSRect r, id target, SEL s)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: t];
  [b setTarget: target];
  [b setAction: s];
  [v addSubview: b];
  return b;
}

@interface BLInspector (Private)
- (void) refreshTabs: (NSParagraphStyle *)p;
- (void) tabPicked: (id)sender;
@end

@implementation BLInspector

+ (BLInspector *) sharedInspector
{
  if (shared == nil)
    shared = [BLInspector new];
  return shared;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [panel release];
  [super dealloc];
}

- (NSView *) paragraphView
{
  NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 270, 300)]
                autorelease];
  CGFloat y = 262;

  ilabel(v, @"Alignment:", NSMakeRect(4, y + 2, 100, 18));
  alignPopup = [[[NSPopUpButton alloc] initWithFrame:
                                         NSMakeRect(108, y, 140, 24)
                                           pullsDown: NO] autorelease];
  [alignPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Left",
      @"Right", @"Center", @"Justified", @"Natural", nil]];
  [alignPopup setTarget: self];
  [alignPopup setAction: @selector(apply:)];
  [v addSubview: alignPopup];
  y -= 32;
  ilabel(v, @"Line spacing:", NSMakeRect(4, y + 2, 100, 18));
  lineHeightPopup = [[[NSPopUpButton alloc]
                       initWithFrame: NSMakeRect(108, y, 90, 24)
                           pullsDown: NO] autorelease];
  [lineHeightPopup addItemsWithTitles: [NSArray arrayWithObjects:
      @"Single", @"1.5", @"Double", nil]];
  [lineHeightPopup setTarget: self];
  [lineHeightPopup setAction: @selector(apply:)];
  [v addSubview: lineHeightPopup];
  y -= 28;
  ilabel(v, @"Extra leading:", NSMakeRect(4, y + 2, 100, 18));
  lineSpacing = ifield(v, NSMakeRect(108, y, 60, 22), self);
  ilabel(v, @"pt", NSMakeRect(170, y + 2, 16, 18));
  y -= 28;
  ilabel(v, @"Space before:", NSMakeRect(4, y + 2, 100, 18));
  spaceBefore = ifield(v, NSMakeRect(108, y, 60, 22), self);
  ilabel(v, @"pt", NSMakeRect(170, y + 2, 16, 18));
  y -= 28;
  ilabel(v, @"Space after:", NSMakeRect(4, y + 2, 100, 18));
  spaceAfter = ifield(v, NSMakeRect(108, y, 60, 22), self);
  ilabel(v, @"pt", NSMakeRect(170, y + 2, 16, 18));
  y -= 36;
  ilabel(v, @"First line:", NSMakeRect(4, y + 2, 100, 18));
  firstIndent = ifield(v, NSMakeRect(108, y, 60, 22), self);
  unitLabels[0] = ilabel(v, @"pt", NSMakeRect(170, y + 2, 20, 18));
  y -= 28;
  ilabel(v, @"Left indent:", NSMakeRect(4, y + 2, 100, 18));
  leftIndent = ifield(v, NSMakeRect(108, y, 60, 22), self);
  unitLabels[1] = ilabel(v, @"pt", NSMakeRect(170, y + 2, 20, 18));
  y -= 28;
  ilabel(v, @"Right indent:", NSMakeRect(4, y + 2, 100, 18));
  rightIndent = ifield(v, NSMakeRect(108, y, 60, 22), self);
  unitLabels[2] = ilabel(v, @"pt", NSMakeRect(170, y + 2, 20, 18));
  y -= 32;
  ilabel(v, @"Indent units:", NSMakeRect(4, y + 2, 100, 18));
  unitsPopup = [[[NSPopUpButton alloc] initWithFrame:
                                         NSMakeRect(108, y, 120, 24)
                                           pullsDown: NO] autorelease];
  [unitsPopup addItemsWithTitles: [NSArray arrayWithObjects: @"Points",
      @"Centimeters", @"Inches", nil]];
  [unitsPopup setTarget: self];
  [unitsPopup setAction: @selector(unitsChosen:)];
  [v addSubview: unitsPopup];
  return v;
}

- (NSView *) characterView
{
  NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 270, 300)]
                autorelease];
  CGFloat y = 250;
  NSArray *fams = [[[NSFontManager sharedFontManager] availableFontFamilies]
                    sortedArrayUsingSelector: @selector(compare:)];

  ilabel(v, @"Family:", NSMakeRect(4, y + 2, 60, 18));
  familyPopup = [[[NSPopUpButton alloc] initWithFrame:
                                          NSMakeRect(68, y, 190, 24)
                                            pullsDown: NO] autorelease];
  [familyPopup addItemsWithTitles: fams];
  [familyPopup setTarget: self];
  [familyPopup setAction: @selector(apply:)];
  [v addSubview: familyPopup];
  y -= 30;
  ilabel(v, @"Size:", NSMakeRect(4, y + 2, 60, 18));
  sizeField = ifield(v, NSMakeRect(68, y, 60, 22), self);
  ilabel(v, @"pt", NSMakeRect(130, y + 2, 16, 18));
  y -= 30;
  boldBox = ibox(v, @"Bold", NSMakeRect(68, y, 90, 20), self);
  italicBox = ibox(v, @"Italic", NSMakeRect(160, y, 90, 20), self);
  y -= 24;
  underlineBox = ibox(v, @"Underline", NSMakeRect(68, y, 90, 20), self);
  strikeBox = ibox(v, @"Strike", NSMakeRect(160, y, 90, 20), self);
  y -= 30;
  ilabel(v, @"Baseline:", NSMakeRect(4, y + 2, 60, 18));
  baselinePopup = [[[NSPopUpButton alloc] initWithFrame:
                                            NSMakeRect(68, y, 130, 24)
                                              pullsDown: NO] autorelease];
  [baselinePopup addItemsWithTitles: [NSArray arrayWithObjects: @"Normal",
      @"Superscript", @"Subscript", nil]];
  [baselinePopup setTarget: self];
  [baselinePopup setAction: @selector(apply:)];
  [v addSubview: baselinePopup];
  y -= 40;
  ilabel(v, @"Color:", NSMakeRect(4, y + 8, 60, 18));
  textColor = [[[NSColorWell alloc] initWithFrame:
                                      NSMakeRect(68, y, 52, 32)] autorelease];
  [textColor setTarget: self];
  [textColor setAction: @selector(apply:)];
  [v addSubview: textColor];
  y -= 40;
  highlightBox = ibox(v, @"Highlight", NSMakeRect(4, y + 6, 70, 20), self);
  highlightColor = [[[NSColorWell alloc] initWithFrame:
                                           NSMakeRect(78, y, 52, 32)]
                     autorelease];
  [highlightColor setColor: [NSColor yellowColor]];
  [highlightColor setTarget: self];
  [highlightColor setAction: @selector(apply:)];
  [v addSubview: highlightColor];
  return v;
}

- (NSView *) tabsView
{
  NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 270, 300)]
                autorelease];
  CGFloat y = 262;
  NSButton *b;

  ilabel(v, @"Tab stops:", NSMakeRect(4, y + 2, 80, 18));
  tabList = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(88, y, 170, 24)
                                        pullsDown: NO] autorelease];
  [tabList setTarget: self];
  [tabList setAction: @selector(tabPicked:)];
  [v addSubview: tabList];
  y -= 40;
  ilabel(v, @"Location:", NSMakeRect(4, y + 2, 80, 18));
  tabLocation = [[[NSTextField alloc] initWithFrame:
                                        NSMakeRect(88, y, 70, 22)]
                  autorelease];
  [v addSubview: tabLocation];
  y -= 30;
  ilabel(v, @"Type:", NSMakeRect(4, y + 2, 80, 18));
  tabType = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(88, y, 120, 24)
                                        pullsDown: NO] autorelease];
  [tabType addItemsWithTitles: [NSArray arrayWithObjects: @"Left", @"Right",
                                        @"Center", @"Decimal", nil]];
  [v addSubview: tabType];
  y -= 40;
  b = ibutton(v, @"Add / Set", NSMakeRect(8, y, 80, 26), self,
              @selector(addTab:));
  ibutton(v, @"Remove", NSMakeRect(94, y, 80, 26), self,
          @selector(removeTab:));
  ibutton(v, @"Clear All", NSMakeRect(180, y, 80, 26), self,
          @selector(clearTabs:));
  (void)b;
  y -= 40;
  ilabel(v, @"Units: see Paragraph tab.", NSMakeRect(4, y, 250, 18));
  return v;
}

- (NSView *) documentView
{
  NSView *v = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 270, 300)]
                autorelease];
  statsField = [[[NSTextField alloc] initWithFrame:
                                       NSMakeRect(8, 50, 254, 220)]
                 autorelease];
  [statsField setEditable: NO];
  [statsField setSelectable: YES];
  [statsField setBezeled: NO];
  [statsField setDrawsBackground: NO];
  [statsField setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [v addSubview: statsField];
  ibutton(v, @"Page Layout...", NSMakeRect(8, 12, 120, 26),
          nil, @selector(runPageLayout:));
  ibutton(v, @"Update", NSMakeRect(170, 12, 90, 26),
          self, @selector(refresh));
  return v;
}

- (NSPanel *) panel
{
  if (panel == nil)
    {
      NSTabViewItem *it;
      NSRect cr = NSMakeRect(0, 0, 330, 420);
      NSButton *b;

      panel = [[NSPanel alloc]
                initWithContentRect: NSMakeRect(760, 300, 330, 420)
                          styleMask: NSTitledWindowMask | NSClosableWindowMask
                                     | NSUtilityWindowMask
                            backing: NSBackingStoreBuffered
                              defer: YES];
      [panel setTitle: @"Inspector"];
      [panel setFloatingPanel: YES];
      [panel setBecomesKeyOnlyIfNeeded: YES];
      [panel setHidesOnDeactivate: YES];
      [panel setFrameAutosaveName: @"BLInspector"];

      tabs = [[[NSTabView alloc] initWithFrame:
                                   NSMakeRect(4, 44, cr.size.width - 8,
                                              cr.size.height - 48)]
               autorelease];
      it = [[[NSTabViewItem alloc] initWithIdentifier: @"para"] autorelease];
      [it setLabel: @"Paragraph"];
      [it setView: [self paragraphView]];
      [tabs addTabViewItem: it];
      it = [[[NSTabViewItem alloc] initWithIdentifier: @"char"] autorelease];
      [it setLabel: @"Character"];
      [it setView: [self characterView]];
      [tabs addTabViewItem: it];
      it = [[[NSTabViewItem alloc] initWithIdentifier: @"tabs"] autorelease];
      [it setLabel: @"Tabs"];
      [it setView: [self tabsView]];
      [tabs addTabViewItem: it];
      it = [[[NSTabViewItem alloc] initWithIdentifier: @"doc"] autorelease];
      [it setLabel: @"Statistics"];
      [it setView: [self documentView]];
      [tabs addTabViewItem: it];
      [tabs setDelegate: self];
      [[panel contentView] addSubview: tabs];

      b = ibutton([panel contentView], @"Revert",
                  NSMakeRect(140, 8, 86, 28), self, @selector(refresh));
      b = ibutton([panel contentView], @"Apply",
                  NSMakeRect(234, 8, 86, 28), self, @selector(apply:));
      [b setKeyEquivalent: @"\r"];

      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(changed:)
               name: NSTextViewDidChangeSelectionNotification object: nil];
      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(changed:)
               name: NSWindowDidBecomeMainNotification object: nil];
      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(changed:)
               name: BLPagesViewDidPaginateNotification object: nil];
    }
  return panel;
}

- (void) show
{
  [[self panel] orderFront: nil];
  [self refresh];
}

- (void) changed: (NSNotification *)n
{
  if ([panel isVisible])
    {
      [NSObject cancelPreviousPerformRequestsWithTarget: self
                                               selector: @selector(refresh)
                                                 object: nil];
      [self performSelector: @selector(refresh) withObject: nil
                 afterDelay: 0.05];
    }
}

- (void) tabView: (NSTabView *)tv didSelectTabViewItem: (NSTabViewItem *)it
{
  [self refresh];
}

/* attributes at the start of the selection */
static NSDictionary *currentAttributes(NSTextView *tv)
{
  NSTextStorage *ts = [tv textStorage];
  NSRange sel = [tv selectedRange];
  if (sel.length > 0 && sel.location < [ts length])
    return [ts attributesAtIndex: sel.location effectiveRange: NULL];
  return [tv typingAttributes];
}

- (void) refreshStats: (BLDocument *)d
{
  NSString *s = [[d textStorage] string];
  NSUInteger chars = [s length], words = 0, paras = 0, lines = 0, i;
  BOOL inWord = NO;
  NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  NSPrintInfo *pi = [d printInfo];
  NSLayoutManager *lm = [[[d pagesView] firstTextView] layoutManager];
  NSUInteger g, ng = [lm numberOfGlyphs];
  NSRange sel = [[d textView] selectedRange];

  for (i = 0; i < chars; i++)
    {
      unichar c = [s characterAtIndex: i];
      BOOL w = ![ws characterIsMember: c] && c != NSAttachmentCharacter;
      if (w && !inWord)
        words++;
      inWord = w;
      if (c == '\n')
        paras++;
    }
  if (chars > 0 && [s characterAtIndex: chars - 1] != '\n')
    paras++;
  for (g = 0; g < ng; lines++)
    {
      NSRange r;
      [lm lineFragmentRectForGlyphAtIndex: g effectiveRange: &r];
      if (r.length == 0)
        break;
      g = NSMaxRange(r);
    }

  [statsField setStringValue:
     [NSString stringWithFormat:
        @"File:\n  %@\n\n"
        @"Characters:  %lu\nWords:       %lu\nLines:       %lu\n"
        @"Paragraphs:  %lu\nPages:       %lu\n\n"
        @"Selection:   %lu chars\n\n"
        @"Paper:       %.0f x %.0f pt\nMargins:     %.0f %.0f %.0f %.0f",
      [d fileName] ? [[d fileName] stringByAbbreviatingWithTildeInPath]
                   : @"(not saved)",
      (unsigned long)chars, (unsigned long)words, (unsigned long)lines,
      (unsigned long)paras, (unsigned long)[[d pagesView] pageCount],
      (unsigned long)sel.length,
      [pi paperSize].width, [pi paperSize].height,
      [pi leftMargin], [pi rightMargin], [pi topMargin], [pi bottomMargin]]];
}

- (void) refresh
{
  BLDocument *d = [BLDocument currentDocument];
  NSTextView *tv = [d textView];
  NSDictionary *a;
  NSParagraphStyle *p;
  NSFont *f;
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFontTraitMask t;
  NSColor *c;
  int base;
  CGFloat mult;

  if (panel == nil || tv == nil)
    return;
  a = currentAttributes(tv);
  p = [a objectForKey: NSParagraphStyleAttributeName];
  if (p == nil)
    p = [NSParagraphStyle defaultParagraphStyle];
  f = [a objectForKey: NSFontAttributeName];
  if (f == nil)
    f = [BLStyles defaultFont];

  /* paragraph */
  switch ([p alignment])
    {
    case NSLeftTextAlignment: [alignPopup selectItemAtIndex: 0]; break;
    case NSRightTextAlignment: [alignPopup selectItemAtIndex: 1]; break;
    case NSCenterTextAlignment: [alignPopup selectItemAtIndex: 2]; break;
    case NSJustifiedTextAlignment: [alignPopup selectItemAtIndex: 3]; break;
    default: [alignPopup selectItemAtIndex: 4]; break;
    }
  mult = [p lineHeightMultiple];
  [lineHeightPopup selectItemAtIndex: mult >= 1.9 ? 2 : (mult >= 1.4 ? 1 : 0)];
  [lineSpacing setFloatValue: [p lineSpacing]];
  [spaceBefore setFloatValue: [p paragraphSpacingBefore]];
  [spaceAfter setFloatValue: [p paragraphSpacing]];
  {
    CGFloat uf = BLUnitFactor();
    NSString *u = BLUnitName();
    int k;
    [firstIndent setStringValue: [NSString stringWithFormat: @"%.4g",
                                           (double)([p firstLineHeadIndent] / uf)]];
    [leftIndent setStringValue: [NSString stringWithFormat: @"%.4g",
                                          (double)([p headIndent] / uf)]];
    [rightIndent setStringValue: [NSString stringWithFormat: @"%.4g",
        (double)(([p tailIndent] <= 0 ? -[p tailIndent] : 0) / uf)]];
    for (k = 0; k < 3; k++)
      [unitLabels[k] setStringValue: u];
    [unitsPopup selectItemAtIndex: [u isEqualToString: @"cm"] ? 1
                : ([u isEqualToString: @"in"] ? 2 : 0)];
    [self refreshTabs: p];
  }

  /* character */
  t = [fm traitsOfFont: f];
  if ([familyPopup indexOfItemWithTitle: [f familyName]] < 0)
    [familyPopup addItemWithTitle: [f familyName]];
  [familyPopup selectItemWithTitle: [f familyName]];
  [sizeField setFloatValue: [f pointSize]];
  [boldBox setState: (t & NSBoldFontMask) ? NSOnState : NSOffState];
  [italicBox setState: (t & NSItalicFontMask) ? NSOnState : NSOffState];
  [underlineBox setState: [[a objectForKey: NSUnderlineStyleAttributeName]
                            intValue] ? NSOnState : NSOffState];
  [strikeBox setState: [[a objectForKey: NSStrikethroughStyleAttributeName]
                         intValue] ? NSOnState : NSOffState];
  base = [[a objectForKey: NSSuperscriptAttributeName] intValue];
  [baselinePopup selectItemAtIndex: base > 0 ? 1 : (base < 0 ? 2 : 0)];
  c = [a objectForKey: NSForegroundColorAttributeName];
  [textColor setColor: c ? c : [NSColor blackColor]];
  c = [a objectForKey: NSBackgroundColorAttributeName];
  [highlightBox setState: c ? NSOnState : NSOffState];
  if (c != nil)
    [highlightColor setColor: c];

  [self refreshStats: d];
}

- (void) applyParagraph: (NSTextView *)tv
{
  NSTextStorage *ts = [tv textStorage];
  NSRange r = [[ts string] paragraphRangeForRange: [tv selectedRange]];
  NSTextAlignment al[] = { NSLeftTextAlignment, NSRightTextAlignment,
                           NSCenterTextAlignment, NSJustifiedTextAlignment,
                           NSNaturalTextAlignment };
  CGFloat mults[] = { 1.0, 1.5, 2.0 };
  CGFloat uf = BLUnitFactor();
  NSUInteger loc;

#define SETP(p) do { \
    [p setAlignment: al[[alignPopup indexOfSelectedItem]]]; \
    [p setLineHeightMultiple: mults[[lineHeightPopup indexOfSelectedItem]]]; \
    [p setLineSpacing: MAX(0, [lineSpacing floatValue])]; \
    [p setParagraphSpacingBefore: MAX(0, [spaceBefore floatValue])]; \
    [p setParagraphSpacing: MAX(0, [spaceAfter floatValue])]; \
    [p setFirstLineHeadIndent: MAX(0, [firstIndent floatValue] * uf)]; \
    [p setHeadIndent: MAX(0, [leftIndent floatValue] * uf)]; \
    [p setTailIndent: -MAX(0, [rightIndent floatValue] * uf)]; \
  } while (0)

  if (r.length == 0)
    {
      NSMutableDictionary *ta = [[[tv typingAttributes] mutableCopy]
                                  autorelease];
      NSMutableParagraphStyle *p = [[[ta objectForKey:
                                         NSParagraphStyleAttributeName]
                                      mutableCopy] autorelease];
      if (p == nil)
        p = [[NSMutableParagraphStyle new] autorelease];
      SETP(p);
      [ta setObject: p forKey: NSParagraphStyleAttributeName];
      [tv setTypingAttributes: ta];
      return;
    }
  if (![tv shouldChangeTextInRange: r replacementString: nil])
    return;
  [ts beginEditing];
  loc = r.location;
  while (loc < NSMaxRange(r))
    {
      NSRange eff;
      NSParagraphStyle *old = [ts attribute: NSParagraphStyleAttributeName
                                    atIndex: loc
                      longestEffectiveRange: &eff
                                    inRange: r];
      NSMutableParagraphStyle *p = old ? [[old mutableCopy] autorelease]
        : [[NSMutableParagraphStyle new] autorelease];
      SETP(p);
      [ts addAttribute: NSParagraphStyleAttributeName value: p range: eff];
      [ts removeAttribute: BLStyleAttributeName range: eff];
      loc = NSMaxRange(eff);
    }
  [ts endEditing];
  [tv didChangeText];
#undef SETP
}

- (NSDictionary *) characterChangesFromFont: (NSFont *)old
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFontTraitMask t = 0;
  CGFloat size = [sizeField floatValue];
  NSFont *f;
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  int base = [baselinePopup indexOfSelectedItem];

  if (size < 2)
    size = old ? [old pointSize] : 12;
  if ([boldBox state])
    t |= NSBoldFontMask;
  else
    t |= NSUnboldFontMask;
  if ([italicBox state])
    t |= NSItalicFontMask;
  else
    t |= NSUnitalicFontMask;
  f = [fm fontWithFamily: [familyPopup titleOfSelectedItem]
                  traits: t & (NSBoldFontMask | NSItalicFontMask)
                  weight: [boldBox state] ? 9 : 5
                    size: size];
  if (f == nil && old != nil)
    {
      f = [fm convertFont: old toSize: size];
      f = [fm convertFont: f toHaveTrait: t];
    }
  if (f != nil)
    [d setObject: f forKey: NSFontAttributeName];
  [d setObject: [NSNumber numberWithInt: [underlineBox state]
                          ? NSUnderlineStyleSingle : 0]
        forKey: NSUnderlineStyleAttributeName];
  [d setObject: [NSNumber numberWithInt: [strikeBox state]
                          ? NSUnderlineStyleSingle : 0]
        forKey: NSStrikethroughStyleAttributeName];
  [d setObject: [NSNumber numberWithInt: base == 1 ? 1 : (base == 2 ? -1 : 0)]
        forKey: NSSuperscriptAttributeName];
  [d setObject: [textColor color] forKey: NSForegroundColorAttributeName];
  return d;
}

- (void) applyCharacter: (NSTextView *)tv
{
  NSTextStorage *ts = [tv textStorage];
  NSRange sel = [tv selectedRange];
  NSUInteger loc;

  if (sel.length == 0)
    {
      NSMutableDictionary *ta = [[[tv typingAttributes] mutableCopy]
                                  autorelease];
      [ta addEntriesFromDictionary:
            [self characterChangesFromFont:
                    [ta objectForKey: NSFontAttributeName]]];
      if ([highlightBox state])
        [ta setObject: [highlightColor color]
               forKey: NSBackgroundColorAttributeName];
      else
        [ta removeObjectForKey: NSBackgroundColorAttributeName];
      [tv setTypingAttributes: ta];
      return;
    }
  if (![tv shouldChangeTextInRange: sel replacementString: nil])
    return;
  [ts beginEditing];
  loc = sel.location;
  while (loc < NSMaxRange(sel))
    {
      NSRange eff;
      NSFont *old = [ts attribute: NSFontAttributeName atIndex: loc
            longestEffectiveRange: &eff inRange: sel];
      [ts addAttributes: [self characterChangesFromFont: old] range: eff];
      loc = NSMaxRange(eff);
    }
  if ([highlightBox state])
    [ts addAttribute: NSBackgroundColorAttributeName
               value: [highlightColor color] range: sel];
  else
    [ts removeAttribute: NSBackgroundColorAttributeName range: sel];
  [ts removeAttribute: BLStyleAttributeName range: sel];
  [ts endEditing];
  [tv didChangeText];
}

- (void) apply: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  NSTextView *tv = [d textView];
  NSString *tab = [[tabs selectedTabViewItem] identifier];

  if (tv == nil)
    {
      NSBeep();
      return;
    }
  if ([tab isEqual: @"para"])
    [self applyParagraph: tv];
  else if ([tab isEqual: @"char"])
    [self applyCharacter: tv];
  [d updateStatus];
}

/* ---------------------------------------------------------------- */
/* units, tabs, tab selection                                        */

- (void) unitsChosen: (id)sender
{
  const char *u[] = { "pt", "cm", "in" };
  [[NSUserDefaults standardUserDefaults]
    setObject: [NSString stringWithUTF8String: u[[sender indexOfSelectedItem]]]
       forKey: @"BLUnits"];
  [self refresh];
}

- (void) showTab: (NSString *)identifier
{
  [self show];
  [tabs selectTabViewItemWithIdentifier: identifier];
  [self refresh];
}

static NSString *tabTitle(NSTextTab *t)
{
  const char *names[] = { "Left", "Right", "Center", "Decimal" };
  int ty = [t tabStopType];
  return [NSString stringWithFormat: @"%.4g %@  %s",
                   (double)([t location] / BLUnitFactor()), BLUnitName(),
                   names[ty >= 0 && ty < 4 ? ty : 0]];
}

- (void) refreshTabs: (NSParagraphStyle *)p
{
  NSArray *ts = [p tabStops];
  NSUInteger i;
  [tabList removeAllItems];
  for (i = 0; i < [ts count]; i++)
    [tabList addItemWithTitle: tabTitle([ts objectAtIndex: i])];
  if ([ts count] == 0)
    [tabList addItemWithTitle: @"(none)"];
  [self tabPicked: tabList];
}

- (void) tabPicked: (id)sender
{
  BLDocument *d = [BLDocument currentDocument];
  NSParagraphStyle *p = [currentAttributes([d textView])
                          objectForKey: NSParagraphStyleAttributeName];
  NSArray *ts = [p tabStops];
  NSInteger i = [tabList indexOfSelectedItem];
  if (i >= 0 && i < (NSInteger)[ts count])
    {
      NSTextTab *t = [ts objectAtIndex: i];
      [tabLocation setStringValue: [NSString stringWithFormat: @"%.4g",
                       (double)([t location] / BLUnitFactor())]];
      [tabType selectItemAtIndex: [t tabStopType] < 4 ? [t tabStopType] : 0];
    }
}

/* op: 0 add/replace, 1 remove selected, 2 clear */
- (void) changeTabs: (int)op
{
  BLDocument *d = [BLDocument currentDocument];
  NSTextView *tv = [d textView];
  NSTextStorage *ts = [tv textStorage];
  NSRange r;
  NSUInteger loc;
  CGFloat where = [tabLocation floatValue] * BLUnitFactor();
  NSTextTabType type = [tabType indexOfSelectedItem];
  NSInteger sel = [tabList indexOfSelectedItem];

  if (tv == nil)
    {
      NSBeep();
      return;
    }
#define TABOP(p) do { \
    NSMutableArray *a = [NSMutableArray arrayWithArray: [p tabStops]]; \
    NSInteger k; \
    if (op == 2) \
      [a removeAllObjects]; \
    else if (op == 1) \
      { \
        if (sel >= 0 && sel < (NSInteger)[a count]) \
          [a removeObjectAtIndex: sel]; \
      } \
    else \
      { \
        for (k = [a count] - 1; k >= 0; k--) \
          if (fabs([[a objectAtIndex: k] location] - where) < 0.5) \
            [a removeObjectAtIndex: k]; \
        [a addObject: [[[NSTextTab alloc] initWithType: type \
                                              location: where] autorelease]]; \
        [a sortUsingSelector: @selector(compare:)]; \
      } \
    [p setTabStops: a]; \
  } while (0)

  r = [[ts string] paragraphRangeForRange: [tv selectedRange]];
  if (r.length == 0)
    {
      NSMutableDictionary *ta = [[[tv typingAttributes] mutableCopy]
                                  autorelease];
      NSMutableParagraphStyle *p = [[[ta objectForKey:
                                         NSParagraphStyleAttributeName]
                                      mutableCopy] autorelease];
      if (p == nil)
        p = [[NSMutableParagraphStyle new] autorelease];
      TABOP(p);
      [ta setObject: p forKey: NSParagraphStyleAttributeName];
      [tv setTypingAttributes: ta];
    }
  else if ([tv shouldChangeTextInRange: r replacementString: nil])
    {
      [ts beginEditing];
      loc = r.location;
      while (loc < NSMaxRange(r))
        {
          NSRange eff;
          NSParagraphStyle *old = [ts attribute: NSParagraphStyleAttributeName
                                        atIndex: loc
                          longestEffectiveRange: &eff
                                        inRange: r];
          NSMutableParagraphStyle *p = old ? [[old mutableCopy] autorelease]
            : [[NSMutableParagraphStyle new] autorelease];
          TABOP(p);
          [ts addAttribute: NSParagraphStyleAttributeName value: p range: eff];
          loc = NSMaxRange(eff);
        }
      [ts endEditing];
      [tv didChangeText];
    }
#undef TABOP
  [self refresh];
}

- (void) addTab: (id)sender
{
  [self changeTabs: 0];
}

- (void) removeTab: (id)sender
{
  [self changeTabs: 1];
}

- (void) clearTabs: (id)sender
{
  [self changeTabs: 2];
}

@end
