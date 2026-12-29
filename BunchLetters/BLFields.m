#import "BLFields.h"
#import "BLPagesView.h"

static NSString *breakFile = @"BLPageBreak";
static NSString *fieldFile = @"BLPageNumber";

NSString *BLFormatNumber(NSUInteger n, int format)
{
  if (format == BLNumLowerAlpha || format == BLNumUpperAlpha)
    {
      /* a..z, aa..zz, ... */
      NSMutableString *s = [NSMutableString string];
      unichar c = (format == BLNumLowerAlpha ? 'a' : 'A') + (n - 1) % 26;
      NSUInteger i, reps = (n - 1) / 26 + 1;
      for (i = 0; i < reps; i++)
        [s appendFormat: @"%C", c];
      return s;
    }
  if (format == BLNumLowerRoman || format == BLNumUpperRoman)
    {
      const char *sym[] = { "m", "cm", "d", "cd", "c", "xc", "l", "xl",
                            "x", "ix", "v", "iv", "i" };
      int val[] = { 1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1 };
      NSMutableString *s = [NSMutableString string];
      int i;
      for (i = 0; i < 13; i++)
        while (n >= (NSUInteger)val[i])
          {
            [s appendString: [NSString stringWithUTF8String: sym[i]]];
            n -= val[i];
          }
      return format == BLNumUpperRoman ? [s uppercaseString] : s;
    }
  return [NSString stringWithFormat: @"%lu", (unsigned long)n];
}

BOOL BLMarkersVisible(NSView *v)
{
  NSView *pv = [v superview];
  if ([pv isKindOfClass: [BLPagesView class]])
    return [(BLPagesView *)pv showsMarkers];
  return YES;
}

/* ---------------------------------------------------------------- */

@implementation BLPageBreakCell

- (NSSize) cellSize
{
  return NSMakeSize(1, 1);
}

- (NSPoint) cellBaselineOffset
{
  return NSZeroPoint;
}

- (NSRect) cellFrameForTextContainer: (NSTextContainer *)tc
                proposedLineFragment: (NSRect)lineFrag
                       glyphPosition: (NSPoint)pos
                      characterIndex: (NSUInteger)idx
{
  /* the break paragraph uses a 1pt font, so the line adds almost
   * nothing to the cell height; leave 2pt so it still fits the page */
  CGFloat h = [tc containerSize].height - NSMinY(lineFrag) - 2;
  CGFloat w = NSWidth(lineFrag) - pos.x - 2;
  if (h < 1)
    h = 1;
  if (w < 1)
    w = 1;
  return NSMakeRect(0, 0, w, h);
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)v
{
  NSDictionary *a;
  CGFloat y;
  CGFloat dash[2] = { 4, 3 };
  NSBezierPath *p;

  if (![[NSGraphicsContext currentContext] isDrawingToScreen]
      || !BLMarkersVisible(v))
    return;
  y = [v isFlipped] ? NSMinY(frame) + 7 : NSMaxY(frame) - 7;
  p = [NSBezierPath bezierPath];
  [p moveToPoint: NSMakePoint(NSMinX(frame), y)];
  [p lineToPoint: NSMakePoint(NSMaxX(frame), y)];
  [p setLineDash: dash count: 2 phase: 0];
  [[NSColor grayColor] set];
  [p stroke];
  a = [NSDictionary dictionaryWithObjectsAndKeys:
         [NSFont systemFontOfSize: 8], NSFontAttributeName,
         [NSColor grayColor], NSForegroundColorAttributeName, nil];
  [[NSColor whiteColor] set];
  NSRectFill(NSMakeRect(NSMidX(frame) - 30, y - 6, 60, 12));
  [@"Page Break" drawAtPoint: NSMakePoint(NSMidX(frame) - 22, y - 5)
              withAttributes: a];
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)v
        characterIndex: (NSUInteger)idx
{
  [self drawWithFrame: frame inView: v];
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)v
        characterIndex: (NSUInteger)idx
         layoutManager: (NSLayoutManager *)lm
{
  [self drawWithFrame: frame inView: v];
}

