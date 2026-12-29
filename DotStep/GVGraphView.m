#import "GVGraphView.h"
#include <math.h>

#define MARGIN 12.0

@interface GVGraphView (Private)
- (void) rebuildToolTips;
@end

@implementation GVGraphView

- (id) initWithFrame: (NSRect)f
{
  self = [super initWithFrame: f];
  scale = 1.0;
  bitmapDPI = 72.0;
  return self;
}

- (void) dealloc
{
  [graph release];
  [bitmap release];
  [selection release];
  [message release];
  [super dealloc];
}

- (BOOL) acceptsFirstResponder { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)e { return YES; }
- (BOOL) isOpaque { return YES; }

- (NSRect) contentRectGraph
{
  if (graph)
    return graph->bb;
  if (bitmap)
    {
      NSSize s = [bitmap size];
      return NSMakeRect(0, 0, s.width * 72.0 / bitmapDPI, s.height * 72.0 / bitmapDPI);
    }
  return NSMakeRect(0, 0, 200, 100);
}

- (NSSize) graphSize
{
  NSRect r = [self contentRectGraph];
  return NSMakeSize(r.size.width + 2 * MARGIN, r.size.height + 2 * MARGIN);
}

- (void) updateFrame
{
  NSSize s = [self graphSize];
  NSSize vis = [[self enclosingScrollView] contentSize];
  NSSize want = NSMakeSize(ceil(s.width * scale), ceil(s.height * scale));
  if (want.width < vis.width) want.width = vis.width;
  if (want.height < vis.height) want.height = vis.height;
  [self setFrameSize: want];
  [self setNeedsDisplay: YES];
  [self rebuildToolTips];
}

- (void) viewDidMoveToSuperview
{
  [self updateFrame];
}

- (void) resizeWithOldSuperviewSize: (NSSize)old
{
  [self updateFrame];
}

/* Offset that centres a small graph in a larger visible area. */
- (NSPoint) origin
{
  NSSize s = [self graphSize];
  NSRect b = [self bounds];
  float ox = (b.size.width - s.width * scale) / 2;
  float oy = (b.size.height - s.height * scale) / 2;
  if (ox < 0) ox = 0;
  if (oy < 0) oy = 0;
  return NSMakePoint(ox, oy);
}

- (NSPoint) graphPointForViewPoint: (NSPoint)p
{
  NSPoint o = [self origin];
  NSRect c = [self contentRectGraph];
  return NSMakePoint((p.x - o.x) / scale - MARGIN + c.origin.x,
                     (p.y - o.y) / scale - MARGIN + c.origin.y);
}

- (NSPoint) viewPointForGraphPoint: (NSPoint)p
{
  NSPoint o = [self origin];
  NSRect c = [self contentRectGraph];
  return NSMakePoint((p.x - c.origin.x + MARGIN) * scale + o.x,
                     (p.y - c.origin.y + MARGIN) * scale + o.y);
}

- (NSRect) viewRectForGraphRect: (NSRect)r
{
  NSPoint a = [self viewPointForGraphPoint: r.origin];
  return NSMakeRect(a.x, a.y, r.size.width * scale, r.size.height * scale);
}

- (float) fitScaleForSize: (NSSize)vis
{
  NSSize s = [self graphSize];
  float sx = vis.width / s.width, sy = vis.height / s.height;
  float f = sx < sy ? sx : sy;
  if (f > 4) f = 4;
  if (f < 0.01) f = 0.01;
  return f;
}

/* ---- accessors --------------------------------------------------- */

- (void) setGraph: (GVGraph *)g
{
  NSString *selName = nil;
  GVKind selKind = GVKindGraph;
  if (selection)
    {
      selName = [[[selection displayName] retain] autorelease];
      selKind = selection->kind;
    }
  [g retain];
  [graph release];
  graph = g;
  [selection release];
  selection = nil;
  if (selName && graph)
    selection = [[graph objectNamed: selName kind: selKind] retain];
  [self updateFrame];
}

