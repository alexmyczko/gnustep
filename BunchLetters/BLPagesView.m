#import "BLPagesView.h"

NSString *BLPagesViewDidPaginateNotification = @"BLPagesViewDidPaginate";

#define GAP 24.0
#define MAX_PAGES 5000

@interface BLPagesView (Private)
- (void) drawHeaderFooterForPage: (NSUInteger)i inRect: (NSRect)p;
- (void) drawMarkersForPage: (NSUInteger)i;
@end

@implementation BLPagesView

- (id) initWithTextStorage: (NSTextStorage *)ts printInfo: (NSPrintInfo *)pi
{
  self = [super initWithFrame: NSMakeRect(0, 0, 100, 100)];
  if (self == nil)
    return nil;
  textStorage = [ts retain];
  printInfo = [pi retain];
  zoom = 1.0;
  showMarkers = YES;
  textViews = [NSMutableArray new];
  layoutManager = [NSLayoutManager new];
  [textStorage addLayoutManager: layoutManager];
  [self relayout];
  [self paginate];

  [[NSNotificationCenter defaultCenter]
    addObserver: self
       selector: @selector(textStorageChanged:)
           name: NSTextStorageDidProcessEditingNotification
         object: textStorage];
  return self;
}

- (void) dealloc
{
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [textStorage removeLayoutManager: layoutManager];
  [layoutManager release];
  [textViews release];
  [textStorage release];
  [printInfo release];
  [headerFooter release];
  [title release];
  [super dealloc];
}

- (BOOL) isFlipped
{
  return YES;
}

- (BOOL) isOpaque
{
  return YES;
}

/* ---------------------------------------------------------------- */
/* geometry                                                          */

- (NSSize) paperSize
{
  NSSize s = [printInfo paperSize];
  if (s.width < 72 || s.height < 72)
    s = NSMakeSize(595, 842);
  return s;
}

- (NSSize) textSize
{
  NSSize p = [self paperSize];
  NSSize s;
  s.width = p.width - [printInfo leftMargin] - [printInfo rightMargin];
  s.height = p.height - [printInfo topMargin] - [printInfo bottomMargin];
  if (s.width < 36)
    s.width = 36;
  if (s.height < 36)
    s.height = 36;
  return s;
}

/* unscaled width available, so pages can be centred in wide windows */
- (CGFloat) baseWidth
{
  CGFloat w = [self paperSize].width + 2 * GAP;
  NSView *sv = [self superview];
  if (sv != nil)
    {
      CGFloat avail = NSWidth([sv frame]) / zoom;
      if (avail > w)
        w = avail;
    }
  return w;
}

- (NSRect) pageRect: (NSUInteger)index
{
  NSSize p = [self paperSize];
  CGFloat x = floor(([self baseWidth] - p.width) / 2);
  return NSMakeRect(x, GAP + index * (p.height + GAP), p.width, p.height);
}

- (NSRect) textRectForPage: (NSUInteger)index
{
  NSRect r = [self pageRect: index];
  NSSize t = [self textSize];
  return NSMakeRect(NSMinX(r) + [printInfo leftMargin],
                    NSMinY(r) + [printInfo topMargin], t.width, t.height);
}

/* make the ruler's zero line up with the left text margin */
- (void) updateRulerOrigin
{
  NSRulerView *rv = [[self enclosingScrollView] horizontalRulerView];
  if (rv != nil)
    [rv setOriginOffset: NSMinX([self textRectForPage: 0])];
}

- (void) relayout
{
  NSSize p = [self paperSize];
  NSUInteger n = [textViews count] ? [textViews count] : 1;
  NSSize base = NSMakeSize([self baseWidth], GAP + n * (p.height + GAP));
  NSSize t = [self textSize];
  NSUInteger i;

  [self setFrameSize: NSMakeSize(base.width * zoom, base.height * zoom)];
  [self setBoundsSize: base];

  for (i = 0; i < [textViews count]; i++)
    {
      NSTextView *tv = [textViews objectAtIndex: i];
      [[tv textContainer] setContainerSize: t];
      [tv setFrame: [self textRectForPage: i]];
    }
  [self updateRulerOrigin];
  [self setNeedsDisplay: YES];
}

