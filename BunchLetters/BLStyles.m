#import "BLStyles.h"

NSString *BLStyleAttributeName = @"BLStyleName";
NSString *BLCustomStyleName = @"Custom";

static NSString *bulletPrefix = @"•\t";

@implementation BLStyles

+ (NSArray *) styleNames
{
  return [NSArray arrayWithObjects: @"Normal", @"Title", @"Heading 1",
                  @"Heading 2", @"Heading 3", @"Body Indent", @"Bullet",
                  @"Quotation", @"Code", @"Caption", nil];
}

static NSFont *fontFromFamilies(NSArray *fams, CGFloat size, NSFontTraitMask t)
{
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSEnumerator *e = [fams objectEnumerator];
  NSString *f;
  int weight = (t & NSBoldFontMask) ? 9 : 5;

  while ((f = [e nextObject]) != nil)
    {
      NSFont *font = [fm fontWithFamily: f traits: t weight: weight size: size];
      if (font != nil)
        return font;
    }
  /* fall back to converting the user font */
  {
    NSFont *font = [NSFont userFontOfSize: size];
    if (t & NSBoldFontMask)
      font = [fm convertFont: font toHaveTrait: NSBoldFontMask];
    if (t & NSItalicFontMask)
      font = [fm convertFont: font toHaveTrait: NSItalicFontMask];
    return font;
  }
}

+ (NSFont *) serifFontOfSize: (CGFloat)size traits: (NSFontTraitMask)t
{
  return fontFromFamilies([NSArray arrayWithObjects: @"Times", @"Nimbus Roman",
      @"Liberation Serif", @"DejaVu Serif", @"FreeSerif", nil], size, t);
}

+ (NSFont *) sansFontOfSize: (CGFloat)size traits: (NSFontTraitMask)t
{
  return fontFromFamilies([NSArray arrayWithObjects: @"Helvetica",
      @"Nimbus Sans", @"Liberation Sans", @"DejaVu Sans", @"FreeSans", nil],
                          size, t);
}

+ (NSFont *) monoFontOfSize: (CGFloat)size traits: (NSFontTraitMask)t
{
  return fontFromFamilies([NSArray arrayWithObjects: @"Courier",
      @"Nimbus Mono PS", @"Liberation Mono", @"DejaVu Sans Mono",
      @"FreeMono", nil], size, t);
}

+ (NSFont *) defaultFont
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSString *name = [d stringForKey: @"BLFontName"];
  CGFloat size = [d floatForKey: @"BLFontSize"];
  NSFont *f = nil;

  if (size < 4)
    size = 12;
  if (name != nil)
    f = [NSFont fontWithName: name size: size];
  if (f == nil)
    f = [self serifFontOfSize: size traits: 0];
  return f;
}

+ (NSDictionary *) attributesForStyle: (NSString *)name
{
  NSMutableParagraphStyle *p = [[NSMutableParagraphStyle new] autorelease];
  NSFont *base = [self defaultFont];
  CGFloat bs = [base pointSize];
  NSFont *font = base;

  /* GNUstep's typesetter honours space *before* a paragraph but ignores
   * space after it, so the styles are expressed with spacing before */
  [p setParagraphSpacingBefore: bs * 0.5];

  if ([name isEqualToString: @"Title"])
    {
      font = [self sansFontOfSize: bs * 2 traits: NSBoldFontMask];
      [p setAlignment: NSCenterTextAlignment];
      [p setParagraphSpacingBefore: bs * 0.5];
    }
  else if ([name isEqualToString: @"Heading 1"])
    {
      font = [self sansFontOfSize: bs * 1.5 traits: NSBoldFontMask];
      [p setParagraphSpacingBefore: bs];
    }
  else if ([name isEqualToString: @"Heading 2"])
    {
      font = [self sansFontOfSize: bs * 1.25 - 1 traits: NSBoldFontMask];
      [p setParagraphSpacingBefore: bs * 0.75];
    }
  else if ([name isEqualToString: @"Heading 3"])
    {
      font = [self sansFontOfSize: bs traits: NSBoldFontMask | NSItalicFontMask];
      [p setParagraphSpacingBefore: bs * 0.5];
    }
  else if ([name isEqualToString: @"Body Indent"])
    {
      [p setFirstLineHeadIndent: 36];
      [p setHeadIndent: 36];
    }
  else if ([name isEqualToString: @"Bullet"])
    {
      NSTextTab *tab = [[[NSTextTab alloc] initWithType: NSLeftTabStopType
                                               location: 36] autorelease];
      [p setFirstLineHeadIndent: 18];
      [p setHeadIndent: 36];
      [p setTabStops: [NSArray arrayWithObject: tab]];
      [p setParagraphSpacingBefore: bs * 0.25];
    }
  else if ([name isEqualToString: @"Quotation"])
    {
      font = [self serifFontOfSize: bs traits: NSItalicFontMask];
      [p setFirstLineHeadIndent: 36];
      [p setHeadIndent: 36];
      [p setTailIndent: -36];
    }
  else if ([name isEqualToString: @"Code"])
    {
      font = [self monoFontOfSize: bs - 2 traits: 0];
      [p setParagraphSpacingBefore: 0];
      [p setFirstLineHeadIndent: 18];
      [p setHeadIndent: 18];
    }
  else if ([name isEqualToString: @"Caption"])
    {
      font = [self serifFontOfSize: bs - 2 traits: NSItalicFontMask];
      [p setAlignment: NSCenterTextAlignment];
    }

  /* user redefinitions (Format > Change Style...) */
  {
    NSDictionary *o = [[[NSUserDefaults standardUserDefaults]
                         dictionaryForKey: @"BLStyleOverrides"]
                        objectForKey: name];
    if (o != nil)
      {
        NSFont *f = [NSFont fontWithName: [o objectForKey: @"Font"]
                                    size: [[o objectForKey: @"Size"]
                                            floatValue]];
        if (f != nil)
          font = f;
        [p setAlignment: [[o objectForKey: @"Align"] intValue]];
        [p setFirstLineHeadIndent: [[o objectForKey: @"First"] floatValue]];
        [p setHeadIndent: [[o objectForKey: @"Head"] floatValue]];
        [p setTailIndent: [[o objectForKey: @"Tail"] floatValue]];
        [p setParagraphSpacingBefore: [[o objectForKey: @"Before"]
                                        floatValue]];
        [p setParagraphSpacing: [[o objectForKey: @"After"] floatValue]];
        [p setLineHeightMultiple: [[o objectForKey: @"Multiple"] floatValue]];
      }
  }

  return [NSDictionary dictionaryWithObjectsAndKeys:
                         font, NSFontAttributeName,
                       p, NSParagraphStyleAttributeName,
                       [NSColor blackColor], NSForegroundColorAttributeName,
                       nil];
}

