#import "SSIcons.h"

static NSColor *gray(float w) { return [NSColor colorWithCalibratedWhite: w alpha: 1]; }
static NSColor *rgb(float r, float g, float b)
{
  return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1];
}

static void poly(NSPoint *p, int n, NSColor *fill, NSColor *stroke, float lw)
{
  NSBezierPath *b = [NSBezierPath bezierPath];
  int i;
  [b moveToPoint: p[0]];
  for (i = 1; i < n; i++)
    [b lineToPoint: p[i]];
  [b closePath];
  if (fill)
    {
      [fill set];
      [b fill];
    }
  if (stroke)
    {
      [stroke set];
      [b setLineWidth: lw];
      [b stroke];
    }
}

static void line(float x0, float y0, float x1, float y1, NSColor *c, float w)
{
  NSBezierPath *b = [NSBezierPath bezierPath];
  [b moveToPoint: NSMakePoint(x0, y0)];
  [b lineToPoint: NSMakePoint(x1, y1)];
  [b setLineWidth: w];
  [c set];
  [b stroke];
}

static void rect(NSRect r, NSColor *fill, NSColor *stroke)
{
  if (fill)
    {
      [fill set];
      NSRectFill(r);
    }
  if (stroke)
    {
      [stroke set];
      NSFrameRect(r);
    }
}

/* a sheet of paper with text lines; origin bottom left */
static void page(NSRect r, BOOL lines)
{
  NSPoint p[5];
  float f = r.size.width * 0.25;
  p[0] = NSMakePoint(r.origin.x, r.origin.y);
  p[1] = NSMakePoint(NSMaxX(r), r.origin.y);
  p[2] = NSMakePoint(NSMaxX(r), NSMaxY(r) - f);
  p[3] = NSMakePoint(NSMaxX(r) - f, NSMaxY(r));
  p[4] = NSMakePoint(r.origin.x, NSMaxY(r));
  poly(p, 5, gray(1), gray(0.15), 1);
  {
    NSPoint q[3] = { NSMakePoint(NSMaxX(r) - f, NSMaxY(r)),
                     NSMakePoint(NSMaxX(r) - f, NSMaxY(r) - f),
                     NSMakePoint(NSMaxX(r), NSMaxY(r) - f) };
    poly(q, 3, gray(0.8), gray(0.15), 1);
  }
  if (lines)
    {
      float y;
      for (y = NSMaxY(r) - f - 4; y > r.origin.y + 4; y -= 4)
        line(r.origin.x + 4, y, NSMaxX(r) - 4 - (((int)y) % 3) * 3, y,
             gray(0.35), 1.2);
    }
}

static NSImage *draw(NSSize s, void (*fn)(NSSize, void *), void *ctx)
{
  NSImage *img = [[NSImage alloc] initWithSize: s];
  [img lockFocus];
  [[NSColor clearColor] set];
  NSRectFillUsingOperation(NSMakeRect(0, 0, s.width, s.height), NSCompositeCopy);
  fn(s, ctx);
  [img unlockFocus];
  return [img autorelease];
}

/* ------------------------------------------------------------------ */