- (GVGraph *) graph { return graph; }

- (void) setBitmap: (NSImage *)img dpi: (float)dpi
{
  [img retain];
  [bitmap release];
  bitmap = img;
  bitmapDPI = dpi > 0 ? dpi : 72;
  [self setNeedsDisplay: YES];
}

- (void) setRenderMode: (GVRenderMode)m
{
  mode = m;
  [self setNeedsDisplay: YES];
}

- (GVRenderMode) renderMode { return mode; }

- (void) setScale: (float)s
{
  if (s < 0.02) s = 0.02;
  if (s > 32) s = 32;
  scale = s;
  [self updateFrame];
}

- (float) scale { return scale; }

- (void) setSelection: (GVObject *)o
{
  if (o == selection)
    return;
  [o retain];
  [selection release];
  selection = o;
  [self setNeedsDisplay: YES];
}

- (GVObject *) selection { return selection; }
- (void) setDelegate: (id)d { delegate = d; }

- (void) setMessage: (NSString *)m
{
  ASSIGN(message, m);
  [self setNeedsDisplay: YES];
}

- (void) setShowGrid: (BOOL)f
{
  showGrid = f;
  [self setNeedsDisplay: YES];
}

- (BOOL) showGrid { return showGrid; }

- (void) scrollToObject: (GVObject *)o
{
  NSRect r;
  if (o == nil)
    return;
  r = (o->kind == GVKindEdge) ? NSInsetRect(o->bounds, 4, 4) : o->hitRect;
  if (NSIsEmptyRect(r))
    r = o->bounds;
  r = [self viewRectForGraphRect: r];
  {
    NSRect vis = [self visibleRect];
    NSPoint c = NSMakePoint(NSMidX(r) - vis.size.width / 2,
                            NSMidY(r) - vis.size.height / 2);
    [self scrollPoint: c];
  }
}

/* ---- tooltips ---------------------------------------------------- */

- (void) rebuildToolTips
{
  NSUInteger i;
  [self removeAllToolTips];
  if (graph == nil)
    return;
  for (i = 0; i < [graph->nodes count]; i++)
    {
      GVObject *o = [graph->nodes objectAtIndex: i];
      if ([o attr: @"tooltip"] || [o attr: @"URL"] || [o attr: @"href"])
        [self addToolTipRect: [self viewRectForGraphRect: o->hitRect]
                       owner: self userData: o];
    }
  for (i = 0; i < [graph->edges count]; i++)
    {
      GVObject *o = [graph->edges objectAtIndex: i];
      if ([o attr: @"tooltip"] || [o attr: @"URL"] || [o attr: @"href"]
          || [o attr: @"edgetooltip"] || [o attr: @"labeltooltip"])
        {
          NSUInteger j;
          for (j = 0; j < [o->labelOps count]; j++)
            {
              GVOp *op = [o->labelOps objectAtIndex: j];
              if ((id)op != (id)[NSNull null] && op->op == 'T')
                [self addToolTipRect: [self viewRectForGraphRect: op->bounds]
                               owner: self userData: o];
            }
        }
    }
}

- (NSString *) view: (NSView *)v stringForToolTip: (NSToolTipTag)tag
              point: (NSPoint)p userData: (void *)data
{
  GVObject *o = (GVObject *)data;
  NSString *t = [o attr: @"tooltip"];
  NSString *u = [o attr: @"URL"] ? [o attr: @"URL"] : [o attr: @"href"];
  if (t == nil) t = [o attr: @"edgetooltip"];
  if (t == nil) t = [o attr: @"labeltooltip"];
  if (t == nil) t = [o displayName];
  if (u)
    t = [NSString stringWithFormat: @"%@\n%@ (Alt-click to open)", t, u];
  return t;
}

/* ---- drawing ----------------------------------------------------- */

