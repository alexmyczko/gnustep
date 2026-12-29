#import "BLDocument.h"
#import "BLPagesView.h"
#import "BLStyles.h"
#import "BLFields.h"
#import "BLFormats.h"

#define TOP_H 32
#define BOT_H 26
#define HF_FILE @"BunchLetters.plist"

static NSTextField *label(NSString *s, NSRect r)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setStringValue: s];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  [f setFont: [NSFont systemFontOfSize: 11]];
  return f;
}

static NSTextField *field(NSRect r, BOOL editable)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [f setEditable: editable];
  [f setSelectable: YES];
  [f setBezeled: YES];
  [f setFont: [NSFont systemFontOfSize: 11]];
  if (!editable)
    [f setDrawsBackground: NO];
  return f;
}

static NSButton *barButton(NSView *v, NSRect r, NSString *title, NSImage *img,
                           NSFont *font, id target, SEL sel, int tag,
                           NSString *tip)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  if (img != nil)
    {
      [b setImage: img];
      [b setImagePosition: NSImageOnly];
    }
  else
    {
      [b setTitle: title];
      if (font != nil)
        [b setFont: font];
    }
  [b setTarget: target];
  [b setAction: sel];
  [b setTag: tag];
  [b setToolTip: tip];
  [b setRefusesFirstResponder: YES];
  [v addSubview: b];
  return b;
}

static NSButton *arrowButton(NSRect r, NSString *imgName, NSString *alt,
                             id target, SEL sel)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  NSImage *img = [NSImage imageNamed: imgName];
  if (img != nil)
    {
      [b setImage: img];
      [b setImagePosition: NSImageOnly];
    }
  else
    [b setTitle: alt];
  [b setTarget: target];
  [b setAction: sel];
  [b setRefusesFirstResponder: YES];
  return b;
}

/* little "lines of text" icon for the alignment buttons */
static NSImage *alignIcon(int align)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(14, 12)]
                   autorelease];
  CGFloat widths[] = { 14, 9, 12, 7 };
  int i;
  [img lockFocus];
  [[NSColor blackColor] set];
  for (i = 0; i < 4; i++)
    {
      CGFloat w = align == 3 ? (i == 3 ? 8 : 14) : widths[i];
      CGFloat x = align == 1 ? (14 - w) / 2 : (align == 2 ? 14 - w : 0);
      NSRectFill(NSMakeRect(x, 10 - i * 3, w, 1.5));
    }
  [img unlockFocus];
  return img;
}

/* icon for the line spacing buttons */
static NSImage *spacingIcon(int n)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(14, 12)]
                   autorelease];
  CGFloat gap = n == 0 ? 3 : (n == 1 ? 4.5 : 6);
  CGFloat y;
  [img lockFocus];
  [[NSColor blackColor] set];
  for (y = 10.5; y >= 0; y -= gap)
    NSRectFill(NSMakeRect(0, y, 14, 1.5));
  [img unlockFocus];
  return img;
}

/* "Times Bold Italic" style name for status display */
static NSString *fontLabel(NSFont *f)
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFontTraitMask t = [fm traitsOfFont: f];
  NSString *fam = [f familyName];
  NSMutableString *s = [NSMutableString stringWithString:
                                          fam ? fam : [f fontName]];
  if (t & NSBoldFontMask)
    [s appendString: @" Bold"];
  if (t & NSItalicFontMask)
    [s appendString: @" Italic"];
  return s;
}

@implementation BLDocument

/* GNUstep's +sizeForPaperName: queries the printing system and can take
 * seconds; paper sizes do not change, so remember them */
NSSize BLPaperSize(NSString *name)
{
  static NSMutableDictionary *cache = nil;
  NSValue *v;
  if (name == nil)
    return NSZeroSize;
  if (cache == nil)
    cache = [NSMutableDictionary new];
  if ((v = [cache objectForKey: name]) == nil)
    {
      v = [NSValue valueWithSize: [NSPrintInfo sizeForPaperName: name]];
      [cache setObject: v forKey: name];
    }
  return [v sizeValue];
}

+ (BLDocument *) currentDocument
{
  id d = [[[NSApp mainWindow] windowController] document];
  if (d == nil)
    d = [[NSDocumentController sharedDocumentController] currentDocument];
  return [d isKindOfClass: self] ? d : nil;
}