static void drawScanner(NSSize s, void *ctx)
{
  float k = s.width / 64.0;
  /* base (perspective box) */
  NSPoint top[4] = { {6*k, 22*k}, {44*k, 14*k}, {60*k, 26*k}, {22*k, 34*k} };
  NSPoint front[4] = { {6*k, 22*k}, {44*k, 14*k}, {44*k, 6*k}, {6*k, 14*k} };
  NSPoint side[4] = { {44*k, 14*k}, {60*k, 26*k}, {60*k, 18*k}, {44*k, 6*k} };
  NSPoint glass[4] = { {12*k, 23*k}, {42*k, 17*k}, {54*k, 26*k}, {24*k, 32*k} };
  NSPoint lid[4] = { {22*k, 34*k}, {60*k, 26*k}, {52*k, 60*k}, {16*k, 62*k} };
  NSPoint lidIn[4] = { {25*k, 36*k}, {56*k, 29*k}, {50*k, 57*k}, {19*k, 59*k} };
  poly(front, 4, gray(0.25), gray(0.05), 1);
  poly(side, 4, gray(0.15), gray(0.05), 1);
  poly(top, 4, gray(0.45), gray(0.05), 1);
  poly(glass, 4, rgb(0.55, 0.7, 0.8), gray(0.1), 1);
  /* scan light */
  line(20*k, 21.5*k, 31*k, 30*k, rgb(0.3, 1, 0.4), 2.2*k);
  /* text emerging on the glass */
  line(30*k, 24*k, 44*k, 21*k, gray(0.2), 1.1*k);
  line(33*k, 26.5*k, 46*k, 23.6*k, gray(0.2), 1.1*k);
  line(36*k, 29*k, 48*k, 26.3*k, gray(0.2), 1.1*k);
  poly(lid, 4, gray(0.75), gray(0.05), 1);
  poly(lidIn, 4, gray(0.97), nil, 0);
  /* LED */
  rect(NSMakeRect(38*k, 9*k, 3*k, 2*k), rgb(0.2, 0.9, 0.2), nil);
}

static void drawDoc(NSSize s, void *ctx)
{
  float k = s.width / 64.0;
  page(NSMakeRect(12*k, 4*k, 40*k, 54*k), YES);
  /* "OCR" beam across the page */
  [[NSColor colorWithCalibratedRed: 0.2 green: 0.9 blue: 0.3 alpha: 0.55] set];
  NSRectFillUsingOperation(NSMakeRect(8*k, 26*k, 48*k, 5*k), NSCompositeSourceOver);
  line(8*k, 28.5*k, 56*k, 28.5*k, rgb(0.1, 0.6, 0.2), 1);
}

NSImage *SSAppIcon(void)
{
  static NSImage *i = nil;
  if (i == nil)
    i = [draw(NSMakeSize(64, 64), drawScanner, NULL) retain];
  return i;
}

NSImage *SSDocIcon(void)
{
  static NSImage *i = nil;
  if (i == nil)
    i = [draw(NSMakeSize(64, 64), drawDoc, NULL) retain];
  return i;
}

/* ------------------------------------------------------------------ */

static void arrow(float x0, float y0, float x1, float y1, NSColor *c)
{
  float dx = x1 - x0, dy = y1 - y0, l = sqrt(dx * dx + dy * dy);
  NSPoint h[3];
  line(x0, y0, x1, y1, c, 2);
  if (l <= 0)
    return;
  dx /= l; dy /= l;
  h[0] = NSMakePoint(x1 + dx * 2, y1 + dy * 2);
  h[1] = NSMakePoint(x1 - dx * 5 - dy * 4, y1 - dy * 5 + dx * 4);
  h[2] = NSMakePoint(x1 - dx * 5 + dy * 4, y1 - dy * 5 - dx * 4);
  poly(h, 3, c, nil, 0);
}