- (void) drawHighlight: (GVObject *)o color: (NSColor *)c
{
  NSUInteger i;
  if (o == nil || o->kind == GVKindGraph)
    return;
  [c set];
  if (o->kind == GVKindEdge)
    {
      for (i = 0; i < [o->polylines count]; i++)
        {
          NSData *d = [o->polylines objectAtIndex: i];
          const NSPoint *p = [d bytes];
          NSUInteger n = [d length] / sizeof(NSPoint), j;
          NSBezierPath *bp = [NSBezierPath bezierPath];
          if (n == 0) continue;
          [bp moveToPoint: p[0]];
          for (j = 1; j < n; j++)
            [bp lineToPoint: p[j]];
          [bp setLineWidth: 5.0 / (scale < 1 ? scale : 1)];
          [bp setLineCapStyle: NSRoundLineCapStyle];
          [bp setLineJoinStyle: NSRoundLineJoinStyle];
          [bp stroke];
        }
    }
  else
    {
      NSBezierPath *bp = [NSBezierPath bezierPathWithRect:
                                         NSInsetRect(o->hitRect, -3, -3)];
      [bp setLineWidth: 3.0 / (scale < 1 ? scale : 1)];
      [bp stroke];
    }
}

- (void) drawRect: (NSRect)r
{
  NSAffineTransform *t;
  NSRect c = [self contentRectGraph];
  NSPoint o = [self origin];
  NSRect dirty;

  [[NSColor colorWithCalibratedWhite: 0.82 alpha: 1] set];
  NSRectFill(r);

  if (graph == nil && bitmap == nil)
    {
      NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 13], NSFontAttributeName,
        [NSColor darkGrayColor], NSForegroundColorAttributeName, nil];
      NSString *m = message ? message : @"No graph";
      NSSize s = [m sizeWithAttributes: a];
      NSRect b = [self visibleRect];
      [m drawAtPoint: NSMakePoint(NSMidX(b) - s.width / 2, NSMidY(b) - s.height / 2)
      withAttributes: a];
      return;
    }

  /* page */
  {
    NSSize gs = [self graphSize];
    NSRect page = NSMakeRect(o.x, o.y, gs.width * scale, gs.height * scale);
    [[NSColor whiteColor] set];
    NSRectFill(NSIntersectionRect(page, r));
    if (showGrid)
      {
        float step = 72.0 * scale / 2, x, y;
        [[NSColor colorWithCalibratedRed: 0.85 green: 0.9 blue: 1 alpha: 1] set];
        while (step < 8) step *= 2;
        for (x = page.origin.x; x < NSMaxX(page); x += step)
          NSRectFill(NSMakeRect(floor(x), page.origin.y, 1, page.size.height));
        for (y = page.origin.y; y < NSMaxY(page); y += step)
          NSRectFill(NSMakeRect(page.origin.x, floor(y), page.size.width, 1));
      }
  }

  [NSGraphicsContext saveGraphicsState];
  t = [NSAffineTransform transform];
  [t translateXBy: o.x yBy: o.y];
  [t scaleBy: scale];
  [t translateXBy: MARGIN - c.origin.x yBy: MARGIN - c.origin.y];
  [t concat];

  {
    NSPoint a = [self graphPointForViewPoint: r.origin];
    dirty = NSMakeRect(a.x, a.y, r.size.width / scale, r.size.height / scale);
  }

  if (mode == GVRenderBitmap && bitmap)
    {
      NSSize pad = graph ? [graph pad] : NSZeroSize;
      NSSize is = [bitmap size];
      NSRect dst = NSMakeRect(c.origin.x - pad.width, c.origin.y - pad.height,
                              is.width * 72.0 / bitmapDPI,
                              is.height * 72.0 / bitmapDPI);
      [bitmap drawInRect: dst fromRect: NSZeroRect
               operation: NSCompositeSourceOver fraction: 1.0];
    }
  else if (graph)
    {
      NS_DURING
        [graph drawRect: dirty];
      NS_HANDLER
        NSLog(@"drawing failed: %@", localException);
      NS_ENDHANDLER
    }

  [self drawHighlight: selection
                color: [NSColor colorWithCalibratedRed: 0.1 green: 0.45
                                                  blue: 1.0 alpha: 0.45]];

  if (dragMode == 3 && dragObject)
    {
      NSRect hr = dragObject->hitRect;
      NSBezierPath *bp;
      hr.origin.x += dragCur.x - dragStart.x;
      hr.origin.y += dragCur.y - dragStart.y;
      bp = [NSBezierPath bezierPathWithOvalInRect: hr];
      [[NSColor colorWithCalibratedRed: 0.1 green: 0.45 blue: 1 alpha: 0.3] set];
      [bp fill];
      [[NSColor blueColor] set];
      [bp stroke];
    }
  if (dragMode == 2 && dragObject)
    {
      NSBezierPath *bp = [NSBezierPath bezierPath];
      CGFloat pat[2] = { 4, 3 };
      [bp moveToPoint: NSMakePoint(NSMidX(dragObject->hitRect),
                                   NSMidY(dragObject->hitRect))];
      [bp lineToPoint: dragCur];
      [bp setLineWidth: 2 / scale];
      [bp setLineDash: pat count: 2 phase: 0];
      [[NSColor colorWithCalibratedRed: 0.9 green: 0.2 blue: 0.1 alpha: 1] set];
      [bp stroke];
    }
  [NSGraphicsContext restoreGraphicsState];
}

