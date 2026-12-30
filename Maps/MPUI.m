#import "MPUI.h"

NSFont *MPFont(CGFloat size, MPWeight w)
{
  static NSMutableDictionary *cache = nil;
  if (!cache) cache = [NSMutableDictionary new];
  NSString *key = [NSString stringWithFormat:@"%g-%d", size, w];
  NSFont *f = [cache objectForKey:key];
  if (f) return f;
  NSString *name = @"Inter-Regular";
  if (w >= 700) name = @"Inter-Bold";
  else if (w >= 600) name = @"Inter-SemiBold";
  else if (w >= 500) name = @"Inter-Medium";
  if (size >= 20 && w >= 600) name = (w >= 700) ? @"InterDisplay-Bold" : @"InterDisplay-SemiBold";
  f = [NSFont fontWithName:name size:size];
  if (!f) f = [NSFont fontWithName:@"Cantarell-Regular" size:size];
  if (!f) f = (w >= 600) ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
  [cache setObject:f forKey:key];
  return f;
}

NSColor *MPHexA(unsigned int v, CGFloat a)
{
  return [NSColor colorWithCalibratedRed:((v >> 16) & 255) / 255.0
                                   green:((v >> 8) & 255) / 255.0
                                    blue:(v & 255) / 255.0 alpha:a];
}
NSColor *MPHex(unsigned int v) { return MPHexA(v, 1); }

NSColor *MPAccent(void)      { static NSColor *c; if (!c) c = [MPHex(0x3366CC) retain]; return c; }
NSColor *MPLabel(void)     { return [NSColor controlTextColor]; }
NSColor *MPSecondary(void) { return [NSColor darkGrayColor]; }
NSColor *MPTertiary(void)  { return [NSColor grayColor]; }
NSColor *MPSeparator(void) { return [NSColor controlShadowColor]; }
NSColor *MPFill(void)      { return [NSColor controlHighlightColor]; }
NSColor *MPCard(void)      { return [NSColor windowBackgroundColor]; }

NSFont *MPUIFont(CGFloat size, BOOL bold)
{
  return bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
}

NSImage *MPGlyphImage(NSString *g, CGFloat s, NSColor *c)
{
  static NSMutableDictionary *cache = nil;
  if (!g) return nil;
  if (!cache) cache = [NSMutableDictionary new];
  if (!c) c = [NSColor controlTextColor];
  NSString *key = [NSString stringWithFormat:@"%@|%g|%@", g, s, [c description]];
  NSImage *img = [cache objectForKey:key];
  if (img) return img;
  extern void MPDrawGlyphForImage(NSString *, NSRect, NSColor *);
  img = [[[NSImage alloc] initWithSize:NSMakeSize(s, s)] autorelease];
  [img lockFocus];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:0 yBy:s]; [t scaleXBy:1 yBy:-1]; [t concat];
  MPDrawGlyphForImage(g, NSMakeRect(0, 0, s, s), c);
  [img unlockFocus];
  [cache setObject:img forKey:key];
  return img;
}

void MPDrawButton(NSRect r, NSView *v, NSString *title, NSImage *img, NSCellImagePosition pos,
                  BOOL pressed, BOOL on, BOOL enabled, NSFont *f)
{
  static NSButtonCell *cell = nil;
  if (!cell)
    {
      cell = [[NSButtonCell alloc] initTextCell:@""];
      [cell setButtonType:NSPushOnPushOffButton];
      [cell setBordered:YES];
    }
  [cell setFont:f ? f : MPUIFont(0, NO)];
  [cell setTitle:title ? title : @""];
  [cell setImage:img];
  [cell setImagePosition:img ? (title ? pos : NSImageOnly) : NSNoImage];
  [cell setEnabled:enabled];
  [cell setState:on ? NSOnState : NSOffState];
  [cell setHighlighted:pressed];
  [cell drawWithFrame:r inView:v];
}

NSBezierPath *MPRoundPath(NSRect r, CGFloat rad)
{
  if (rad * 2 > r.size.width) rad = r.size.width / 2;
  if (rad * 2 > r.size.height) rad = r.size.height / 2;
  return [NSBezierPath bezierPathWithRoundedRect:r xRadius:rad yRadius:rad];
}

void MPFillRound(NSRect r, CGFloat rad, NSColor *c)
{
  [c set];
  [MPRoundPath(r, rad) fill];
}

void MPStrokeRound(NSRect r, CGFloat rad, NSColor *c, CGFloat w)
{
  NSBezierPath *p = MPRoundPath(NSInsetRect(r, w / 2, w / 2), rad);
  [p setLineWidth:w];
  [c set];
  [p stroke];
}

void MPDrawSoftShadow(NSRect r, CGFloat rad, CGFloat strength)
{
  int i, n = 7;
  for (i = n; i >= 1; i--)
    {
      NSRect s = NSOffsetRect(NSInsetRect(r, -i * 1.2, -i * 1.2), 0, 2 + i * 0.4);
      MPFillRound(s, rad + i * 1.2, [NSColor colorWithCalibratedWhite:0 alpha:strength / (i + 1.5)]);
    }
}

