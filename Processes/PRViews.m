#import "PRViews.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

NSColor *PRGreen(void)
{ return [NSColor colorWithCalibratedRed: 0 green: 1 blue: 0 alpha: 1]; }
NSColor *PRDarkGreen(void)
{ return [NSColor colorWithCalibratedRed: 0 green: 0.38 blue: 0 alpha: 1]; }
NSColor *PRGridGreen(void)
{ return [NSColor colorWithCalibratedRed: 0 green: 0.42 blue: 0.22 alpha: 1]; }

@implementation PRFlippedView
- (BOOL) isFlipped { return YES; }
@end

@implementation PRMeterView
- (void) dealloc
{
  [label release];
  [super dealloc];
}

- (void) setValue: (double)v label: (NSString *)l
{
  value = v < 0 ? 0 : (v > 1 ? 1 : v);
  ASSIGN(label, l);
  [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)r
{
  NSRect b = [self bounds];
  NSDictionary *attr;
  NSSize ts;
  float textH = 16, barTop, barBottom, colW, x0, y;
  int nseg, lit, i;

  [[NSColor blackColor] set];
  NSRectFill(b);
  attr = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont boldSystemFontOfSize: 10], NSFontAttributeName,
    PRGreen(), NSForegroundColorAttributeName, nil];
  if (label)
    {
      ts = [label sizeWithAttributes: attr];
      [label drawAtPoint: NSMakePoint(NSMidX(b) - ts.width / 2, 3)
          withAttributes: attr];
    }
  /* two columns of 2px LED segments with 1px gaps, as on NT */
  barBottom = textH + 4;
  barTop = NSMaxY(b) - 6;
  colW = MIN(16, (NSWidth(b) - 24) / 2);
  x0 = NSMidX(b) - colW - 1;
  nseg = (int)((barTop - barBottom) / 3);
  lit = (int)floor(value * nseg + 0.5);
  if (value > 0 && lit == 0)
    lit = 1;
  for (i = 0; i < nseg; i++)
    {
      y = barBottom + i * 3;
      [(i < lit ? PRGreen() : PRDarkGreen()) set];
      NSRectFill(NSMakeRect(x0, y, colW, 2));
      NSRectFill(NSMakeRect(x0 + colW + 2, y, colW, 2));
    }
}
@end

@implementation PRHistoryView
- (id) initWithFrame: (NSRect)f
{
  if ((self = [super initWithFrame: f]))
    {
      [self setPanes: 1 series: 1];
      colors[0] = [PRGreen() retain];
      colors[1] = [[NSColor redColor] retain];
      colors[2] = [[NSColor yellowColor] retain];
    }
  return self;
}

- (void) dealloc
{
  int i;
  free(data);
  for (i = 0; i < PR_MAXSERIES; i++)
    [colors[i] release];
  [super dealloc];
}

- (void) setPanes: (int)p series: (int)s
{
  panes = p < 1 ? 1 : p;
  series = s < 1 ? 1 : (s > PR_MAXSERIES ? PR_MAXSERIES : s);
  free(data);
  data = calloc(panes * series * PR_HIST, sizeof(float));
  head = count = 0;
  first = 0;
  shown = 1;
  [self setNeedsDisplay: YES];
}

- (void) showPanesFrom: (int)f count: (int)n
{
  first = MAX(0, MIN(f, panes - 1));
  shown = MAX(1, MIN(n, panes - first));
  [self setNeedsDisplay: YES];
}

- (void) setColor: (NSColor *)c forSeries: (int)i
{
  if (i >= 0 && i < PR_MAXSERIES)
    ASSIGN(colors[i], c);
}

- (void) setSeries: (int)i hidden: (BOOL)h
{
  if (i >= 0 && i < PR_MAXSERIES)
    hidden[i] = h;
  [self setNeedsDisplay: YES];
}

- (void) push: (const double *)v
{
  int i;
  for (i = 0; i < panes * series; i++)
    data[i * PR_HIST + head] = (float)v[i];
  head = (head + 1) % PR_HIST;
  if (count < PR_HIST)
    count++;
  scroll = (scroll + 1) % 4;
  [self setNeedsDisplay: YES];
}

