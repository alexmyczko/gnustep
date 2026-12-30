#import "DCLayoutView.h"
#import "DCOutput.h"
#include <math.h>

#define MARGIN 24.0
#define TRAY 52.0
#define SNAP 10.0

static NSRect logicalRect(DCOutput *o, BOOL useScale)
{
  NSSize s = [o logicalSizeWithScale: useScale];
  return NSMakeRect(o->x, o->y, s.width, s.height);
}

@implementation DCLayoutView

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)e { return YES; }

- (void) dealloc
{
  [outputs release];
  [message release];
  [flash release];
  [super dealloc];
}

- (void) setOutputs: (NSArray *)o
{
  ASSIGN(outputs, o);
  if (selected && [outputs indexOfObjectIdenticalTo: selected] == NSNotFound)
    selected = nil;
  dragging = nil;
  [self setNeedsDisplay: YES];
}

- (void) setSelected: (DCOutput *)o { selected = o; [self setNeedsDisplay: YES]; }
- (DCOutput *) selected { return selected; }
- (void) setUseScale: (BOOL)s { useScale = s; [self setNeedsDisplay: YES]; }
- (void) setDelegate: (id)d { delegate = d; }
- (void) setMessage: (NSString *)m { ASSIGN(message, m); [self setNeedsDisplay: YES]; }
- (void) setFlash: (NSString *)n { ASSIGN(flash, n); [self setNeedsDisplay: YES]; }

- (NSArray *) placed
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    if (o->enabled)
      [r addObject: o];
  return r;
}

- (NSArray *) tray
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    if (!o->enabled)
      [r addObject: o];
  return r;
}

- (void) computeTransform
{
  NSRect b = NSZeroRect, area = [self bounds];
  NSEnumerator *e = [[self placed] objectEnumerator];
  DCOutput *o;
  double fx, fy;
  BOOL first = YES;
  while ((o = [e nextObject]) != nil)
    {
      NSRect r = logicalRect(o, useScale);
      b = first ? r : NSUnionRect(b, r);
      first = NO;
    }
  if (first)
    b = NSMakeRect(0, 0, 1920, 1080);
  area.size.height -= [[self tray] count] ? TRAY : 0;
  area = NSInsetRect(area, MARGIN, MARGIN);
  /* leave room to drag a monitor beyond the current bounds */
  fx = area.size.width / (b.size.width * 1.15);
  fy = area.size.height / (b.size.height * 1.15);
  factor = fx < fy ? fx : fy;
  if (factor > 0.25)
    factor = 0.25;
  origin.x = NSMidX(area) - (NSMidX(b)) * factor;
  origin.y = NSMidY(area) - (NSMidY(b)) * factor;
}

- (NSRect) viewRectFor: (DCOutput *)o
{
  if (o->enabled)
    {
      NSRect r = logicalRect(o, useScale);
      return NSMakeRect(floor(origin.x + r.origin.x * factor),
                        floor(origin.y + r.origin.y * factor),
                        floor(r.size.width * factor),
                        floor(r.size.height * factor));
    }
  else
    {
      NSArray *t = [self tray];
      NSUInteger i = [t indexOfObjectIdenticalTo: o];
      NSRect b = [self bounds];
      return NSMakeRect(MARGIN + i * 128, NSMaxY(b) - TRAY + 6, 118, TRAY - 14);
    }
}

- (DCOutput *) outputAtPoint: (NSPoint)p
{
  NSArray *all = [[self placed] arrayByAddingObjectsFromArray: [self tray]];
  NSInteger i;
  if (selected && NSMouseInRect(p, [self viewRectFor: selected], YES))
    return selected;
  for (i = [all count] - 1; i >= 0; i--)
    if (NSMouseInRect(p, [self viewRectFor: [all objectAtIndex: i]], YES))
      return [all objectAtIndex: i];
  return nil;
}

static void drawCentered(NSString *s, NSRect r, NSDictionary *a)
{
  NSSize sz = [s sizeWithAttributes: a];
  if (sz.width > r.size.width - 4 || sz.height > r.size.height)
    return;
  [s drawAtPoint: NSMakePoint(NSMidX(r) - sz.width / 2, r.origin.y)
  withAttributes: a];
}