/* ---- events ------------------------------------------------------ */

- (GVObject *) objectAtEvent: (NSEvent *)e point: (NSPoint *)gpOut
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  NSPoint gp = [self graphPointForViewPoint: p];
  if (gpOut) *gpOut = gp;
  if (graph == nil)
    return nil;
  return [graph objectAtPoint: gp tolerance: 4.0 / scale];
}

- (void) openURLOf: (GVObject *)o
{
  NSString *u = [o attr: @"URL"];
  if (u == nil) u = [o attr: @"href"];
  if (u == nil) u = [o attr: @"labelURL"];
  if (u == nil) u = [o attr: @"edgeURL"];
  if (u)
    {
      u = [u stringByReplacingOccurrencesOfString: @"\\N" withString: o->name ? o->name : @""];
      u = [u stringByReplacingOccurrencesOfString: @"\\G" withString: graph->name ? graph->name : @""];
      if (![[NSWorkspace sharedWorkspace] openURL: [NSURL URLWithString: u]])
        [[NSWorkspace sharedWorkspace] openFile: u];
    }
  else
    NSBeep();
}

- (void) mouseDown: (NSEvent *)e
{
  NSPoint gp;
  GVObject *o = [self objectAtEvent: e point: &gp];
  unsigned int mods = [e modifierFlags];

  [[self window] makeFirstResponder: self];
  if (mods & NSControlKeyMask)
    {
      [self rightMouseDown: e];
      return;
    }
  [self setSelection: (o && o != graph->root) ? o : nil];
  [delegate graphView: self selectionChanged: selection];

  if ([e clickCount] == 2)
    {
      if ([delegate respondsToSelector: @selector(graphView:doubleClicked:at:)])
        [delegate graphView: self doubleClicked: o at: gp];
      return;
    }
  if ((mods & NSAlternateKeyMask) && o)
    {
      [self openURLOf: o];
      return;
    }

  dragStart = dragCur = gp;
  dragObject = nil;
  dragMode = 0;
  if (o && o->kind == GVKindNode)
    {
      dragObject = o;
      if (mods & NSShiftKeyMask)
        dragMode = 2;
    }
  else
    dragMode = 1;

  {
    NSPoint startWin = [e locationInWindow];
    NSPoint startScroll = [self visibleRect].origin;
    BOOL moved = NO;
    while (1)
      {
        NSEvent *ev = [[self window] nextEventMatchingMask:
                         NSLeftMouseDraggedMask | NSLeftMouseUpMask];
        NSPoint w = [ev locationInWindow];
        NSPoint vp = [self convertPoint: w fromView: nil];
        if (!moved && hypot(w.x - startWin.x, w.y - startWin.y) > 3)
          {
            moved = YES;
            if (dragMode == 0 && dragObject
                && [delegate respondsToSelector: @selector(graphViewCanMoveNodes:)]
                && [delegate graphViewCanMoveNodes: self])
              dragMode = 3;
          }
        if (dragMode == 1)
          {
            NSPoint np = NSMakePoint(startScroll.x - (w.x - startWin.x),
                                     startScroll.y - (w.y - startWin.y));
            [self scrollPoint: np];
          }
        else
          {
            dragCur = [self graphPointForViewPoint: vp];
            if (dragMode == 2 || dragMode == 3)
              {
                [self autoscroll: ev];
                [self setNeedsDisplay: YES];
              }
          }
        if ([ev type] == NSLeftMouseUp)
          break;
      }
    if (dragMode == 2 && moved)
      {
        GVObject *h = [graph objectAtPoint: dragCur tolerance: 4.0 / scale];
        if (h && h->kind == GVKindNode
            && [delegate respondsToSelector: @selector(graphView:connect:to:)])
          [delegate graphView: self connect: dragObject to: h];
      }
    else if (dragMode == 3 && moved)
      {
        NSPoint np = NSMakePoint(NSMidX(dragObject->hitRect) + dragCur.x - dragStart.x,
                                 NSMidY(dragObject->hitRect) + dragCur.y - dragStart.y);
        [delegate graphView: self moveNode: dragObject to: np];
      }
  }
  dragMode = 0;
  dragObject = nil;
  [self setNeedsDisplay: YES];
}