- (id) init
{
  self = [super init];
  if (self != nil)
    {
      NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
      NSPrintInfo *pi = [[[NSPrintInfo sharedPrintInfo] copy] autorelease];
      NSString *paper = [d stringForKey: @"BLPaperName"];
      int levels = [d integerForKey: @"BLUndoLevels"];

      textStorage = [NSTextStorage new];
      if ([paper length])
        {
          NSSize s = BLPaperSize(paper);
          /* not setPaperName:, which looks the size up again */
          [[pi dictionary] setObject: paper forKey: NSPrintPaperName];
          if (s.width > 0)
            [pi setPaperSize: s];
        }
      [pi setLeftMargin: 72];
      [pi setRightMargin: 72];
      [pi setTopMargin: 72];
      [pi setBottomMargin: 72];
      [pi setHorizontalPagination: NSClipPagination];
      [pi setVerticalPagination: NSClipPagination];
      [pi setVerticallyCentered: NO];
      [pi setHorizontallyCentered: NO];
      [super setPrintInfo: pi];

      headerFooter = [[NSDictionary alloc] initWithObjectsAndKeys:
         @"", @"Header", @"- #p -", @"Footer",
         @"2", @"HeaderAlign", @"1", @"FooterAlign",
         [d boolForKey: @"BLPageNumbers"] ? @"YES" : @"NO", @"Show",
         @"NO", @"SkipFirst", @"NO", @"Mirror", nil];

      if ([d boolForKey: @"BLUndoDisabled"])
        [self setHasUndoManager: NO];
      else if (levels > 0)
        [[self undoManager] setLevelsOfUndo: levels];
      /* NSDocument's setPrintInfo: registers an undo action - a new
       * document must start with nothing to undo and unedited */
      [[self undoManager] removeAllActions];
      [self updateChangeCount: NSChangeCleared];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [pagesView setTextDelegate: nil];
  [textStorage release];
  [headerFooter release];
  [alignButtons release];
  [window release];
  [super dealloc];
}

- (NSTextStorage *) textStorage
{
  return textStorage;
}

- (BLPagesView *) pagesView
{
  return pagesView;
}

- (NSWindow *) window
{
  return window;
}

- (NSTextView *) textView
{
  return [pagesView activeTextView];
}

- (NSDictionary *) headerFooter
{
  return headerFooter;
}

- (void) setHeaderFooter: (NSDictionary *)hf
{
  if ([hf isEqual: headerFooter])
    return;
  ASSIGN(headerFooter, hf);
  [pagesView setHeaderFooter: hf];
  [self updateChangeCount: NSChangeDone];
}

/* ---------------------------------------------------------------- */
/* window                                                            */

- (NSString *) windowNibName
{
  return nil;
}

- (void) buildFormatBar: (NSRect)b
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSArray *fams = [[fm availableFontFamilies]
                    sortedArrayUsingSelector: @selector(compare:)];
  NSFont *small = [NSFont systemFontOfSize: 11];
  CGFloat x;
  int i;
  const char *atips[] = { "Align Left", "Center", "Align Right", "Justify" };
  const char *stips[] = { "Single spacing", "1.5 line spacing",
                          "Double spacing" };

  formatBar = [[[NSView alloc] initWithFrame:
                                 NSMakeRect(0, NSHeight(b) - TOP_H,
                                            NSWidth(b), TOP_H)] autorelease];
  [formatBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

  stylePopup = [[[NSPopUpButton alloc]
                  initWithFrame: NSMakeRect(4, 4, 116, 24)
                      pullsDown: NO] autorelease];
  [stylePopup addItemsWithTitles: [BLStyles styleNames]];
  [stylePopup addItemWithTitle: BLCustomStyleName];
  [[stylePopup lastItem] setEnabled: NO];
  [stylePopup setTarget: self];
  [stylePopup setAction: @selector(styleChosen:)];
  [stylePopup setToolTip: @"Paragraph style"];
  [stylePopup setRefusesFirstResponder: YES];
  [formatBar addSubview: stylePopup];

  familyPopup = [[[NSPopUpButton alloc]
                   initWithFrame: NSMakeRect(124, 4, 132, 24)
                       pullsDown: NO] autorelease];
  [familyPopup addItemsWithTitles: fams];
  [familyPopup setTarget: self];
  [familyPopup setAction: @selector(familyChosen:)];
  [familyPopup setToolTip: @"Font family"];
  [familyPopup setRefusesFirstResponder: YES];
  [formatBar addSubview: familyPopup];

  sizeField = field(NSMakeRect(260, 5, 36, 22), YES);
  [sizeField setTarget: self];
  [sizeField setAction: @selector(sizeEntered:)];
  [sizeField setToolTip: @"Point size - type a size and press Return"];
  [formatBar addSubview: sizeField];

  x = 302;
  alignButtons = [NSMutableArray new];
  for (i = 0; i < 4; i++, x += 22)
    {
      NSButton *bt = barButton(formatBar, NSMakeRect(x, 5, 22, 22), nil,
                               alignIcon(i), nil, self,
                               @selector(alignClicked:), i,
                               [NSString stringWithUTF8String: atips[i]]);
      [bt setButtonType: NSOnOffButton];
      [alignButtons addObject: bt];
    }
  x += 6;
  for (i = 0; i < 3; i++, x += 22)
    barButton(formatBar, NSMakeRect(x, 5, 22, 22), nil, spacingIcon(i), nil,
              self, @selector(spacingClicked:), i,
              [NSString stringWithUTF8String: stips[i]]);
  x += 6;
  boldButton = barButton(formatBar, NSMakeRect(x, 5, 22, 22), @"B", nil,
                         [BLStyles serifFontOfSize: 13 traits: NSBoldFontMask],
                         self, @selector(boldClicked:), 0, @"Bold");
  [boldButton setButtonType: NSOnOffButton];
  x += 22;
  italicButton = barButton(formatBar, NSMakeRect(x, 5, 22, 22), @"I", nil,
                           [BLStyles serifFontOfSize: 13
                                              traits: NSItalicFontMask
                                                      | NSBoldFontMask],
                           self, @selector(italicClicked:), 0, @"Italic");
  [italicButton setButtonType: NSOnOffButton];
  x += 22;
  underlineButton = barButton(formatBar, NSMakeRect(x, 5, 22, 22), @"U", nil,
                              [BLStyles serifFontOfSize: 13 traits: 0],
                              self, @selector(underlineClicked:), 0,
                              @"Underline");
  [underlineButton setButtonType: NSOnOffButton];
  x += 28;
  barButton(formatBar, NSMakeRect(x, 5, 24, 22), @"x₂", nil, small,
            self, @selector(subscriptClicked:), 0, @"Subscript");
  x += 24;
  barButton(formatBar, NSMakeRect(x, 5, 24, 22), @"x²", nil, small,
            self, @selector(superscriptClicked:), 0, @"Superscript");
  x += 30;
  markersButton = barButton(formatBar, NSMakeRect(x, 5, 22, 22), @"¶",
                            nil, [NSFont boldSystemFontOfSize: 13], self,
                            @selector(markersClicked:), 0,
                            @"Show/hide markers");
  [markersButton setButtonType: NSOnOffButton];
  [markersButton setState: NSOnState];
}

- (void) buildWindow
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSRect frame = NSMakeRect(80, 60, 740, 700);
  NSView *cv, *bot;
  NSRect b;
  NSArray *zooms;
  NSUInteger i;
  CGFloat x;

  window = [[NSWindow alloc]
             initWithContentRect: frame
                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                  | NSMiniaturizableWindowMask
                                  | NSResizableWindowMask
                         backing: NSBackingStoreBuffered
                           defer: NO];
  [window setMinSize: NSMakeSize(420, 300)];
  cv = [window contentView];
  b = [cv bounds];

  [self buildFormatBar: b];
  [cv addSubview: formatBar];

  /* ---- bottom bar: Page n of m, arrows, zoom ---- */
  bot = [[[NSView alloc] initWithFrame:
                           NSMakeRect(0, 0, NSWidth(b), BOT_H)] autorelease];
  [bot setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [cv addSubview: bot];

  x = 6;
  [bot addSubview: label(@"Page", NSMakeRect(x, 4, 32, 18))];
  x += 32;
  pageField = field(NSMakeRect(x, 2, 44, 22), YES);
  [pageField setTarget: self];
  [pageField setAction: @selector(pageEntered:)];
  [bot addSubview: pageField];
  x += 48;
  [bot addSubview: label(@"of", NSMakeRect(x, 4, 16, 18))];
  x += 18;
  pageCountField = field(NSMakeRect(x, 2, 44, 22), NO);
  [bot addSubview: pageCountField];
  x += 48;
  [bot addSubview: arrowButton(NSMakeRect(x, 2, 22, 22), @"common_ArrowLeft",
                               @"<", self, @selector(previousPage:))];
  x += 22;
  [bot addSubview: arrowButton(NSMakeRect(x, 2, 22, 22), @"common_ArrowRight",
                               @">", self, @selector(nextPage:))];

  zoomField = field(NSMakeRect(NSWidth(b) - 58, 2, 52, 22), YES);
  [zoomField setAutoresizingMask: NSViewMinXMargin];
  [zoomField setTarget: self];
  [zoomField setAction: @selector(zoomEntered:)];
  [bot addSubview: zoomField];

  zoomPopup = [[[NSPopUpButton alloc]
                 initWithFrame: NSMakeRect(NSWidth(b) - 160, 1, 96, 24)
                     pullsDown: YES] autorelease];
  [zoomPopup setAutoresizingMask: NSViewMinXMargin];
  [zoomPopup addItemWithTitle: @"Zoom"];
  zooms = [NSArray arrayWithObjects: @"50%", @"75%", @"100%", @"125%",
                   @"150%", @"200%", @"300%", @"Fit Width", @"Fit Page", nil];
  for (i = 0; i < [zooms count]; i++)
    [zoomPopup addItemWithTitle: [zooms objectAtIndex: i]];
  [zoomPopup setTarget: self];
  [zoomPopup setAction: @selector(zoomChosen:)];
  [zoomPopup setRefusesFirstResponder: YES];
  [bot addSubview: zoomPopup];

  /* ---- scroll view with ruler and the pages ---- */
  scrollView = [[[NSScrollView alloc]
                  initWithFrame: NSMakeRect(0, BOT_H, NSWidth(b),
                                            NSHeight(b) - TOP_H - BOT_H)]
                 autorelease];
  [scrollView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [scrollView setHasVerticalScroller: YES];
  [scrollView setHasHorizontalScroller: YES];
  [scrollView setBorderType: NSBezelBorder];
  [scrollView setHasHorizontalRuler: YES];
  [[scrollView contentView] setBackgroundColor:
                              [NSColor colorWithCalibratedWhite: 0.42
                                                          alpha: 1]];
  [cv addSubview: scrollView];

  pagesView = [[BLPagesView alloc] initWithTextStorage: textStorage
                                             printInfo: [self printInfo]];
  [pagesView setTextDelegate: self];
  [pagesView setHeaderFooter: headerFooter];
  [pagesView setTitle: [self displayName]];
  [scrollView setDocumentView: pagesView];
  [pagesView release];
  {
    BOOL show = ([d objectForKey: @"BLShowRuler"] == nil
                 || [d boolForKey: @"BLShowRuler"]);
    NSEnumerator *e = [[pagesView textViews] objectEnumerator];
    NSTextView *tv;
    [scrollView setRulersVisible: show];
    while ((tv = [e nextObject]) != nil)
      [tv setRulerVisible: show];
  }

  [[scrollView contentView] setPostsBoundsChangedNotifications: YES];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(scrolled:)
           name: NSViewBoundsDidChangeNotification
         object: [scrollView contentView]];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(paginated:)
           name: BLPagesViewDidPaginateNotification
         object: pagesView];

  if ([textStorage length] == 0)
    {
      NSDictionary *a = [BLStyles attributesForStyle: @"Normal"];
      NSEnumerator *e = [[pagesView textViews] objectEnumerator];
      NSTextView *tv;
      while ((tv = [e nextObject]) != nil)
        [tv setTypingAttributes: a];
    }

  {
    CGFloat z = [d floatForKey: @"BLDefaultZoom"];
    [self setZoom: z > 0.05 ? z : 1.0];
  }
  [window makeFirstResponder: [pagesView firstTextView]];
  [[pagesView firstTextView] setSelectedRange: NSMakeRange(0, 0)];
  [self updateStatus];
}