- (void) viewDidMoveToSuperview
{
  NSView *sv = [self superview];
  [[NSNotificationCenter defaultCenter]
    removeObserver: self name: NSViewFrameDidChangeNotification object: nil];
  if (sv != nil)
    {
      [sv setPostsFrameChangedNotifications: YES];
      [[NSNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(superFrameChanged:)
               name: NSViewFrameDidChangeNotification
             object: sv];
      [self relayout];
    }
}

- (void) superFrameChanged: (NSNotification *)n
{
  [self relayout];
}

/* ---------------------------------------------------------------- */
/* pages                                                             */

- (NSTextView *) makeTextView
{
  NSSize t = [self textSize];
  NSTextContainer *tc = [[NSTextContainer alloc] initWithContainerSize: t];
  NSTextView *tv;

  [tc setWidthTracksTextView: NO];
  [tc setHeightTracksTextView: NO];
  [layoutManager addTextContainer: tc];
  tv = [[NSTextView alloc] initWithFrame:
                             NSMakeRect(0, 0, t.width, t.height)
                           textContainer: tc];
  [tc release];
  [tv setTextContainerInset: NSZeroSize];
  [tv setHorizontallyResizable: NO];
  [tv setVerticallyResizable: NO];
  [tv setRichText: YES];
  [tv setImportsGraphics: YES];
  [tv setUsesRuler: YES];
  [tv setUsesFontPanel: YES];
  [tv setAllowsUndo: YES];
  [tv setEditable: YES];
  [tv setSelectable: YES];
  [tv setDrawsBackground: YES];
  [tv setBackgroundColor: [NSColor whiteColor]];
  if ([tv respondsToSelector: @selector(setUsesFindPanel:)])
    [tv setUsesFindPanel: YES];
  if ([textViews count] > 0)
    {
      NSTextView *first = [textViews objectAtIndex: 0];
      [tv setTypingAttributes: [first typingAttributes]];
      [tv setRulerVisible: [first isRulerVisible]];
    }
  [tv setDelegate: textDelegate];
  [self addSubview: tv];
  [textViews addObject: tv];
  [tv release];
  return tv;
}

- (void) removeLastPage
{
  NSTextView *tv = [textViews lastObject];
  NSWindow *w = [self window];
  BOOL wasFirst = (w != nil && [w firstResponder] == tv);

  [tv retain];
  [tv setDelegate: nil];
  [tv removeFromSuperview];
  [layoutManager removeTextContainerAtIndex:
                   [[layoutManager textContainers] count] - 1];
  [textViews removeLastObject];
  [tv release];
  if (wasFirst)
    [w makeFirstResponder: [textViews lastObject]];
}

- (void) paginate
{
  NSUInteger before = [textViews count];
  NSUInteger glyphs;

  if (paginating)
    return;
  paginating = YES;

  if ([textViews count] == 0)
    [self makeTextView];

  glyphs = [layoutManager numberOfGlyphs];

  /* add pages while text overflows the last container */
  while ([textViews count] < MAX_PAGES)
    {
      NSTextContainer *last = [[layoutManager textContainers] lastObject];
      NSRange gr = [layoutManager glyphRangeForTextContainer: last];
      if (NSMaxRange(gr) >= glyphs)
        break;
      if (gr.length == 0 && [textViews count] > 1)
        break;                  /* something too big to fit any page */
      [self makeTextView];
      [[textViews lastObject] setFrame:
                                [self textRectForPage: [textViews count] - 1]];
    }

  /* drop trailing pages that ended up empty */
  while ([textViews count] > 1)
    {
      NSArray *tcs = [layoutManager textContainers];
      NSTextContainer *prev = [tcs objectAtIndex: [tcs count] - 2];
      NSRange gr = [layoutManager glyphRangeForTextContainer: prev];
      if (NSMaxRange(gr) < glyphs)
        break;
      /* the previous page already holds all glyphs - but keep a page
       * for the extra empty line after a final newline */
      if ([layoutManager extraLineFragmentTextContainer] == [tcs lastObject])
        break;
      [self removeLastPage];
    }

  paginating = NO;
  if (before != [textViews count])
    {
      [self relayout];
      /* page-number fields showing the page count must redraw */
      [layoutManager invalidateDisplayForCharacterRange:
                       NSMakeRange(0, [textStorage length])];
    }
  [[NSNotificationCenter defaultCenter]
    postNotificationName: BLPagesViewDidPaginateNotification object: self];
}

- (void) setNeedsPagination
{
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector(paginate)
                                             object: nil];
  [self performSelector: @selector(paginate) withObject: nil afterDelay: 0];
}