- (void) drawOutput: (DCOutput *)o
{
  NSRect r = [self viewRectFor: o], t;
  BOOL sel = (o == selected), fl = [flash isEqualToString: o->name];
  NSColor *fill;
  NSMutableArray *lines = [NSMutableArray array];
  NSDictionary *big, *small;
  NSSize ps = [o pixelSize];
  double fs;
  NSUInteger i;

  if (!o->enabled)
    fill = [NSColor colorWithCalibratedWhite: 0.55 alpha: 1];
  else if (fl)
    fill = [NSColor colorWithCalibratedRed: 1.0 green: 0.85 blue: 0.3 alpha: 1];
  else if (sel)
    fill = [NSColor colorWithCalibratedRed: 0.62 green: 0.75 blue: 0.93 alpha: 1];
  else
    fill = [NSColor colorWithCalibratedWhite: 0.86 alpha: 1];
  [fill set];
  NSRectFill(r);
  /* "screen" inset */
  if (o->enabled)
    {
      [[NSColor colorWithCalibratedWhite: 0 alpha: 0.08] set];
      NSFrameRectWithWidth(NSInsetRect(r, 3, 3), 1);
    }
  [(sel ? [NSColor blackColor] : [NSColor darkGrayColor]) set];
  NSFrameRectWithWidth(r, sel ? 2 : 1);

  /* orientation tick: a bar along the monitor's physical top edge */
  if (o->enabled)
    {
      NSRect bar;
      double k = 5;
      switch (o->rotation)
        {
        case 90:  bar = NSMakeRect(r.origin.x + 4, r.origin.y + 6, k, r.size.height - 12); break;
        case 180: bar = NSMakeRect(r.origin.x + 6, NSMaxY(r) - 4 - k, r.size.width - 12, k); break;
        case 270: bar = NSMakeRect(NSMaxX(r) - 4 - k, r.origin.y + 6, k, r.size.height - 12); break;
        default:  bar = NSMakeRect(r.origin.x + 6, r.origin.y + 4, r.size.width - 12, k);
        }
      [[NSColor colorWithCalibratedWhite: 0.3 alpha: 0.35] set];
      NSRectFill(bar);
    }

  fs = r.size.height / 7;
  if (fs > 18) fs = 18;
  if (fs < 9) fs = 9;
  big = [NSDictionary dictionaryWithObjectsAndKeys:
          [NSFont boldSystemFontOfSize: fs], NSFontAttributeName,
          [NSColor blackColor], NSForegroundColorAttributeName, nil];
  small = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: fs * 0.72 < 9 ? 9 : fs * 0.72], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.15 alpha: 1],
            NSForegroundColorAttributeName, nil];
  [lines addObject: [NSString stringWithFormat: @"%@%@", o->name,
                       o->primary ? @" ★" : @""]];
  if (o->enabled)
    {
      [lines addObject: [NSString stringWithFormat: @"%.0f × %.0f", ps.width, ps.height]];
      if (useScale && fabs(o->scale - 1) > 0.001)
        [lines addObject: [NSString stringWithFormat: @"scale %g", o->scale]];
      if (o->mirrorOf)
        [lines addObject: [NSString stringWithFormat: @"mirrors %@", o->mirrorOf]];
    }
  else
    [lines addObject: o->connected ? @"off" : @"disconnected"];
  {
    double h = 0;
    for (i = 0; i < [lines count]; i++)
      h += [[lines objectAtIndex: i] sizeWithAttributes: i ? small : big].height;
    t = NSMakeRect(r.origin.x, NSMidY(r) - h / 2, r.size.width, 0);
    for (i = 0; i < [lines count]; i++)
      {
        NSDictionary *a = i ? small : big;
        NSSize s = [[lines objectAtIndex: i] sizeWithAttributes: a];
        t.size.height = s.height;
        drawCentered([lines objectAtIndex: i], t, a);
        t.origin.y += s.height;
      }
  }
}