- (void) makeWindowControllers
{
  NSWindowController *wc;
  [self buildWindow];
  wc = [[NSWindowController alloc] initWithWindow: window];
  [self addWindowController: wc];
  [wc setShouldCascadeWindows: YES];
  [wc release];
}

/* ---------------------------------------------------------------- */
/* status / formatting bar updates                                   */

- (void) updatePageField
{
  [pageField setIntValue: [pagesView visiblePage] + 1];
  [pageCountField setIntValue: [pagesView pageCount]];
}

- (NSDictionary *) selectionAttributes
{
  NSTextView *tv = [self textView];
  NSRange sel = [tv selectedRange];
  if (sel.length > 0 && sel.location < [textStorage length])
    return [textStorage attributesAtIndex: sel.location effectiveRange: NULL];
  return [tv typingAttributes];
}

- (void) updateStatus
{
  NSTextView *tv = [self textView];
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSDictionary *a;
  NSParagraphStyle *p;
  NSFont *f;
  NSString *style;
  NSFontTraitMask t;
  NSTextAlignment al;
  int ai;
  NSUInteger i;

  if (tv == nil)
    return;
  a = [self selectionAttributes];
  f = [a objectForKey: NSFontAttributeName];
  if (f == nil)
    f = [BLStyles defaultFont];
  t = [fm traitsOfFont: f];
  if ([familyPopup indexOfItemWithTitle: [f familyName]] < 0)
    [familyPopup addItemWithTitle: [f familyName]];
  [familyPopup selectItemWithTitle: [f familyName]];
  [familyPopup setToolTip: fontLabel(f)];
  [sizeField setStringValue: [NSString stringWithFormat: @"%g",
                                       (double)[f pointSize]]];
  [boldButton setState: (t & NSBoldFontMask) ? NSOnState : NSOffState];
  [italicButton setState: (t & NSItalicFontMask) ? NSOnState : NSOffState];
  [underlineButton setState: [[a objectForKey: NSUnderlineStyleAttributeName]
                               intValue] ? NSOnState : NSOffState];
  p = [a objectForKey: NSParagraphStyleAttributeName];
  al = p ? [p alignment] : NSNaturalTextAlignment;
  ai = al == NSCenterTextAlignment ? 1 : al == NSRightTextAlignment ? 2
    : al == NSJustifiedTextAlignment ? 3 : 0;
  for (i = 0; i < [alignButtons count]; i++)
    [[alignButtons objectAtIndex: i] setState: (int)i == ai];

  style = [BLStyles styleNameForAttributes: a];
  if ([stylePopup indexOfItemWithTitle: style] < 0)
    style = BLCustomStyleName;
  [stylePopup selectItemWithTitle: style];
  [markersButton setState: [pagesView showsMarkers]];
  [pagesView setTitle: [self displayName]];
  [self updatePageField];
}