- (void) drawPane: (int)pane inRect: (NSRect)r
{
  const float grid = 12, step = 3;
  float x, y;
  int s, i;

  [[NSColor blackColor] set];
  NSRectFill(r);
  [PRGridGreen() set];
  /* the vertical grid lines scroll left with the data, as on NT */
  for (x = NSMaxX(r) - scroll * step; x >= NSMinX(r); x -= grid)
    NSRectFill(NSMakeRect(floor(x), NSMinY(r), 1, NSHeight(r)));
  for (y = NSMinY(r); y <= NSMaxY(r); y += grid)
    NSRectFill(NSMakeRect(NSMinX(r), floor(y), NSWidth(r), 1));

  for (s = series - 1; s >= 0; s--)
    {
      float *d = data + (pane * series + s) * PR_HIST;
      NSBezierPath *path;
      int n = MIN(count, (int)(NSWidth(r) / step) + 2);
      if (hidden[s] || n < 1)
        continue;
      path = [NSBezierPath bezierPath];
      for (i = 0; i < n; i++)
        {
          float val = d[(head - 1 - i + PR_HIST) % PR_HIST];
          NSPoint p = NSMakePoint(NSMaxX(r) - 1 - i * step,
                                  NSMinY(r) + 1 + val * (NSHeight(r) - 2));
          if (p.x < NSMinX(r))
            p.x = NSMinX(r);
          if (i == 0)
            [path moveToPoint: p];
          else
            [path lineToPoint: p];
        }
      [colors[s] set];
      [path setLineWidth: 1];
      [path stroke];
    }
}

- (void) drawRect: (NSRect)dirty
{
  NSRect b = [self bounds];
  int cols, rows, i;
  float w, h;

  [[NSColor blackColor] set];
  NSRectFill(b);
  if (shown == 1)
    {
      [self drawPane: first inRect: b];
      return;
    }
  cols = (int)ceil(sqrt(shown * NSWidth(b) / MAX(1, NSHeight(b)) / 2.0));
  cols = MAX(1, MIN(cols, shown));
  rows = (shown + cols - 1) / cols;
  w = NSWidth(b) / cols;
  h = NSHeight(b) / rows;
  for (i = 0; i < shown; i++)
    {
      NSRect r = NSMakeRect(NSMinX(b) + (i % cols) * w + 1,
                            NSMaxY(b) - (i / cols + 1) * h + 1,
                            w - 2, h - 2);
      NSGraphicsContext *ctx = [NSGraphicsContext currentContext];
      [ctx saveGraphicsState];
      NSRectClip(r);
      [self drawPane: first + i inRect: r];
      [ctx restoreGraphicsState];
    }
}
@end

NSImage *PRAppIcon(void)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(48, 48)] autorelease];
  NSBezierPath *p;
  NSRect screen = NSMakeRect(7, 14, 34, 26);
  float x;
  static const float pts[] = {0.2, 0.35, 0.3, 0.7, 0.55, 0.45, 0.8, 0.6, 0.4, 0.5, 0.65, 0.9};
  int i;

  [img lockFocus];
  /* monitor bezel */
  [[NSColor colorWithCalibratedWhite: 0.25 alpha: 1] set];
  NSRectFill(NSMakeRect(18, 5, 12, 6));
  [[NSColor colorWithCalibratedWhite: 0.45 alpha: 1] set];
  NSRectFill(NSMakeRect(12, 3, 24, 3));
  p = [NSBezierPath bezierPathWithRect: NSMakeRect(3, 10, 42, 34)];
  [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1] set];
  [p fill];
  [[NSColor colorWithCalibratedWhite: 0.2 alpha: 1] set];
  [p setLineWidth: 1.5];
  [p stroke];
  [[NSColor blackColor] set];
  NSRectFill(screen);
  [PRGridGreen() set];
  for (x = NSMinX(screen) + 5; x < NSMaxX(screen); x += 6)
    NSRectFill(NSMakeRect(x, NSMinY(screen), 1, NSHeight(screen)));
  for (x = NSMinY(screen) + 5; x < NSMaxY(screen); x += 6)
    NSRectFill(NSMakeRect(NSMinX(screen), x, NSWidth(screen), 1));
  p = [NSBezierPath bezierPath];
  for (i = 0; i < 12; i++)
    {
      NSPoint q = NSMakePoint(NSMinX(screen) + 1 + i * 3,
                              NSMinY(screen) + 2 + pts[i] * (NSHeight(screen) - 4));
      if (i == 0) [p moveToPoint: q]; else [p lineToPoint: q];
    }
  [PRGreen() set];
  [p setLineWidth: 1.5];
  [p stroke];
  [img unlockFocus];
  return img;
}