- (void) rightMouseDown: (NSEvent *)e
{
  NSPoint gp;
  GVObject *o = [self objectAtEvent: e point: &gp];
  NSMenu *m = nil;
  if (graph && o && o != graph->root)
    {
      [self setSelection: o];
      [delegate graphView: self selectionChanged: o];
    }
  if ([delegate respondsToSelector: @selector(graphView:menuForObject:at:)])
    m = [delegate graphView: self menuForObject: o at: gp];
  if (m)
    [NSMenu popUpContextMenu: m withEvent: e forView: self];
}

- (void) scrollWheel: (NSEvent *)e
{
  if (([e modifierFlags] & (NSControlKeyMask | NSCommandKeyMask))
      && [delegate respondsToSelector: @selector(graphView:zoomBy:)])
    {
      float dy = [e deltaY];
      if (dy != 0)
        [delegate graphView: self zoomBy: dy > 0 ? 1.15 : 1 / 1.15];
      return;
    }
  [super scrollWheel: e];
}

- (void) keyDown: (NSEvent *)e
{
  NSString *c = [e charactersIgnoringModifiers];
  unichar ch = [c length] ? [c characterAtIndex: 0] : 0;
  if (ch == NSDeleteCharacter || ch == NSBackspaceCharacter
      || ch == NSDeleteFunctionKey)
    {
      if ([delegate respondsToSelector: @selector(graphViewDeleteSelection:)])
        [delegate graphViewDeleteSelection: self];
      return;
    }
  if (ch == '+' || ch == '=')
    {
      [delegate graphView: self zoomBy: 1.25];
      return;
    }
  if (ch == '-')
    {
      [delegate graphView: self zoomBy: 0.8];
      return;
    }
  if (ch == 27)
    {
      [self setSelection: nil];
      [delegate graphView: self selectionChanged: nil];
      return;
    }
  [super keyDown: e];
}

/* printing: print at the current scale */
- (BOOL) knowsPageRange: (NSRangePointer)r
{
  return NO;
}
@end