- (void) textViewDidChangeSelection: (NSNotification *)n
{
  [self updateStatus];
}

- (void) textDidChange: (NSNotification *)n
{
  /* pasted page breaks / fields get their live cells back */
  BLRestoreFieldCells(textStorage);
  /* paginate right away so text running off the last page has a
   * container before the text view scrolls to the insertion point */
  [pagesView paginate];
}

- (NSUndoManager *) undoManagerForTextView: (NSTextView *)tv
{
  return [self undoManager];
}

- (void) scrolled: (NSNotification *)n
{
  [self updatePageField];
}

- (void) paginated: (NSNotification *)n
{
  [self updatePageField];
}

/* ---------------------------------------------------------------- */
/* formatting bar actions                                            */

- (void) focusText
{
  NSTextView *tv = [self textView];
  if (tv != nil && [window firstResponder] != tv)
    [window makeFirstResponder: tv];
}

- (void) applyStyleNamed: (NSString *)name
{
  NSTextView *tv = [self textView];
  if (tv == nil)
    return;
  [BLStyles applyStyle: name toTextView: tv];
  [window makeFirstResponder: tv];
  [self updateStatus];
}

- (void) styleChosen: (id)sender
{
  [self applyStyleNamed: [sender titleOfSelectedItem]];
}

/* apply a font conversion to the selection (or typing attributes) */
- (void) convertFontsWithFamily: (NSString *)family size: (CGFloat)size
{
  NSTextView *tv = [self textView];
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSRange sel;

  if (tv == nil)
    return;
  sel = [tv selectedRange];
  if (sel.length == 0)
    {
      NSMutableDictionary *ta = [[[tv typingAttributes] mutableCopy]
                                  autorelease];
      NSFont *f = [ta objectForKey: NSFontAttributeName];
      if (f == nil)
        f = [BLStyles defaultFont];
      if (family != nil)
        f = [fm convertFont: f toFamily: family];
      if (size > 0)
        f = [fm convertFont: f toSize: size];
      [ta setObject: f forKey: NSFontAttributeName];
      [tv setTypingAttributes: ta];
    }
  else if ([tv shouldChangeTextInRange: sel replacementString: nil])
    {
      NSUInteger loc = sel.location;
      [textStorage beginEditing];
      while (loc < NSMaxRange(sel))
        {
          NSRange eff;
          NSFont *f = [textStorage attribute: NSFontAttributeName
                                     atIndex: loc
                       longestEffectiveRange: &eff
                                     inRange: sel];
          if (f == nil)
            f = [BLStyles defaultFont];
          if (family != nil)
            f = [fm convertFont: f toFamily: family];
          if (size > 0)
            f = [fm convertFont: f toSize: size];
          [textStorage addAttribute: NSFontAttributeName value: f range: eff];
          loc = NSMaxRange(eff);
        }
      [textStorage endEditing];
      [tv didChangeText];
    }
  [window makeFirstResponder: tv];
  [self updateStatus];
}

- (void) familyChosen: (id)sender
{
  [self convertFontsWithFamily: [sender titleOfSelectedItem] size: 0];
}

- (void) sizeEntered: (id)sender
{
  CGFloat size = [sender floatValue];
  if (size < 2 || size > 500)
    {
      [self updateStatus];
      return;
    }
  [self convertFontsWithFamily: nil size: size];
}

- (void) alignClicked: (id)sender
{
  NSTextView *tv = [self textView];
  [self focusText];
  switch ([sender tag])
    {
    case 0: [tv alignLeft: sender]; break;
    case 1: [tv alignCenter: sender]; break;
    case 2: [tv alignRight: sender]; break;
    default: [tv alignJustified: sender]; break;
    }
  [self updateStatus];
}

