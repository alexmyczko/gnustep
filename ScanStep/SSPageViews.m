#import "SSPageViews.h"
#import "SSPage.h"

#define THUMB 96
#define CELL_H (THUMB + 26)

@implementation SSPageStrip

- (id) initWithFrame: (NSRect)f
{
  if ((self = [super initWithFrame: f]) != nil)
    {
      selected = -1;
      dragFrom = -1;
    }
  return self;
}

- (void) dealloc
{
  [pages release];
  [super dealloc];
}

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (void) setDelegate: (id)d { delegate = d; }
- (int) selected { return selected; }

- (void) resize
{
  NSRect f = [self frame];
  NSView *sv = [self superview];
  float h = [pages count] * CELL_H + 8;
  if (sv && h < [sv frame].size.height)
    h = [sv frame].size.height;
  if (sv)
    f.size.width = [sv frame].size.width;
  f.size.height = h;
  [self setFrame: f];
}

- (void) setPages: (NSArray *)p
{
  ASSIGN(pages, p);
  if (selected >= (int)[pages count])
    selected = (int)[pages count] - 1;
  [self resize];
  [self setNeedsDisplay: YES];
}

- (NSRect) rectForIndex: (int)i
{
  return NSMakeRect(0, 4 + i * CELL_H, [self bounds].size.width, CELL_H);
}

- (void) setSelected: (int)i
{
  selected = i;
  if (i >= 0)
    [self scrollRectToVisible: [self rectForIndex: i]];
  [self setNeedsDisplay: YES];
}

- (int) indexAtPoint: (NSPoint)p
{
  int i = (int)((p.y - 4) / CELL_H);
  if (i < 0)
    i = 0;
  if (i >= (int)[pages count])
    i = (int)[pages count] - 1;
  return i;
}

- (void) drawRect: (NSRect)r
{
  int i, n = (int)[pages count];
  NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont systemFontOfSize: 10], NSFontAttributeName,
    [NSColor blackColor], NSForegroundColorAttributeName, nil];

  [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1] set];
  NSRectFill(r);
  for (i = 0; i < n; i++)
    {
      NSRect cell = [self rectForIndex: i], tr;
      SSPage *p;
      NSImage *t;
      NSSize ts;
      NSString *label;
      if (!NSIntersectsRect(cell, r))
        continue;
      p = [pages objectAtIndex: i];
      if (i == selected)
        {
          [[NSColor colorWithCalibratedWhite: 0.85 alpha: 1] set];
          NSRectFill(NSInsetRect(cell, 3, 1));
        }
      t = [p thumbnail];
      ts = t ? [t size] : NSMakeSize(THUMB * 0.7, THUMB);
      tr = NSMakeRect(NSMidX(cell) - ts.width / 2, cell.origin.y + 4
                      + (THUMB - ts.height) / 2, ts.width, ts.height);
      [[NSColor blackColor] set];
      NSRectFill(NSOffsetRect(tr, 2, 2));
      if (t)
        {
          /* NSImage drawing is unflipped; draw into a flipped rect */
          [t setFlipped: YES];
          [t drawInRect: tr fromRect: NSZeroRect
              operation: NSCompositeCopy fraction: 1];
        }
      label = [NSString stringWithFormat: @"%d%@%@", i + 1,
                        [p processed] ? @" •" : @"",
                        [p hasOCR] ? @" T" : @""];
      [label drawAtPoint: NSMakePoint(NSMidX(cell) - [label sizeWithAttributes: attrs].width / 2,
                                      cell.origin.y + THUMB + 8)
          withAttributes: attrs];
    }
}

- (void) mouseDown: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  if ([pages count] == 0)
    return;
  dragFrom = [self indexAtPoint: p];
  [self setSelected: dragFrom];
  [delegate pageStrip: self didSelect: dragFrom];
}

- (void) mouseUp: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  int to;
  if (dragFrom < 0 || [pages count] == 0)
    return;
  to = [self indexAtPoint: p];
  if (to != dragFrom)
    [delegate pageStrip: self movePage: dragFrom to: to];
  dragFrom = -1;
}