- (BOOL) wantsToTrackMouse
{
  return NO;
}

@end

/* ---------------------------------------------------------------- */

@implementation BLPageNumberCell

- (id) initWithFormat: (int)f kind: (int)k
{
  self = [super init];
  format = f;
  kind = k;
  return self;
}

- (void) dealloc
{
  [font release];
  [super dealloc];
}

- (NSFont *) currentFont
{
  return font ? font : [NSFont userFontOfSize: 12];
}

- (NSUInteger) valueInContainer: (NSTextContainer *)tc
{
  NSArray *tcs = [[tc layoutManager] textContainers];
  NSUInteger idx = tc ? [tcs indexOfObjectIdenticalTo: tc] : NSNotFound;

  switch (kind)
    {
    case BLFieldFirstPage:
      return 1;
    case BLFieldLastPage:
    case BLFieldPageCount:
      return [tcs count] ? [tcs count] : 1;
    default:
      return idx == NSNotFound ? 1 : idx + 1;
    }
}

- (NSString *) stringInContainer: (NSTextContainer *)tc
{
  return BLFormatNumber([self valueInContainer: tc], format);
}

- (NSDictionary *) attrs
{
  return [NSDictionary dictionaryWithObject: [self currentFont]
                                     forKey: NSFontAttributeName];
}

- (NSSize) cellSize
{
  NSSize s = [@"88" sizeWithAttributes: [self attrs]];
  return s;
}

- (NSPoint) cellBaselineOffset
{
  return NSMakePoint(0, [[self currentFont] descender]);
}

- (NSRect) cellFrameForTextContainer: (NSTextContainer *)tc
                proposedLineFragment: (NSRect)lineFrag
                       glyphPosition: (NSPoint)pos
                      characterIndex: (NSUInteger)idx
{
  NSTextStorage *ts = [[tc layoutManager] textStorage];
  NSFont *f = nil;
  NSSize s;

  if (idx < [ts length])
    f = [ts attribute: NSFontAttributeName atIndex: idx effectiveRange: NULL];
  if (f != nil)
    ASSIGN(font, f);
  s = [[self stringInContainer: tc] sizeWithAttributes: [self attrs]];
  return NSMakeRect(0, [[self currentFont] descender], s.width + 1,
                    s.height);
}

- (void) drawString: (NSString *)s inFrame: (NSRect)frame
               view: (NSView *)v color: (NSColor *)c
{
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
                                    [self currentFont], NSFontAttributeName,
                                  c ? c : [NSColor blackColor],
                                  NSForegroundColorAttributeName, nil];
  if ([[NSGraphicsContext currentContext] isDrawingToScreen]
      && BLMarkersVisible(v))
    {
      [[NSColor colorWithCalibratedWhite: 0.9 alpha: 1] set];
      NSRectFill(frame);
    }
  [s drawInRect: frame withAttributes: a];
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)v
{
  NSTextContainer *tc = [v respondsToSelector: @selector(textContainer)]
    ? [(NSTextView *)v textContainer] : nil;
  [self drawString: [self stringInContainer: tc] inFrame: frame view: v
             color: nil];
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)v
        characterIndex: (NSUInteger)idx
{
  [self drawWithFrame: frame inView: v];
}

- (void) drawWithFrame: (NSRect)frame inView: (NSView *)v
        characterIndex: (NSUInteger)idx
         layoutManager: (NSLayoutManager *)lm
{
  NSTextStorage *ts = [lm textStorage];
  NSColor *c = nil;
  NSTextContainer *tc = [v respondsToSelector: @selector(textContainer)]
    ? [(NSTextView *)v textContainer] : nil;
  if (idx < [ts length])
    c = [ts attribute: NSForegroundColorAttributeName atIndex: idx
       effectiveRange: NULL];
  [self drawString: [self stringInContainer: tc] inFrame: frame view: v
             color: c];
}