- (void) modifyParagraphs: (int)op amount: (CGFloat)v
{
  NSTextView *tv = [self textView];
  NSRange r;
  NSUInteger loc;

  if (tv == nil)
    return;
  r = [[textStorage string] paragraphRangeForRange: [tv selectedRange]];
#define MODIFY(p) do { \
    if (op == BLParaLineHeight) \
      [p setLineHeightMultiple: v]; \
    else if (op == BLParaIndent) \
      { \
        [p setFirstLineHeadIndent: MAX(0, [p firstLineHeadIndent] + v)]; \
        [p setHeadIndent: MAX(0, [p headIndent] + v)]; \
      } \
    else \
      [p setHeadIndent: MAX(0, [p headIndent] + v)]; \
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
      MODIFY(p);
      [ta setObject: p forKey: NSParagraphStyleAttributeName];
      [tv setTypingAttributes: ta];
      return;
    }
  if (![tv shouldChangeTextInRange: r replacementString: nil])
    return;
  [textStorage beginEditing];
  loc = r.location;
  while (loc < NSMaxRange(r))
    {
      NSRange eff;
      NSParagraphStyle *old = [textStorage attribute:
                                             NSParagraphStyleAttributeName
                                             atIndex: loc
                               longestEffectiveRange: &eff
                                             inRange: r];
      NSMutableParagraphStyle *p = old ? [[old mutableCopy] autorelease]
        : [[NSMutableParagraphStyle new] autorelease];
      MODIFY(p);
      [textStorage addAttribute: NSParagraphStyleAttributeName value: p
                          range: eff];
      loc = NSMaxRange(eff);
    }
  [textStorage endEditing];
  [tv didChangeText];
  [self updateStatus];
#undef MODIFY
}

- (void) spacingClicked: (id)sender
{
  CGFloat m[] = { 1.0, 1.5, 2.0 };
  [self focusText];
  [self modifyParagraphs: BLParaLineHeight amount: m[[sender tag]]];
}

- (void) boldClicked: (id)sender
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFont *f = [[self selectionAttributes] objectForKey: NSFontAttributeName];
  BOOL on = f && ([fm traitsOfFont: f] & NSBoldFontMask);
  [self focusText];
  [sender setTag: on ? NSUnboldFontMask : NSBoldFontMask];
  [fm addFontTrait: sender];
  [self updateStatus];
}

- (void) italicClicked: (id)sender
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFont *f = [[self selectionAttributes] objectForKey: NSFontAttributeName];
  BOOL on = f && ([fm traitsOfFont: f] & NSItalicFontMask);
  [self focusText];
  [sender setTag: on ? NSUnitalicFontMask : NSItalicFontMask];
  [fm addFontTrait: sender];
  [self updateStatus];
}

- (void) underlineClicked: (id)sender
{
  [self focusText];
  [[self textView] underline: sender];
  [self updateStatus];
}

- (void) subscriptClicked: (id)sender
{
  int s = [[[self selectionAttributes] objectForKey:
                                         NSSuperscriptAttributeName] intValue];
  [self focusText];
  if (s < 0)
    [[self textView] unscript: sender];
  else
    {
      if (s > 0)
        [[self textView] unscript: sender];
      [[self textView] subscript: sender];
    }
}

- (void) superscriptClicked: (id)sender
{
  int s = [[[self selectionAttributes] objectForKey:
                                         NSSuperscriptAttributeName] intValue];
  [self focusText];
  if (s > 0)
    [[self textView] unscript: sender];
  else
    {
      if (s < 0)
        [[self textView] unscript: sender];
      [[self textView] superscript: sender];
    }
}

- (void) markersClicked: (id)sender
{
  [self toggleMarkers];
}

/* ---------------------------------------------------------------- */
/* bottom bar                                                        */

- (void) pageEntered: (id)sender
{
  int p = [sender intValue];
  if (p < 1)
    p = 1;
  [pagesView scrollToPage: p - 1];
  [self updatePageField];
}

- (void) previousPage: (id)sender
{
  NSUInteger p = [pagesView visiblePage];
  [pagesView scrollToPage: p > 0 ? p - 1 : 0];
  [self updatePageField];
}

- (void) nextPage: (id)sender
{
  [pagesView scrollToPage: [pagesView visiblePage] + 1];
  [self updatePageField];
}

- (void) setZoom: (CGFloat)z
{
  [pagesView setZoom: z];
  [zoomField setStringValue: [NSString stringWithFormat: @"%d%%",
                                       (int)floor([pagesView zoom] * 100
                                                  + 0.5)]];
  [self updatePageField];
}

- (void) zoomEntered: (id)sender
{
  CGFloat z = [[sender stringValue] floatValue];
  if (z <= 0)
    z = 100;
  [self setZoom: z / 100.0];
}

- (void) zoomChosen: (id)sender
{
  NSString *t = [sender titleOfSelectedItem];
  NSSize clip = [[scrollView contentView] frame].size;
  NSSize paper = [[self printInfo] paperSize];

  if ([t isEqualToString: @"Fit Width"])
    [self setZoom: (clip.width - 20) / (paper.width + 48)];
  else if ([t isEqualToString: @"Fit Page"])
    [self setZoom: MIN((clip.width - 20) / (paper.width + 48),
                       (clip.height - 4) / (paper.height + 48))];
  else if ([t hasSuffix: @"%"])
    [self setZoom: [t floatValue] / 100.0];
}

/* ---------------------------------------------------------------- */
/* Display menu                                                      */

- (BOOL) isRulerVisible
{
  return [scrollView rulersVisible];
}

- (void) toggleRulerVisible
{
  BOOL show = ![scrollView rulersVisible];
  NSEnumerator *e = [[pagesView textViews] objectEnumerator];
  NSTextView *tv;
  [scrollView setRulersVisible: show];
  while ((tv = [e nextObject]) != nil)
    [tv setRulerVisible: show];
  [pagesView relayout];
}

- (BOOL) isFormattingBarVisible
{
  return ![formatBar isHidden];
}

- (void) toggleFormattingBar
{
  BOOL show = [formatBar isHidden];
  NSRect f = [scrollView frame];
  NSRect cb = [[window contentView] bounds];
  [formatBar setHidden: !show];
  f.size.height = NSHeight(cb) - BOT_H - (show ? TOP_H : 0);
  [scrollView setFrame: f];
  [[window contentView] setNeedsDisplay: YES];
}

- (BOOL) isHeaderFooterVisible
{
  return [[headerFooter objectForKey: @"Show"] boolValue];
}