- (void) keyDown: (NSEvent *)e
{
  NSString *c = [e charactersIgnoringModifiers];
  unichar k = [c length] ? [c characterAtIndex: 0] : 0;
  int n = (int)[pages count];
  if (k == NSUpArrowFunctionKey && selected > 0)
    {
      [self setSelected: selected - 1];
      [delegate pageStrip: self didSelect: selected];
    }
  else if (k == NSDownArrowFunctionKey && selected + 1 < n)
    {
      [self setSelected: selected + 1];
      [delegate pageStrip: self didSelect: selected];
    }
  else
    [super keyDown: e];
}

@end

/* ------------------------------------------------------------------ */

@implementation SSPageView

- (void) dealloc
{
  [rep release];
  [image release];
  [badge release];
  [super dealloc];
}

- (BOOL) isFlipped { return YES; }
- (NSBitmapImageRep *) imageRep { return rep; }
- (float) zoom { return zoom; }

- (float) effectiveZoom
{
  NSView *clip = [self superview];
  float avail;
  if (rep == nil)
    return 1;
  if (zoom > 0)
    return zoom;
  avail = clip ? [clip frame].size.width - 24 : 400;
  if (avail < 50)
    avail = 50;
  return avail / [rep pixelsWide];
}

- (void) updateSize
{
  NSView *clip = [self superview];
  NSSize s = clip ? [clip frame].size : NSMakeSize(400, 400);
  float z = [self effectiveZoom];
  if (rep)
    {
      float w = [rep pixelsWide] * z + 24, h = [rep pixelsHigh] * z + 24;
      if (w > s.width) s.width = w;
      if (h > s.height) s.height = h;
    }
  [self setFrameSize: s];
  [self setNeedsDisplay: YES];
}

- (void) setImageRep: (NSBitmapImageRep *)r
{
  ASSIGN(rep, r);
  DESTROY(image);
  if (r)
    {
      image = [[NSImage alloc] initWithSize:
                 NSMakeSize([r pixelsWide], [r pixelsHigh])];
      [image addRepresentation: r];
      [image setFlipped: YES];
      [image setScalesWhenResized: NO];
    }
  [self updateSize];
}

- (void) setZoom: (float)z
{
  zoom = z;
  [self updateSize];
}

- (void) setBadge: (NSString *)b
{
  ASSIGNCOPY(badge, b);
  [self setNeedsDisplay: YES];
}

- (NSRect) imageRect
{
  float z = [self effectiveZoom];
  NSRect b = [self bounds];
  float w, h;
  if (rep == nil)
    return NSZeroRect;
  w = [rep pixelsWide] * z;
  h = [rep pixelsHigh] * z;
  return NSMakeRect(floor(w + 24 < b.size.width ? (b.size.width - w) / 2 : 12),
                    12, floor(w), floor(h));
}

- (void) drawRect: (NSRect)r
{
  NSRect ir;
  [[NSColor colorWithCalibratedWhite: 0.45 alpha: 1] set];
  NSRectFill(r);
  if (rep == nil)
    return;
  ir = [self imageRect];
  [[NSColor blackColor] set];
  NSRectFill(NSOffsetRect(ir, 3, 3));
  [image drawInRect: ir fromRect: NSZeroRect
          operation: NSCompositeCopy fraction: 1];
  if (badge)
    {
      NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 14], NSFontAttributeName,
        [NSColor whiteColor], NSForegroundColorAttributeName, nil];
      NSSize s = [badge sizeWithAttributes: a];
      NSRect br = NSMakeRect(ir.origin.x + 8, ir.origin.y + 8,
                             s.width + 12, s.height + 6);
      [[NSColor colorWithCalibratedRed: 0.7 green: 0.1 blue: 0.1 alpha: 0.85] set];
      NSRectFill(br);
      [badge drawAtPoint: NSMakePoint(br.origin.x + 6, br.origin.y + 3)
          withAttributes: a];
    }
}

@end