- (void) drawRect: (NSRect)dirty
{
  NSRect b = [self bounds];
  NSEnumerator *e;
  DCOutput *o;
  [[NSColor colorWithCalibratedRed: 0.32 green: 0.36 blue: 0.42 alpha: 1] set];
  NSRectFill(b);
  [[NSColor blackColor] set];
  NSFrameRect(b);
  if (message)
    {
      NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 13], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName, nil];
      NSRect r = NSInsetRect(b, 30, 30);
      [message drawInRect: NSMakeRect(r.origin.x, NSMidY(r) - 40, r.size.width, 90)
           withAttributes: a];
      return;
    }
  if (dragging == nil)
    [self computeTransform];
  if ([[self tray] count])
    {
      NSRect tr = NSMakeRect(1, NSMaxY(b) - TRAY, b.size.width - 2, TRAY - 1);
      [[NSColor colorWithCalibratedRed: 0.26 green: 0.29 blue: 0.34 alpha: 1] set];
      NSRectFill(tr);
      [[NSColor colorWithCalibratedWhite: 0.8 alpha: 1] set];
      [@"Off – double-click to turn on" drawAtPoint:
          NSMakePoint(NSMaxX(b) - 200, NSMaxY(b) - TRAY + 18)
        withAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
          [NSFont systemFontOfSize: 10], NSFontAttributeName,
          [NSColor colorWithCalibratedWhite: 0.85 alpha: 1],
          NSForegroundColorAttributeName, nil]];
    }
  e = [[self placed] objectEnumerator];
  while ((o = [e nextObject]) != nil)
    if (o != selected)
      [self drawOutput: o];
  e = [[self tray] objectEnumerator];
  while ((o = [e nextObject]) != nil)
    if (o != selected)
      [self drawOutput: o];
  if (selected)
    [self drawOutput: selected];
}

/* ---- mouse ---- */

- (NSPoint) logicalPoint: (NSPoint)p
{
  return NSMakePoint((p.x - origin.x) / factor, (p.y - origin.y) / factor);
}

- (void) mouseDown: (NSEvent *)ev
{
  NSPoint p = [self convertPoint: [ev locationInWindow] fromView: nil];
  DCOutput *o;
  if (message)
    return;
  [self computeTransform];
  o = [self outputAtPoint: p];
  if (o != selected)
    {
      selected = o;
      if (o)
        [delegate layoutView: self didSelect: o];
    }
  if (o && !o->enabled && [ev clickCount] == 2)
    {
      [delegate layoutView: self enable: o];
      return;
    }
  if (o && o->enabled && o->mirrorOf == nil)
    {
      NSPoint l = [self logicalPoint: p];
      dragging = o;
      grabOffset = NSMakePoint(l.x - o->x, l.y - o->y);
      downPoint = p;
      moved = NO;
    }
  [self setNeedsDisplay: YES];
}

- (void) mouseDragged: (NSEvent *)ev
{
  NSPoint p = [self convertPoint: [ev locationInWindow] fromView: nil], l;
  NSRect me;
  double snap = SNAP / factor, bestDX = snap + 1, bestDY = snap + 1;
  NSEnumerator *e;
  DCOutput *o;
  if (dragging == nil)
    return;
  if (!moved && fabs(p.x - downPoint.x) < 3 && fabs(p.y - downPoint.y) < 3)
    return;
  moved = YES;
  l = [self logicalPoint: p];
  me = logicalRect(dragging, useScale);
  me.origin.x = l.x - grabOffset.x;
  me.origin.y = l.y - grabOffset.y;
  /* snap our edges to the other monitors' edges */
  e = [[self placed] objectEnumerator];
  while ((o = [e nextObject]) != nil)
    {
      NSRect r;
      double xs[4], ys[4];
      int i;
      if (o == dragging || o->mirrorOf)
        continue;
      r = logicalRect(o, useScale);
      xs[0] = NSMinX(r) - NSMinX(me); xs[1] = NSMaxX(r) - NSMinX(me);
      xs[2] = NSMinX(r) - NSMaxX(me); xs[3] = NSMaxX(r) - NSMaxX(me);
      ys[0] = NSMinY(r) - NSMinY(me); ys[1] = NSMaxY(r) - NSMinY(me);
      ys[2] = NSMinY(r) - NSMaxY(me); ys[3] = NSMaxY(r) - NSMaxY(me);
      for (i = 0; i < 4; i++)
        {
          if (fabs(xs[i]) < fabs(bestDX)) bestDX = xs[i];
          if (fabs(ys[i]) < fabs(bestDY)) bestDY = ys[i];
        }
    }
  if (fabs(bestDX) <= snap) me.origin.x += bestDX;
  if (fabs(bestDY) <= snap) me.origin.y += bestDY;
  dragging->x = (int)floor(me.origin.x + 0.5);
  dragging->y = (int)floor(me.origin.y + 0.5);
  /* mirrors follow their source */
  e = [outputs objectEnumerator];
  while ((o = [e nextObject]) != nil)
    if ([o->mirrorOf isEqualToString: dragging->name])
      {
        o->x = dragging->x;
        o->y = dragging->y;
      }
  [self setNeedsDisplay: YES];
}