+ (BOOL) isRedefined: (NSString *)name
{
  return [[[NSUserDefaults standardUserDefaults]
            dictionaryForKey: @"BLStyleOverrides"] objectForKey: name] != nil;
}

+ (void) setOverride: (NSDictionary *)o forStyle: (NSString *)name
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *all = [[[d dictionaryForKey: @"BLStyleOverrides"]
                                mutableCopy] autorelease];
  if (all == nil)
    all = [NSMutableDictionary dictionary];
  if (o != nil)
    [all setObject: o forKey: name];
  else
    [all removeObjectForKey: name];
  [d setObject: all forKey: @"BLStyleOverrides"];
  [d synchronize];
}

+ (void) redefineStyle: (NSString *)name fromAttributes: (NSDictionary *)a
{
  NSFont *f = [a objectForKey: NSFontAttributeName];
  NSParagraphStyle *p = [a objectForKey: NSParagraphStyleAttributeName];
  if (f == nil)
    f = [self defaultFont];
  if (p == nil)
    p = [NSParagraphStyle defaultParagraphStyle];
  [self setOverride: [NSDictionary dictionaryWithObjectsAndKeys:
      [f fontName], @"Font",
      [NSString stringWithFormat: @"%g", (double)[f pointSize]], @"Size",
      [NSString stringWithFormat: @"%d", (int)[p alignment]], @"Align",
      [NSString stringWithFormat: @"%g", (double)[p firstLineHeadIndent]], @"First",
      [NSString stringWithFormat: @"%g", (double)[p headIndent]], @"Head",
      [NSString stringWithFormat: @"%g", (double)[p tailIndent]], @"Tail",
      [NSString stringWithFormat: @"%g", (double)[p paragraphSpacingBefore]], @"Before",
      [NSString stringWithFormat: @"%g", (double)[p paragraphSpacing]], @"After",
      [NSString stringWithFormat: @"%g", (double)[p lineHeightMultiple]], @"Multiple",
      nil] forStyle: name];
}

+ (void) resetStyle: (NSString *)name
{
  [self setOverride: nil forStyle: name];
}

static BOOL sameStyle(NSDictionary *a, NSDictionary *b)
{
  NSFont *fa = [a objectForKey: NSFontAttributeName];
  NSFont *fb = [b objectForKey: NSFontAttributeName];
  NSParagraphStyle *pa = [a objectForKey: NSParagraphStyleAttributeName];
  NSParagraphStyle *pb = [b objectForKey: NSParagraphStyleAttributeName];
  if (pa == nil)
    pa = [NSParagraphStyle defaultParagraphStyle];
  if (pb == nil)
    pb = [NSParagraphStyle defaultParagraphStyle];
  return [[fa fontName] isEqualToString: [fb fontName]]
    && fabs([fa pointSize] - [fb pointSize]) < 0.5
    && [pa alignment] == [pb alignment]
    && fabs([pa headIndent] - [pb headIndent]) < 0.5
    && fabs([pa firstLineHeadIndent] - [pb firstLineHeadIndent]) < 0.5;
}