- (void) toggleHeaderFooter
{
  NSMutableDictionary *m = [[headerFooter mutableCopy] autorelease];
  [m setObject: [self isHeaderFooterVisible] ? @"NO" : @"YES" forKey: @"Show"];
  [self setHeaderFooter: m];
}

- (BOOL) areMarkersVisible
{
  return [pagesView showsMarkers];
}

- (void) toggleMarkers
{
  [pagesView setShowsMarkers: ![pagesView showsMarkers]];
  [markersButton setState: [pagesView showsMarkers]];
}

/* ---------------------------------------------------------------- */
/* Go to                                                             */

- (void) goToCharacter: (NSUInteger)loc
{
  if (loc > [textStorage length])
    loc = [textStorage length];
  [pagesView scrollToCharacterRange: NSMakeRange(loc, 0) select: YES];
  [self updateStatus];
}

/* ---------------------------------------------------------------- */
/* inserting things                                                  */

- (void) insertAttributedString: (NSAttributedString *)as
{
  NSTextView *tv = [self textView];
  NSRange sel;
  if (tv == nil)
    return;
  sel = [tv selectedRange];
  if (![tv shouldChangeTextInRange: sel replacementString: [as string]])
    return;
  [textStorage beginEditing];
  [textStorage replaceCharactersInRange: sel withAttributedString: as];
  [textStorage endEditing];
  [tv didChangeText];
  [pagesView paginate];
  [pagesView scrollToCharacterRange:
               NSMakeRange(sel.location + [as length], 0) select: YES];
}

- (void) insertPageBreak
{
  NSTextView *tv = [self textView];
  NSUInteger loc;
  NSMutableAttributedString *as;
  NSDictionary *ta;

  if (tv == nil)
    return;
  ta = [tv typingAttributes];
  loc = [tv selectedRange].location;
  as = [[[NSMutableAttributedString alloc] init] autorelease];
  if (loc > 0 && [[textStorage string] characterAtIndex: loc - 1] != '\n')
    [as appendAttributedString: [[[NSAttributedString alloc]
                                   initWithString: @"\n"
                                       attributes: ta] autorelease]];
  [as appendAttributedString: BLPageBreakString(ta)];
  [self insertAttributedString: as];
  [tv setTypingAttributes: ta];
}

- (void) insertAttachmentImage: (NSImage *)img
                          data: (NSData *)data
                      filename: (NSString *)fname
                ownParagraph: (BOOL)para
{
  NSTextView *tv = [self textView];
  NSFileWrapper *fw;
  NSTextAttachment *att;
  NSMutableAttributedString *as;
  NSDictionary *ta;
  NSString *s = [textStorage string];
  NSUInteger loc;
  NSSize max;

  if (tv == nil || img == nil)
    return;
  if (data == nil)
    data = [img TIFFRepresentation];

  /* shrink images wider than the text column */
  max = [[tv textContainer] containerSize];
  if ([img size].width > max.width)
    {
      NSSize sz = [img size];
      img = [[img copy] autorelease];
      [img setScalesWhenResized: YES];
      [img setSize: NSMakeSize(max.width,
                               floor(sz.height * max.width / sz.width))];
      data = [img TIFFRepresentation];
      fname = [[fname stringByDeletingPathExtension]
                stringByAppendingPathExtension: @"tiff"];
    }

  fw = [[[NSFileWrapper alloc] initRegularFileWithContents: data]
         autorelease];
  [fw setPreferredFilename: fname];
  att = [[[NSTextAttachment alloc] initWithFileWrapper: fw] autorelease];
  if ([[att attachmentCell] respondsToSelector: @selector(setImage:)])
    [(NSCell *)[att attachmentCell] setImage: img];

  ta = [tv typingAttributes];
  as = [[[NSMutableAttributedString alloc] init] autorelease];
  loc = [tv selectedRange].location;
  if (para && loc > 0 && [s characterAtIndex: loc - 1] != '\n')
    [as appendAttributedString: [[[NSAttributedString alloc]
                                   initWithString: @"\n"
                                       attributes: ta] autorelease]];
  [as appendAttributedString:
        [NSAttributedString attributedStringWithAttachment: att]];
  if (para)
    [as appendAttributedString: [[[NSAttributedString alloc]
                                   initWithString: @"\n"
                                       attributes: ta] autorelease]];
  [self insertAttributedString: as];
}

/* ---------------------------------------------------------------- */
/* reading and writing                                               */

- (NSDictionary *) documentAttributesForSaving
{
  NSPrintInfo *pi = [self printInfo];
  return [NSDictionary dictionaryWithObjectsAndKeys:
     [NSValue valueWithSize: [pi paperSize]], NSPaperSizeDocumentAttribute,
     [NSNumber numberWithFloat: [pi leftMargin]], NSLeftMarginDocumentAttribute,
     [NSNumber numberWithFloat: [pi rightMargin]], NSRightMarginDocumentAttribute,
     [NSNumber numberWithFloat: [pi topMargin]], NSTopMarginDocumentAttribute,
     [NSNumber numberWithFloat: [pi bottomMargin]],
     NSBottomMarginDocumentAttribute,
     nil];
}

/* width of the text column in points */
- (CGFloat) columnWidth
{
  NSPrintInfo *pi = [self printInfo];
  return [pi paperSize].width - [pi leftMargin] - [pi rightMargin];
}

/* GNUstep's RTF writer emits \ri as (column width - tailIndent), i.e. it
 * expects a positive tailIndent measured from the leading margin, while
 * the reader (correctly) maps \ri to a negative tailIndent.  Hand the
 * writer a copy with positive tail indents so the file gets the right
 * \ri, and drop our private style tag which RTF cannot store. */
