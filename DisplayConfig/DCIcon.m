#import "DCIcon.h"

static void monitor(NSRect r, NSColor *screenTop, NSColor *screenBottom, double k)
{
  NSRect bezel = r, screen, stand, foot;
  NSGradient *g;
  /* stand */
  stand = NSMakeRect(NSMidX(r) - 2.5 * k, r.origin.y - 5 * k, 5 * k, 5 * k);
  foot = NSMakeRect(NSMidX(r) - 9 * k, r.origin.y - 7 * k, 18 * k, 2.5 * k);
  [[NSColor colorWithCalibratedWhite: 0.35 alpha: 1] set];
  NSRectFill(stand);
  [[NSColor colorWithCalibratedWhite: 0.25 alpha: 1] set];
  NSRectFill(foot);
  /* bezel */
  g = [[[NSGradient alloc] initWithStartingColor:
          [NSColor colorWithCalibratedWhite: 0.55 alpha: 1]
                                     endingColor:
          [NSColor colorWithCalibratedWhite: 0.25 alpha: 1]] autorelease];
  [g drawInRect: bezel angle: -90];
  [[NSColor blackColor] set];
  NSFrameRectWithWidth(bezel, 1 * k);
  screen = NSInsetRect(bezel, 2.5 * k, 2.5 * k);
  g = [[[NSGradient alloc] initWithStartingColor: screenTop
                                     endingColor: screenBottom] autorelease];
  [g drawInRect: screen angle: -90];
  [[NSColor colorWithCalibratedWhite: 0 alpha: 0.6] set];
  NSFrameRectWithWidth(screen, 0.6 * k);
}

NSImage *DCIconImage(double size)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(size, size)] autorelease];
  double k = size / 48.0;
  [img lockFocus];
  [[NSColor clearColor] set];
  NSRectFillUsingOperation(NSMakeRect(0, 0, size, size), NSCompositeCopy);
  /* back monitor (smaller, portrait-ish) */
  monitor(NSMakeRect(25 * k, 17 * k, 21 * k, 26 * k),
          [NSColor colorWithCalibratedRed: 0.55 green: 0.75 blue: 0.95 alpha: 1],
          [NSColor colorWithCalibratedRed: 0.15 green: 0.30 blue: 0.60 alpha: 1], k);
  /* front monitor */
  monitor(NSMakeRect(2 * k, 12 * k, 30 * k, 21 * k),
          [NSColor colorWithCalibratedRed: 0.98 green: 0.85 blue: 0.45 alpha: 1],
          [NSColor colorWithCalibratedRed: 0.85 green: 0.40 blue: 0.15 alpha: 1], k);
  /* brightness sun on the front screen */
  {
    NSPoint c = NSMakePoint(17 * k, 22.5 * k);
    NSBezierPath *p = [NSBezierPath bezierPathWithOvalInRect:
                         NSMakeRect(c.x - 3.2 * k, c.y - 3.2 * k, 6.4 * k, 6.4 * k)];
    int i;
    [[NSColor colorWithCalibratedWhite: 1 alpha: 0.95] set];
    [p fill];
    p = [NSBezierPath bezierPath];
    [p setLineWidth: 1.2 * k];
    for (i = 0; i < 8; i++)
      {
        double a = i * M_PI / 4;
        [p moveToPoint: NSMakePoint(c.x + cos(a) * 4.6 * k, c.y + sin(a) * 4.6 * k)];
        [p lineToPoint: NSMakePoint(c.x + cos(a) * 6.6 * k, c.y + sin(a) * 6.6 * k)];
      }
    [p stroke];
  }
  [img unlockFocus];
  return img;
}

BOOL DCWriteIcon(NSString *path)
{
  NSImage *img = DCIconImage(48);
  NSBitmapImageRep *rep;
  [img lockFocus];
  rep = [[[NSBitmapImageRep alloc] initWithFocusedViewRect:
            NSMakeRect(0, 0, 48, 48)] autorelease];
  [img unlockFocus];
  return [[rep TIFFRepresentation] writeToFile: path atomically: YES];
}