+ (void) restyleParagraphsIn: (NSTextView *)tv
                       from: (NSDictionary *)oldAttrs
                         to: (NSString *)name
{
  NSTextStorage *ts = [tv textStorage];
  NSDictionary *na = [self attributesForStyle: name];
  NSString *s = [ts string];
  NSUInteger loc = 0, len = [s length];
  NSRange all = NSMakeRange(0, len);

  if (len == 0 || ![tv shouldChangeTextInRange: all replacementString: nil])
    return;
  [ts beginEditing];
  while (loc < len)
    {
      NSRange pr = [s paragraphRangeForRange: NSMakeRange(loc, 0)];
      NSDictionary *a = [ts attributesAtIndex: pr.location
                               effectiveRange: NULL];
      if (sameStyle(a, oldAttrs))
        [ts addAttributes: na range: pr];
      if (pr.length == 0)
        break;
      loc = NSMaxRange(pr);
    }
  [ts endEditing];
  [tv didChangeText];
}

/* Guess the style of a run: an explicit tag wins, otherwise compare
 * font size/traits and indents with each style definition. */
+ (NSString *) styleNameForAttributes: (NSDictionary *)attrs
{
  NSString *tag = [attrs objectForKey: BLStyleAttributeName];
  NSFont *f = [attrs objectForKey: NSFontAttributeName];
  NSParagraphStyle *p = [attrs objectForKey: NSParagraphStyleAttributeName];
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSEnumerator *e;
  NSString *n;

  if (tag != nil)
    return tag;
  if (f == nil)
    return @"Normal";
  if (p == nil)
    p = [NSParagraphStyle defaultParagraphStyle];

  e = [[self styleNames] objectEnumerator];
  while ((n = [e nextObject]) != nil)
    {
      NSDictionary *sa = [self attributesForStyle: n];
      NSFont *sf = [sa objectForKey: NSFontAttributeName];
      NSParagraphStyle *sp = [sa objectForKey: NSParagraphStyleAttributeName];
      NSFontTraitMask m = NSBoldFontMask | NSItalicFontMask;

      if (fabs([sf pointSize] - [f pointSize]) < 0.5
          && ([fm traitsOfFont: sf] & m) == ([fm traitsOfFont: f] & m)
          && fabs([sp headIndent] - [p headIndent]) < 0.5
          && fabs([sp firstLineHeadIndent] - [p firstLineHeadIndent]) < 0.5
          && [sp alignment] == [p alignment])
        return n;
    }
  return BLCustomStyleName;
}

+ (void) applyStyle: (NSString *)name toTextView: (NSTextView *)tv
{
  NSTextStorage *ts = [tv textStorage];
  NSString *s = [ts string];
  NSRange r = [s paragraphRangeForRange: [tv selectedRange]];
  NSDictionary *attrs = [self attributesForStyle: name];
  BOOL bullet = [name isEqualToString: @"Bullet"];
  NSMutableAttributedString *m;
  NSUInteger loc;

  if (![[self styleNames] containsObject: name])
    return;

  if (r.length == 0)
    {
      /* empty document / empty last line: only typing attributes */
      [tv setTypingAttributes: attrs];
      return;
    }

  /* Build the restyled paragraphs, adding or removing bullets. */
  m = [[[ts attributedSubstringFromRange: r] mutableCopy] autorelease];
  loc = 0;
  while (loc < [m length])
    {
      NSRange pr = [[m string] paragraphRangeForRange: NSMakeRange(loc, 0)];
      BOOL has = [[[m string] substringFromIndex: pr.location]
                   hasPrefix: bulletPrefix];
      if (bullet && !has)
        {
          [m replaceCharactersInRange: NSMakeRange(pr.location, 0)
                           withString: bulletPrefix];
          pr.length += [bulletPrefix length];
        }
      else if (!bullet && has)
        {
          [m deleteCharactersInRange:
               NSMakeRange(pr.location, [bulletPrefix length])];
          pr.length -= [bulletPrefix length];
        }
      if (pr.length == 0)
        break;
      loc = NSMaxRange(pr);
    }
  [m setAttributes: attrs range: NSMakeRange(0, [m length])];

  if ([[m string] isEqualToString: [s substringWithRange: r]])
    {
      if (![tv shouldChangeTextInRange: r replacementString: nil])
        return;
      [ts beginEditing];
      [ts setAttributes: attrs range: r];
      [ts endEditing];
    }
  else
    {
      if (![tv shouldChangeTextInRange: r replacementString: [m string]])
        return;
      [ts beginEditing];
      [ts replaceCharactersInRange: r withAttributedString: m];
      [ts endEditing];
      [tv setSelectedRange: NSMakeRange(r.location, [m length]
                                        ? [m length] - 1 : 0)];
    }
  [tv didChangeText];
  [tv setTypingAttributes: attrs];
}

@end