- (NSAttributedString *) copyForRTF
{
  NSMutableAttributedString *m = [[textStorage mutableCopy] autorelease];
  NSRange all = NSMakeRange(0, [m length]);
  CGFloat w = [self columnWidth];
  NSUInteger loc = 0;

  [m removeAttribute: BLStyleAttributeName range: all];
  while (loc < [m length])
    {
      NSRange eff;
      NSParagraphStyle *p = [m attribute: NSParagraphStyleAttributeName
                                 atIndex: loc
                   longestEffectiveRange: &eff
                                 inRange: all];
      if (p != nil && [p tailIndent] <= 0)
        {
          NSMutableParagraphStyle *q = [[p mutableCopy] autorelease];
          [q setTailIndent: w + [p tailIndent]];
          [m addAttribute: NSParagraphStyleAttributeName value: q range: eff];
        }
      loc = NSMaxRange(eff);
    }

  /* The writer also emits the attribute changes of an attachment inside
   * the attachment's {...} group, where they are lost again, yet assumes
   * they are still in effect afterwards (e.g. italics never switched
   * off).  Give attachments the character attributes of the preceding
   * text so nothing has to be emitted inside the group. */
  {
    NSString *str = [m string];
    NSUInteger i, n = [str length];
    for (i = 1; i < n; i++)
      if ([str characterAtIndex: i] == NSAttachmentCharacter)
        {
          NSMutableDictionary *a = [[[m attributesAtIndex: i - 1
                                           effectiveRange: NULL]
                                      mutableCopy] autorelease];
          NSDictionary *own = [m attributesAtIndex: i effectiveRange: NULL];
          id att = [own objectForKey: NSAttachmentAttributeName];
          id para = [own objectForKey: NSParagraphStyleAttributeName];
          [a removeObjectForKey: NSAttachmentAttributeName];
          if (att != nil)
            [a setObject: att forKey: NSAttachmentAttributeName];
          if (para != nil)
            [a setObject: para forKey: NSParagraphStyleAttributeName];
          [m setAttributes: a range: NSMakeRange(i, 1)];
        }
  }
  return m;
}

/* Undo the writer bug in files saved by other GNUstep programs (and by
 * an unpatched writer): a right indent of at least the column width is
 * really (column width + intended indent). */
- (void) repairTailIndents
{
  CGFloat w = [self columnWidth];
  NSRange all = NSMakeRange(0, [textStorage length]);
  NSUInteger loc = 0;

  [textStorage beginEditing];
  while (loc < [textStorage length])
    {
      NSRange eff;
      NSParagraphStyle *p = [textStorage attribute: NSParagraphStyleAttributeName
                                           atIndex: loc
                             longestEffectiveRange: &eff
                                           inRange: all];
      if (p != nil && [p tailIndent] < 0 && -[p tailIndent] >= w - 1)
        {
          NSMutableParagraphStyle *q = [[p mutableCopy] autorelease];
          CGFloat t = [p tailIndent] + w;
          [q setTailIndent: t > 0 ? 0 : t];
          [textStorage addAttribute: NSParagraphStyleAttributeName
                              value: q range: eff];
        }
      loc = NSMaxRange(eff);
    }
  [textStorage endEditing];
}

/* file types converted by LibreOffice: NSName -> extension */
+ (NSString *) officeExtensionForType: (NSString *)type
{
  static NSDictionary *d = nil;
  if (d == nil)
    d = [[NSDictionary alloc] initWithObjectsAndKeys:
           @"docx", @"DOCX", @"doc", @"DOC", @"odt", @"ODT",
           @"sxw", @"SXW", @"wpd", @"WordPerfect", nil];
  return [d objectForKey: type];
}

+ (BOOL) isPlainTextType: (NSString *)type
{
  return [type isEqualToString: @"Text"] || [type isEqualToString: @"ASCII"];
}

- (NSFileWrapper *) fileWrapperOfType: (NSString *)type
                                error: (NSError **)err
{
  NSRange r = NSMakeRange(0, [textStorage length]);
  NSDictionary *da = [self documentAttributesForSaving];
  NSData *data = nil;

  if ([type isEqualToString: @"RTFD"])
    {
      NSFileWrapper *w = [[self copyForRTF] RTFDFileWrapperFromRange: r
                                                  documentAttributes: da];
      NSData *hf = [[headerFooter description]
                     dataUsingEncoding: NSUTF8StringEncoding];
      if (w != nil && [w isDirectory])
        [w addRegularFileWithContents: hf preferredFilename: HF_FILE];
      return w;
    }
  if ([type isEqualToString: @"RTF"])
    data = [[self copyForRTF] RTFFromRange: r documentAttributes: da];
  else if ([type isEqualToString: @"Markdown"])
    data = [BLMarkdownFromAttributedString(textStorage)
             dataUsingEncoding: NSUTF8StringEncoding];
  else if ([type isEqualToString: @"ASCII"])
    data = BLASCIIData(BLPlainString(textStorage));
  else if ([BLDocument officeExtensionForType: type] != nil)
    {
      /* Word / OpenDocument: write RTF and let LibreOffice convert it;
       * pandoc (from Markdown) if LibreOffice is not installed */
      NSString *ext = [BLDocument officeExtensionForType: type];
      NSString *why = nil;
      NSAttributedString *as = BLMarkPageBreaks([self copyForRTF]);
      NSData *rtf = BLRTFPageBreaks([as RTFFromRange:
                                          NSMakeRange(0, [as length])
                                    documentAttributes: da]);
      data = BLExportOfficeDocument(rtf,
                                    BLMarkdownFromAttributedString(textStorage),
                                    ext, &why);
      if (data == nil)
        {
          NSString *msg = [NSString stringWithFormat:
            @"Could not save as %@:\n%@", type, why ? why : @"unknown error"];
          NSLog(@"BunchLetters: saving as %@ failed: %@", type, msg);
          if (err)
            *err = [NSError errorWithDomain: @"BunchLetters" code: 1
                      userInfo: [NSDictionary dictionaryWithObject: msg
                                   forKey: NSLocalizedDescriptionKey]];
          return nil;
        }
    }
  else
    data = [BLPlainString(textStorage) dataUsingEncoding: NSUTF8StringEncoding];
  if (data == nil)
    return nil;
  return [[[NSFileWrapper alloc] initRegularFileWithContents: data]
           autorelease];
}

- (NSFileWrapper *) fileWrapperRepresentationOfType: (NSString *)type
{
  return [self fileWrapperOfType: type error: NULL];
}

