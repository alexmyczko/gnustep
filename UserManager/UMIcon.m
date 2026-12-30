#import "UMIcon.h"

static void person(double cx, double base, double k, NSColor *top, NSColor *bottom)
{
  NSBezierPath *p;
  NSGradient *g = [[[NSGradient alloc] initWithStartingColor: top endingColor: bottom] autorelease];
  /* shoulders */
  p = [NSBezierPath bezierPath];
  [p moveToPoint: NSMakePoint(cx - 11 * k, base)];
  [p curveToPoint: NSMakePoint(cx + 11 * k, base)
    controlPoint1: NSMakePoint(cx - 11 * k, base + 15 * k)
    controlPoint2: NSMakePoint(cx + 11 * k, base + 15 * k)];
  [p closePath];
  [g drawInBezierPath: p angle: -90];
  [[NSColor colorWithCalibratedWhite: 0.1 alpha: 0.8] set];
  [p setLineWidth: 0.8 * k];
  [p stroke];
  /* head */
  p = [NSBezierPath bezierPathWithOvalInRect:
         NSMakeRect(cx - 5.5 * k, base + 12.5 * k, 11 * k, 11 * k)];
  g = [[[NSGradient alloc] initWithStartingColor:
          [NSColor colorWithCalibratedRed: 1.0 green: 0.88 blue: 0.75 alpha: 1]
                                     endingColor:
          [NSColor colorWithCalibratedRed: 0.85 green: 0.65 blue: 0.5 alpha: 1]] autorelease];
  [g drawInBezierPath: p angle: -90];
  [[NSColor colorWithCalibratedWhite: 0.1 alpha: 0.8] set];
  [p setLineWidth: 0.8 * k];
  [p stroke];
}

NSImage *UMIconImage(double size)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(size, size)] autorelease];
  double k = size / 48.0;
  NSBezierPath *p;
  NSRect page;
  int i;
  [img lockFocus];
  [[NSColor clearColor] set];
  NSRectFillUsingOperation(NSMakeRect(0, 0, size, size), NSCompositeCopy);
  /* a page (the special files) behind the people */
  page = NSMakeRect(24 * k, 18 * k, 21 * k, 27 * k);
  [[NSColor colorWithCalibratedWhite: 0.97 alpha: 1] set];
  NSRectFill(page);
  [[NSColor colorWithCalibratedWhite: 0.3 alpha: 1] set];
  NSFrameRectWithWidth(page, 0.8 * k);
  [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1] set];
  for (i = 0; i < 6; i++)
    NSRectFill(NSMakeRect(27 * k, (40 - i * 3.6) * k, (i % 3 == 2 ? 10 : 15) * k, 1.2 * k));
  /* two people */
  person(30 * k, 3 * k, 0.85 * k,
         [NSColor colorWithCalibratedRed: 0.55 green: 0.8 blue: 0.55 alpha: 1],
         [NSColor colorWithCalibratedRed: 0.15 green: 0.45 blue: 0.2 alpha: 1]);
  person(16 * k, 2 * k, 1.0 * k,
         [NSColor colorWithCalibratedRed: 0.55 green: 0.7 blue: 0.95 alpha: 1],
         [NSColor colorWithCalibratedRed: 0.12 green: 0.25 blue: 0.6 alpha: 1]);
  /* a key */
  [[NSColor colorWithCalibratedRed: 0.95 green: 0.75 blue: 0.15 alpha: 1] set];
  p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(36 * k, 4 * k, 8 * k, 8 * k)];
  [p fill];
  NSRectFill(NSMakeRect(29 * k, 7 * k, 8 * k, 2 * k));
  NSRectFill(NSMakeRect(29 * k, 5 * k, 1.6 * k, 2 * k));
  NSRectFill(NSMakeRect(32 * k, 5 * k, 1.6 * k, 2 * k));
  [[NSColor colorWithCalibratedRed: 0.5 green: 0.35 blue: 0.0 alpha: 1] set];
  [p setLineWidth: 0.7 * k];
  [p stroke];
  [[NSColor colorWithCalibratedWhite: 0.97 alpha: 1] set];
  [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(39.5 * k, 7 * k, 2.2 * k, 2.2 * k)] fill];
  [img unlockFocus];
  return img;
}

void UMWriteIcon(NSString *path)
{
  NSImage *img = UMIconImage(48);
  NSData *d = [img TIFFRepresentation];
  [d writeToFile: path atomically: YES];
}