- (void) textStorageChanged: (NSNotification *)n
{
  [self setNeedsPagination];
}

/* ---------------------------------------------------------------- */
/* accessors                                                         */

- (void) setTextDelegate: (id)d
{
  NSEnumerator *e = [textViews objectEnumerator];
  NSTextView *tv;
  textDelegate = d;
  while ((tv = [e nextObject]) != nil)
    [tv setDelegate: d];
}

- (void) setPrintInfo: (NSPrintInfo *)pi
{
  ASSIGN(printInfo, pi);
  [self relayout];
  [self paginate];
}

- (NSPrintInfo *) printInfo
{
  return printInfo;
}

- (void) setZoom: (CGFloat)z
{
  NSRect vis = [self visibleRect];
  NSPoint centre = NSMakePoint(NSMidX(vis), NSMinY(vis));

  if (z < 0.1)
    z = 0.1;
  if (z > 8)
    z = 8;
  zoom = z;
  [self relayout];
  /* keep the same spot of the document at the top of the window */
  vis = [self visibleRect];
  [self scrollPoint: NSMakePoint(centre.x - NSWidth(vis) / 2, centre.y)];
  [[self enclosingScrollView] setNeedsDisplay: YES];
}

- (CGFloat) zoom
{
  return zoom;
}

- (NSUInteger) pageCount
{
  return [textViews count];
}

- (NSArray *) textViews
{
  return textViews;
}

- (NSTextView *) firstTextView
{
  return [textViews count] ? [textViews objectAtIndex: 0] : nil;
}

/* the text view holding the insertion point / start of selection */
- (NSTextView *) activeTextView
{
  NSTextView *first = [self firstTextView];
  NSWindow *w = [self window];
  NSRange sel;
  NSUInteger g;
  NSTextContainer *tc;
  NSEnumerator *e;
  NSTextView *tv;

  if (w != nil && [textViews containsObject: [w firstResponder]])
    first = (NSTextView *)[w firstResponder];
  if (first == nil)
    return nil;
  sel = [first selectedRange];
  if ([textStorage length] == 0)
    return [self firstTextView];
  g = [layoutManager glyphRangeForCharacterRange:
                       NSMakeRange(MIN(sel.location, [textStorage length] - 1), 1)
                           actualCharacterRange: NULL].location;
  tc = [layoutManager textContainerForGlyphAtIndex: g effectiveRange: NULL];
  e = [textViews objectEnumerator];
  while ((tv = [e nextObject]) != nil)
    if ([tv textContainer] == tc)
      return tv;
  return first;
}

- (NSUInteger) visiblePage
{
  NSRect vis = [self visibleRect];
  CGFloat y = NSMinY(vis) + NSHeight(vis) / 3;
  CGFloat ph = [self paperSize].height + GAP;
  NSInteger p = (NSInteger)floor((y - GAP / 2) / ph);
  if (p < 0)
    p = 0;
  if (p >= (NSInteger)[textViews count])
    p = [textViews count] - 1;
  return p;
}

- (void) scrollToPage: (NSUInteger)index
{
  NSRect r;
  if (index >= [textViews count])
    index = [textViews count] - 1;
  r = [self pageRect: index];
  [self scrollPoint: NSMakePoint(NSMinX([self visibleRect]),
                                 NSMinY(r) - GAP / 2)];
}

/* ---------------------------------------------------------------- */
/* drawing                                                           */