static BOOL overlapsAny(NSRect me, DCOutput *m, NSArray *outputs, BOOL s)
{
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    if (o != m && o->enabled && !o->mirrorOf && ![o->name isEqual: m->mirrorOf]
        && NSIntersectsRect(NSInsetRect(me, 0.5, 0.5), logicalRect(o, s)))
      return YES;
  return NO;
}

static double clampd(double v, double lo, double hi)
{
  return v < lo ? lo : v > hi ? hi : v;
}

/* Put m where it touches at least one other monitor and overlaps none,
 * as close as possible to where it was dropped. */
+ (void) glue: (DCOutput *)m among: (NSArray *)outputs useScale: (BOOL)s
{
  NSRect me = logicalRect(m, s);
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  double best = 1e18, bx = me.origin.x, by = me.origin.y, w = me.size.width,
    h = me.size.height;
  BOOL any = NO, touching = NO;

  while ((o = [e nextObject]) != nil)
    {
      NSRect r;
      double c[4][2];
      int i;
      if (o == m || !o->enabled || o->mirrorOf)
        continue;
      any = YES;
      r = logicalRect(o, s);
      if (NSIntersectsRect(NSInsetRect(me, -0.5, -0.5), r))
        touching = YES;
      c[0][0] = NSMinX(r) - w;  c[0][1] = clampd(me.origin.y, NSMinY(r) - h + 1, NSMaxY(r) - 1);
      c[1][0] = NSMaxX(r);      c[1][1] = c[0][1];
      c[2][1] = NSMinY(r) - h;  c[2][0] = clampd(me.origin.x, NSMinX(r) - w + 1, NSMaxX(r) - 1);
      c[3][1] = NSMaxY(r);      c[3][0] = c[2][0];
      for (i = 0; i < 4; i++)
        {
          double dx = c[i][0] - me.origin.x, dy = c[i][1] - me.origin.y,
            d = dx * dx + dy * dy;
          if (d < best && !overlapsAny(NSMakeRect(c[i][0], c[i][1], w, h), m, outputs, s))
            {
              best = d;
              bx = c[i][0];
              by = c[i][1];
            }
        }
    }
  if (!any || (touching && !overlapsAny(me, m, outputs, s)))
    return;
  if (best < 1e18)
    {
      m->x = (int)floor(bx + 0.5);
      m->y = (int)floor(by + 0.5);
    }
}

- (void) mouseUp: (NSEvent *)ev
{
  if (dragging && moved)
    {
      NSEnumerator *e;
      DCOutput *o;
      [DCLayoutView glue: dragging among: outputs useScale: useScale];
      e = [outputs objectEnumerator];
      while ((o = [e nextObject]) != nil)
        if ([o->mirrorOf isEqualToString: dragging->name])
          {
            o->x = dragging->x;
            o->y = dragging->y;
          }
      DCNormalizePositions(outputs, useScale);
      dragging = nil;
      [delegate layoutViewDidMove: self];
    }
  dragging = nil;
  [self setNeedsDisplay: YES];
}

- (void) keyDown: (NSEvent *)ev
{
  NSString *c = [ev charactersIgnoringModifiers];
  unichar k = [c length] ? [c characterAtIndex: 0] : 0;
  int step = ([ev modifierFlags] & NSShiftKeyMask) ? 100 : 10;
  if (selected == nil || !selected->enabled || selected->mirrorOf)
    {
      [super keyDown: ev];
      return;
    }
  switch (k)
    {
    case NSLeftArrowFunctionKey: selected->x -= step; break;
    case NSRightArrowFunctionKey: selected->x += step; break;
    case NSUpArrowFunctionKey: selected->y -= step; break;
    case NSDownArrowFunctionKey: selected->y += step; break;
    default:
      [super keyDown: ev];
      return;
    }
  DCNormalizePositions(outputs, useScale);
  [delegate layoutViewDidMove: self];
  [self setNeedsDisplay: YES];
}
@end