- (void) applyDocumentAttributes: (NSDictionary *)da
{
  NSPrintInfo *pi = [[[self printInfo] copy] autorelease];
  NSValue *v = [da objectForKey: NSPaperSizeDocumentAttribute];
  NSNumber *n;

  if (v != nil && [v sizeValue].width > 72)
    [pi setPaperSize: [v sizeValue]];
  if ((n = [da objectForKey: NSLeftMarginDocumentAttribute]) != nil)
    [pi setLeftMargin: [n floatValue]];
  if ((n = [da objectForKey: NSRightMarginDocumentAttribute]) != nil)
    [pi setRightMargin: [n floatValue]];
  if ((n = [da objectForKey: NSTopMarginDocumentAttribute]) != nil)
    [pi setTopMargin: [n floatValue]];
  if ((n = [da objectForKey: NSBottomMarginDocumentAttribute]) != nil)
    [pi setBottomMargin: [n floatValue]];
  [self setPrintInfo: pi];
}

- (BOOL) readFromFileWrapper: (NSFileWrapper *)wrapper
                      ofType: (NSString *)type
                       error: (NSError **)err
{
  NSAttributedString *as = nil;
  NSDictionary *da = nil;

  if ([wrapper isDirectory] || [type isEqualToString: @"RTFD"])
    {
      if ([wrapper isDirectory])
        as = [[NSAttributedString alloc] initWithRTFDFileWrapper: wrapper
                                              documentAttributes: &da];
      else
        as = [[NSAttributedString alloc]
               initWithRTFD: [wrapper regularFileContents]
               documentAttributes: &da];
    }
  else if ([type isEqualToString: @"RTF"])
    as = [[NSAttributedString alloc]
           initWithRTF: BLFixRTFForReading([wrapper regularFileContents])
           documentAttributes: &da];
  else if ([type isEqualToString: @"Markdown"])
    {
      NSString *s = BLDecodeText([wrapper regularFileContents]);
      if (s != nil)
        as = [[NSAttributedString alloc]
               initWithAttributedString: BLAttributedStringFromMarkdown(s)];
    }
  else if ([BLDocument officeExtensionForType: type] != nil)
    {
      /* Word / OpenDocument: convert to RTF (or at least plain text) */
      NSString *why = nil;
      as = [BLImportOfficeDocument([wrapper regularFileContents],
                                   [BLDocument officeExtensionForType: type],
                                   &da, &why) retain];
      if (as == nil)
        {
          NSString *msg = why;
          if (msg == nil)
            msg = @"The converted document could not be read.";
          NSLog(@"BunchLetters: opening %@ failed: %@", type, msg);
          NSRunAlertPanel(@"Open", @"Could not open the document:\n%@",
                          @"OK", nil, nil, msg);
          if (err)
            *err = [NSError errorWithDomain: @"BunchLetters" code: 2
                      userInfo: [NSDictionary dictionaryWithObject: msg
                                   forKey: NSLocalizedDescriptionKey]];
          return NO;
        }
    }
  else
    {
      NSString *s = BLDecodeText([wrapper regularFileContents]);
      if (s != nil)
        as = [[NSAttributedString alloc]
               initWithString: s
                   attributes: [BLStyles attributesForStyle: @"Normal"]];
    }
  if (as == nil)
    return NO;

  [textStorage beginEditing];
  [textStorage setAttributedString: as];
  [textStorage endEditing];
  [as release];
  if ([BLDocument isPlainTextType: type])
    BLConvertFormFeeds(textStorage);
  else if ([BLDocument officeExtensionForType: type] != nil
           || [type isEqualToString: @"RTF"])
    {
      BLRestoreFieldCells(textStorage);
      BLConvertFormFeeds(textStorage);
    }
  else
    BLRestoreFieldCells(textStorage);
  if ([wrapper isDirectory])
    {
      NSFileWrapper *hfw = [[wrapper fileWrappers] objectForKey: HF_FILE];
      NSString *str = hfw ? [[[NSString alloc]
                               initWithData: [hfw regularFileContents]
                                   encoding: NSUTF8StringEncoding]
                              autorelease] : nil;
      id plist = [str propertyList];
      if ([plist isKindOfClass: [NSDictionary class]])
        {
          ASSIGN(headerFooter, plist);
          [pagesView setHeaderFooter: headerFooter];
        }
    }
  if (da != nil)
    [self applyDocumentAttributes: da];
  if (![BLDocument isPlainTextType: type])
    [self repairTailIndents];
  [[self undoManager] removeAllActions];
  [self updateChangeCount: NSChangeCleared];
  if (pagesView != nil)
    {
      [pagesView paginate];
      [self updateStatus];
    }
  return YES;
}

- (BOOL) loadFileWrapperRepresentation: (NSFileWrapper *)wrapper
                                ofType: (NSString *)type
{
  return [self readFromFileWrapper: wrapper ofType: type error: NULL];
}

/* ---------------------------------------------------------------- */
/* page layout and printing                                          */

- (void) setPrintInfo: (NSPrintInfo *)pi
{
  [super setPrintInfo: pi];
  [pagesView setPrintInfo: [self printInfo]];
  [self updatePageField];
}

- (NSPrintOperation *) printOperationWithSettings: (NSDictionary *)settings
                                            error: (NSError **)err
{
  NSPrintInfo *pi = [[[self printInfo] copy] autorelease];
  [[pi dictionary] addEntriesFromDictionary: settings];
  [pi setLeftMargin: 0];
  [pi setRightMargin: 0];
  [pi setTopMargin: 0];
  [pi setBottomMargin: 0];
  return [NSPrintOperation printOperationWithView: pagesView printInfo: pi];
}

- (void) printDocument: (id)sender
{
  NSPrintOperation *op = [self printOperationWithSettings: nil error: NULL];
  [op setShowsPrintPanel: YES];
  [op runOperationModalForWindow: window delegate: nil
                  didRunSelector: NULL contextInfo: NULL];
}

@end