- (void) drawRect: (NSRect)rect
{
  BOOL screen = [[NSGraphicsContext currentContext] isDrawingToScreen];
  NSUInteger i, n = [textViews count];

  if (screen)
    {
      [[NSColor colorWithCalibratedWhite: 0.42 alpha: 1] set];
      NSRectFill(rect);
    }
  for (i = 0; i < n; i++)
    {
      NSRect p = [self pageRect: i];
      if (!NSIntersectsRect(NSInsetRect(p, -6, -6), rect))
        continue;
      if (screen)
        {
          [[NSColor colorWithCalibratedWhite: 0.18 alpha: 1] set];
          NSRectFill(NSOffsetRect(p, 4, 4));
        }
      [[NSColor whiteColor] set];
      NSRectFill(p);
      if (screen)
        {
          [[NSColor blackColor] set];
          NSFrameRect(p);
        }
      [self drawHeaderFooterForPage: i inRect: p];
      if (screen && showMarkers)
        [self drawMarkersForPage: i];
    }
}

static NSString *expand(NSString *fmt, NSUInteger page, NSUInteger pages,
                        NSString *title)
{
  NSMutableString *m = [[fmt mutableCopy] autorelease];
  [m replaceOccurrencesOfString: @"#p"
                     withString: [NSString stringWithFormat: @"%lu",
                                           (unsigned long)page]
                        options: 0 range: NSMakeRange(0, [m length])];
  [m replaceOccurrencesOfString: @"#n"
                     withString: [NSString stringWithFormat: @"%lu",
                                           (unsigned long)pages]
                        options: 0 range: NSMakeRange(0, [m length])];
  [m replaceOccurrencesOfString: @"#d"
                     withString: [[NSCalendarDate calendarDate]
                                   descriptionWithCalendarFormat: @"%B %e, %Y"]
                        options: 0 range: NSMakeRange(0, [m length])];
  [m replaceOccurrencesOfString: @"#t"
                     withString: title ? title : @"Untitled"
                        options: 0 range: NSMakeRange(0, [m length])];
  return m;
}

- (void) drawText: (NSString *)s align: (int)align inRect: (NSRect)r
{
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
      [NSFont systemFontOfSize: 9], NSFontAttributeName,
      [NSColor blackColor], NSForegroundColorAttributeName, nil];
  NSSize sz = [s sizeWithAttributes: a];
  CGFloat x = NSMinX(r);
  if (align == 1)
    x = NSMidX(r) - sz.width / 2;
  else if (align == 2)
    x = NSMaxX(r) - sz.width;
  [s drawAtPoint: NSMakePoint(x, NSMidY(r) - sz.height / 2)
  withAttributes: a];
}

- (void) drawHeaderFooterForPage: (NSUInteger)i inRect: (NSRect)p
{
  NSRect tr = [self textRectForPage: i];
  NSString *h = [headerFooter objectForKey: @"Header"];
  NSString *f = [headerFooter objectForKey: @"Footer"];
  int ha = [[headerFooter objectForKey: @"HeaderAlign"] intValue];
  int fa = [[headerFooter objectForKey: @"FooterAlign"] intValue];
  NSUInteger n = [textViews count];

  if (![[headerFooter objectForKey: @"Show"] boolValue])
    return;
  if (i == 0 && [[headerFooter objectForKey: @"SkipFirst"] boolValue])
    return;
  if ((i % 2) == 1 && [[headerFooter objectForKey: @"Mirror"] boolValue])
    {
      /* even pages: swap left and right */
      ha = 2 - ha;
      fa = 2 - fa;
    }
  if ([h length])
    [self drawText: expand(h, i + 1, n, title) align: ha
            inRect: NSMakeRect(NSMinX(tr), NSMinY(p),
                               NSWidth(tr), NSMinY(tr) - NSMinY(p))];
  if ([f length])
    [self drawText: expand(f, i + 1, n, title) align: fa
            inRect: NSMakeRect(NSMinX(tr), NSMaxY(tr),
                               NSWidth(tr), NSMaxY(p) - NSMaxY(tr))];
}