static void drawFilter(NSSize s, void *ctx)
{
  NSString *g = ctx;
  NSRect pr = NSMakeRect(9, 5, 26, 34);
  NSColor *red = rgb(0.8, 0.1, 0.1), *blue = rgb(0.1, 0.3, 0.8);

  if ([g isEqual: @"sheet"])
    {
      page(NSMakeRect(3, 6, 18, 28), YES);
      page(NSMakeRect(23, 6, 18, 28), YES);
    }
  else if ([g isEqual: @"pre"] || [g isEqual: @"post"])
    {
      NSBezierPath *b = [NSBezierPath bezierPath];
      page(NSMakeRect(14, 4, 22, 30), YES);
      [b appendBezierPathWithArcWithCenter: NSMakePoint(12, 30) radius: 8
                                startAngle: 200 endAngle: 20 clockwise: YES];
      [b setLineWidth: 2];
      [blue set];
      [b stroke];
      arrow(18, 34, 20, 30, blue);
      [[g isEqual: @"pre"] ? @"1" : @"2"
        drawAtPoint: NSMakePoint(3, 3)
        withAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
                          [NSFont boldSystemFontOfSize: 12], NSFontAttributeName,
                          red, NSForegroundColorAttributeName, nil]];
    }
  else if ([g isEqual: @"black"])
    {
      page(pr, YES);
      rect(NSMakeRect(pr.origin.x + 1, pr.origin.y + 1, 6, 26), gray(0.05), nil);
      line(4, 4, 40, 40, red, 2.5);
    }
  else if ([g isEqual: @"filters"])
    {
      int i;
      page(pr, NO);
      srandom(7);
      for (i = 0; i < 24; i++)
        rect(NSMakeRect(pr.origin.x + 3 + random() % 20, pr.origin.y + 3 + random() % 22,
                        1 + random() % 2, 1 + random() % 2), gray(0.1), nil);
      line(4, 4, 40, 40, red, 2.5);
    }
  else if ([g isEqual: @"mask"])
    {
      NSBezierPath *b = [NSBezierPath bezierPathWithRect: NSMakeRect(13, 9, 18, 22)];
      CGFloat dash[2] = { 3, 2 };
      page(pr, YES);
      [b setLineDash: dash count: 2 phase: 0];
      [b setLineWidth: 1.5];
      [red set];
      [b stroke];
    }
  else if ([g isEqual: @"deskew"])
    {
      NSAffineTransform *t = [NSAffineTransform transform];
      [NSGraphicsContext saveGraphicsState];
      [t translateXBy: 22 yBy: 22];
      [t rotateByDegrees: -12];
      [t translateXBy: -22 yBy: -22];
      [t concat];
      page(pr, YES);
      [NSGraphicsContext restoreGraphicsState];
      line(6, 40, 6, 4, blue, 1.5);
      line(38, 40, 38, 4, blue, 1.5);
    }
  else if ([g isEqual: @"border"])
    {
      page(pr, YES);
      rect(NSInsetRect(pr, 3, 3), nil, red);
      rect(NSMakeRect(4, 18, 6, 8), gray(1), gray(0.4));
    }
}

NSImage *SSFilterIcon(NSString *group)
{
  static NSMutableDictionary *cache = nil;
  NSImage *i;
  if (cache == nil)
    cache = [NSMutableDictionary new];
  i = [cache objectForKey: group];
  if (i == nil)
    {
      i = draw(NSMakeSize(44, 44), drawFilter, group);
      [cache setObject: i forKey: group];
    }
  return i;
}

static void drawButton(NSSize s, void *ctx)
{
  NSString *n = ctx;
  page(NSMakeRect(8, 4, 30, 40), YES);
  if ([n isEqual: @"preview"])
    {
      NSBezierPath *b = [NSBezierPath bezierPathWithOvalInRect:
                           NSMakeRect(20, 18, 16, 16)];
      [[NSColor colorWithCalibratedRed: 0.7 green: 0.85 blue: 1 alpha: 0.6] set];
      [b fill];
      [b setLineWidth: 2.5];
      [gray(0.1) set];
      [b stroke];
      line(33, 20, 43, 8, gray(0.1), 4);
    }
  else
    {
      [[NSColor colorWithCalibratedRed: 0.2 green: 0.9 blue: 0.3 alpha: 0.6] set];
      NSRectFillUsingOperation(NSMakeRect(4, 20, 40, 6), NSCompositeSourceOver);
      line(4, 23, 44, 23, rgb(0.1, 0.6, 0.2), 1.5);
    }
}

NSImage *SSButtonIcon(NSString *name)
{
  return draw(NSMakeSize(48, 48), drawButton, name);
}

BOOL SSWriteIcons(NSString *dir)
{
  NSData *a = [SSAppIcon() TIFFRepresentation];
  NSData *d = [SSDocIcon() TIFFRepresentation];
  return [a writeToFile: [dir stringByAppendingPathComponent: @"ScanStep.tiff"]
             atomically: YES]
    && [d writeToFile: [dir stringByAppendingPathComponent: @"ScanStepDoc.tiff"]
           atomically: YES];
}