- (BOOL) wantsToTrackMouse
{
  return NO;
}

@end

/* ---------------------------------------------------------------- */

/* a 1x1 transparent TIFF, so other RTFD readers just see a tiny image */
static NSData *markerTIFF(void)
{
  static NSData *d = nil;
  if (d == nil)
    {
      NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(1, 1)]
                       autorelease];
      [img lockFocus];
      [[NSColor clearColor] set];
      NSRectFill(NSMakeRect(0, 0, 1, 1));
      [img unlockFocus];
      d = [[img TIFFRepresentation] retain];
    }
  return d;
}

static NSTextAttachment *makeAttachment(NSString *file, NSString *contents,
                                        id cell)
{
  static unsigned counter = 0;
  NSFileWrapper *fw = [[[NSFileWrapper alloc]
                         initRegularFileWithContents: markerTIFF()]
                        autorelease];
  /* unique names: the RTFD writer stores one file per attachment */
  file = [NSString stringWithFormat: @"%@-%u.tiff", contents, ++counter];
  NSTextAttachment *att;
  [fw setPreferredFilename: file];
  att = [[[NSTextAttachment alloc] initWithFileWrapper: fw] autorelease];
  [att setAttachmentCell: cell];
  [cell setAttachment: att];
  return att;
}

NSAttributedString *BLPageBreakString(NSDictionary *attrs)
{
  NSMutableDictionary *a = [[attrs mutableCopy] autorelease];
  NSMutableParagraphStyle *p = [[NSMutableParagraphStyle new] autorelease];
  BLPageBreakCell *cell = [[BLPageBreakCell new] autorelease];
  NSMutableAttributedString *s;

  [a setObject: p forKey: NSParagraphStyleAttributeName];
  {
    NSFont *f = [a objectForKey: NSFontAttributeName];
    f = f ? [[NSFontManager sharedFontManager] convertFont: f toSize: 1]
      : [NSFont userFontOfSize: 1];
    if (f != nil)
      [a setObject: f forKey: NSFontAttributeName];
  }
  s = [[[NSMutableAttributedString alloc]
         initWithAttributedString:
           [NSAttributedString attributedStringWithAttachment:
                                 makeAttachment(breakFile, @"BLPageBreak",
                                                cell)]] autorelease];
  [s appendAttributedString: [[[NSAttributedString alloc]
                                initWithString: @"\n"] autorelease]];
  [s addAttributes: a range: NSMakeRange(0, [s length])];
  return s;
}

NSAttributedString *BLPageNumberString(int format, int kind,
                                       NSDictionary *attrs)
{
  BLPageNumberCell *cell = [[[BLPageNumberCell alloc]
                              initWithFormat: format kind: kind] autorelease];
  NSMutableAttributedString *s;
  s = [[[NSMutableAttributedString alloc]
         initWithAttributedString:
           [NSAttributedString attributedStringWithAttachment:
              makeAttachment(fieldFile,
                             [NSString stringWithFormat: @"BLPageNumber-%d-%d",
                                       format, kind], cell)]] autorelease];
  [s addAttributes: attrs range: NSMakeRange(0, [s length])];
  [s removeAttribute: NSParagraphStyleAttributeName
               range: NSMakeRange(0, [s length])];
  return s;
}

static NSString *wrapperText(NSFileWrapper *fw)
{
  NSString *n = [fw preferredFilename];
  if ([n length] == 0)
    n = [fw filename];
  return [n lastPathComponent];
}