void MPDrawCard(NSRect r, CGFloat rad)
{
  MPDrawSoftShadow(r, rad, 0.05);
  MPFillRound(r, rad, MPCard());
  MPStrokeRound(r, rad, [NSColor colorWithCalibratedWhite:0 alpha:0.06], 1);
}

NSDictionary *MPAttrs(NSFont *f, NSColor *c)
{
  return [NSDictionary dictionaryWithObjectsAndKeys:f, NSFontAttributeName,
                       c, NSForegroundColorAttributeName, nil];
}

CGFloat MPTextWidth(NSString *s, NSFont *f)
{
  if (![s length]) return 0;
  return [s sizeWithAttributes:MPAttrs(f, MPLabel())].width;
}

NSString *MPTruncate(NSString *s, NSFont *f, CGFloat width)
{
  if (!s) return @"";
  if (MPTextWidth(s, f) <= width) return s;
  NSUInteger lo = 0, hi = [s length];
  while (lo < hi)
    {
      NSUInteger mid = (lo + hi + 1) / 2;
      NSString *t = [[s substringToIndex:mid] stringByAppendingString:@"…"];
      if (MPTextWidth(t, f) <= width) lo = mid; else hi = mid - 1;
    }
  NSString *head = [[s substringToIndex:lo]
                     stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  return [head stringByAppendingString:@"…"];
}

CGFloat MPDrawText(NSString *s, NSPoint p, NSFont *f, NSColor *c, CGFloat maxW)
{
  if (![s length]) return 0;
  if (maxW > 0) s = MPTruncate(s, f, maxW);
  NSDictionary *a = MPAttrs(f, c);
  [s drawAtPoint:p withAttributes:a];
  return [s sizeWithAttributes:a].width;
}

void MPDrawTextCentered(NSString *s, NSRect r, NSFont *f, NSColor *c)
{
  if (![s length]) return;
  s = MPTruncate(s, f, r.size.width);
  NSSize sz = [s sizeWithAttributes:MPAttrs(f, c)];
  [s drawAtPoint:NSMakePoint(NSMidX(r) - sz.width / 2, NSMidY(r) - sz.height / 2)
  withAttributes:MPAttrs(f, c)];
}

static NSLayoutManager *layoutFor(NSString *s, NSFont *f, NSColor *c, CGFloat width,
                                  NSTextContainer **tcOut)
{
  static NSTextStorage *ts; static NSLayoutManager *lm; static NSTextContainer *tc;
  if (!ts)
    {
      ts = [NSTextStorage new]; lm = [NSLayoutManager new];
      tc = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(100, 1e7)];
      [tc setLineFragmentPadding:0];
      [lm addTextContainer:tc]; [ts addLayoutManager:lm];
    }
  NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle new] autorelease];
  [ps setLineSpacing:[f pointSize] * 0.18];
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:f, NSFontAttributeName,
                                  c, NSForegroundColorAttributeName,
                                  ps, NSParagraphStyleAttributeName, nil];
  [tc setContainerSize:NSMakeSize(width, 1e7)];
  [ts setAttributedString:[[[NSAttributedString alloc] initWithString:s attributes:a] autorelease]];
  *tcOut = tc;
  return lm;
}

CGFloat MPWrappedHeight(NSString *s, NSFont *f, CGFloat width)
{
  static NSMutableDictionary *cache;
  if (![s length]) return 0;
  if (!cache) cache = [NSMutableDictionary new];
  NSString *key = [NSString stringWithFormat:@"%@|%g|%g|%@", [f fontName], [f pointSize], width, s];
  NSNumber *n = [cache objectForKey:key];
  if (n) return [n doubleValue];
  NSTextContainer *tc;
  NSLayoutManager *lm = layoutFor(s, f, MPLabel(), width, &tc);
  [lm glyphRangeForTextContainer:tc];
  CGFloat h = ceil([lm usedRectForTextContainer:tc].size.height);
  if ([cache count] > 500) [cache removeAllObjects];
  [cache setObject:[NSNumber numberWithDouble:h] forKey:key];
  return h;
}

void MPDrawWrapped(NSString *s, NSRect r, NSFont *f, NSColor *c)
{
  if (![s length]) return;
  NSTextContainer *tc;
  NSLayoutManager *lm = layoutFor(s, f, c, r.size.width, &tc);
  NSRange g = [lm glyphRangeForTextContainer:tc];
  [lm drawGlyphsForGlyphRange:g atPoint:r.origin];
}

void MPDrawImageFill(NSImage *img, NSRect r, CGFloat rad)
{
  NSSize s = [img size];
  if (s.width <= 0 || s.height <= 0) return;
  CGFloat sc = MAX(r.size.width / s.width, r.size.height / s.height);
  NSSize src = NSMakeSize(r.size.width / sc, r.size.height / sc);
  NSRect from = NSMakeRect((s.width - src.width) / 2, (s.height - src.height) / 2,
                           src.width, src.height);
  [NSGraphicsContext saveGraphicsState];
  [MPRoundPath(r, rad) addClip];
  [[NSGraphicsContext currentContext] setImageInterpolation:NSImageInterpolationHigh];
  [img drawInRect:r fromRect:from operation:NSCompositeSourceOver fraction:1.0
   respectFlipped:YES hints:nil];
  [NSGraphicsContext restoreGraphicsState];
}