/* crop marks at the corners of the text area */
- (void) drawMarkersForPage: (NSUInteger)i
{
  NSRect t = NSInsetRect([self textRectForPage: i], -2, -2);
  CGFloat L = 10;
  [[NSColor colorWithCalibratedWhite: 0.6 alpha: 1] set];
  NSRectFill(NSMakeRect(NSMinX(t) - L, NSMinY(t), L, 0.5));
  NSRectFill(NSMakeRect(NSMinX(t), NSMinY(t) - L, 0.5, L));
  NSRectFill(NSMakeRect(NSMaxX(t), NSMinY(t), L, 0.5));
  NSRectFill(NSMakeRect(NSMaxX(t), NSMinY(t) - L, 0.5, L));
  NSRectFill(NSMakeRect(NSMinX(t) - L, NSMaxY(t), L, 0.5));
  NSRectFill(NSMakeRect(NSMinX(t), NSMaxY(t), 0.5, L));
  NSRectFill(NSMakeRect(NSMaxX(t), NSMaxY(t), L, 0.5));
  NSRectFill(NSMakeRect(NSMaxX(t), NSMaxY(t), 0.5, L));
}

/* ---------------------------------------------------------------- */
/* header / footer / markers / navigation                            */

- (BOOL) showsMarkers
{
  return showMarkers;
}

- (void) setShowsMarkers: (BOOL)f
{
  NSEnumerator *e = [textViews objectEnumerator];
  NSView *v;
  showMarkers = f;
  [self setNeedsDisplay: YES];
  while ((v = [e nextObject]) != nil)
    [v setNeedsDisplay: YES];
}

- (void) setHeaderFooter: (NSDictionary *)d
{
  ASSIGN(headerFooter, d);
  [self setNeedsDisplay: YES];
}

- (void) setTitle: (NSString *)t
{
  ASSIGN(title, t);
  [self setNeedsDisplay: YES];
}

- (NSRange) characterRangeOfPage: (NSUInteger)index
{
  NSArray *tcs = [layoutManager textContainers];
  NSRange gr;
  if (index >= [tcs count])
    return NSMakeRange([textStorage length], 0);
  gr = [layoutManager glyphRangeForTextContainer: [tcs objectAtIndex: index]];
  return [layoutManager characterRangeForGlyphRange: gr
                                   actualGlyphRange: NULL];
}

- (NSUInteger) pageOfCharacter: (NSUInteger)index
{
  NSUInteger i, n = [textViews count];
  for (i = 0; i < n; i++)
    {
      NSRange r = [self characterRangeOfPage: i];
      if (index < NSMaxRange(r))
        return i;
    }
  return n ? n - 1 : 0;
}

- (void) scrollToCharacterRange: (NSRange)r select: (BOOL)sel
{
  NSUInteger page;
  NSTextView *tv;
  NSRange gr;
  NSRect rect;

  [self paginate];
  if (r.location > [textStorage length])
    r.location = [textStorage length];
  page = [self pageOfCharacter: r.location];
  tv = [textViews objectAtIndex: page];
  if (sel)
    {
      [[self window] makeFirstResponder: tv];
      [tv setSelectedRange: r];
    }
  if ([textStorage length] == 0)
    {
      [self scrollToPage: 0];
      return;
    }
  gr = [layoutManager glyphRangeForCharacterRange:
                        NSMakeRange(MIN(r.location, [textStorage length] - 1),
                                    MAX(r.length, 1))
                             actualCharacterRange: NULL];
  rect = [layoutManager boundingRectForGlyphRange: gr
                                  inTextContainer: [tv textContainer]];
  rect = [self convertRect: rect fromView: tv];
  [self scrollRectToVisible: NSInsetRect(rect, -10, -30)];
}

/* ---------------------------------------------------------------- */
/* printing: one printer page per paper page                         */

- (BOOL) knowsPageRange: (NSRangePointer)range
{
  range->location = 1;
  range->length = [textViews count];
  return YES;
}

- (NSRect) rectForPage: (NSInteger)page
{
  return [self pageRect: page - 1];
}

@end