void BLRestoreFieldCells(NSTextStorage *ts)
{
  NSUInteger loc = 0, len = [ts length];

  while (loc < len)
    {
      NSRange eff;
      NSTextAttachment *att = [ts attribute: NSAttachmentAttributeName
                                    atIndex: loc
                      longestEffectiveRange: &eff
                                    inRange: NSMakeRange(loc, len - loc)];
      if (att != nil)
        {
          NSUInteger i;
          for (i = eff.location; i < NSMaxRange(eff); i++)
            {
              NSTextAttachment *a = [ts attribute: NSAttachmentAttributeName
                                          atIndex: i effectiveRange: NULL];
              id cell = [a attachmentCell];
              NSString *txt;
              if ([cell isKindOfClass: [BLPageBreakCell class]]
                  || [cell isKindOfClass: [BLPageNumberCell class]])
                continue;
              txt = wrapperText([a fileWrapper]);
              if ([txt hasPrefix: @"BLPageBreak"])
                {
                  NSString *str = [ts string];
                  NSUInteger n = (i + 1 < [str length]
                                  && [str characterAtIndex: i + 1] == '\n')
                    ? 2 : 1;
                  NSFont *f = [ts attribute: NSFontAttributeName atIndex: i
                             effectiveRange: NULL];
                  cell = [[BLPageBreakCell new] autorelease];
                  [a setAttachmentCell: cell];
                  [cell setAttachment: a];
                  /* RTF keeps the 1pt size only inside the attachment
                   * group - restore it for the break and its newline */
                  f = f ? [[NSFontManager sharedFontManager]
                            convertFont: f toSize: 1]
                    : [NSFont userFontOfSize: 1];
                  if (f != nil)
                    [ts addAttribute: NSFontAttributeName value: f
                               range: NSMakeRange(i, n)];
                  [ts addAttribute: NSParagraphStyleAttributeName
                             value: [NSParagraphStyle defaultParagraphStyle]
                             range: NSMakeRange(i, n)];
                }
              else if ([txt hasPrefix: @"BLPageNumber-"])
                {
                  int f = 0, k = 0;
                  sscanf([txt UTF8String], "BLPageNumber-%d-%d", &f, &k);
                  cell = [[[BLPageNumberCell alloc] initWithFormat: f kind: k]
                           autorelease];
                  [a setAttachmentCell: cell];
                  [cell setAttachment: a];
                }
            }
        }
      loc = NSMaxRange(eff);
    }
}

void BLConvertFormFeeds(NSTextStorage *ts)
{
  NSString *s = [ts string];
  NSInteger i;

  [ts beginEditing];
  for (i = [s length] - 1; i >= 0; i--)
    if ([s characterAtIndex: i] == '\f')
      {
        NSDictionary *a = [ts attributesAtIndex: i effectiveRange: NULL];
        NSAttributedString *br = BLPageBreakString(a);
        BOOL nl = (NSUInteger)i + 1 < [s length]
          && [s characterAtIndex: i + 1] == '\n';
        /* the break string brings its own newline */
        [ts replaceCharactersInRange: NSMakeRange(i, nl ? 2 : 1)
                withAttributedString: br];
        s = [ts string];
      }
  [ts endEditing];
}

NSString *BLPlainString(NSAttributedString *as)
{
  NSMutableString *m = [[[as string] mutableCopy] autorelease];
  NSInteger i;
  for (i = [m length] - 1; i >= 0; i--)
    if ([m characterAtIndex: i] == NSAttachmentCharacter)
      {
        NSTextAttachment *a = [as attribute: NSAttachmentAttributeName
                                    atIndex: i effectiveRange: NULL];
        id cell = [a attachmentCell];
        NSString *rep = @"";
        if ([cell isKindOfClass: [BLPageBreakCell class]])
          {
            rep = @"\f";
            if ((NSUInteger)i + 1 < [m length]
                && [m characterAtIndex: i + 1] == '\n')
              [m deleteCharactersInRange: NSMakeRange(i + 1, 1)];
          }
        else if ([cell isKindOfClass: [BLPageNumberCell class]])
          rep = @"#";
        [m replaceCharactersInRange: NSMakeRange(i, 1) withString: rep];
      }
  return m;
}
