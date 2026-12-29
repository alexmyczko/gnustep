#import "GPPlotView.h"
#include <math.h>

static double G(NSDictionary *g, NSString *k)
{
  return [[g objectForKey: k] doubleValue];
}

/* interpolate on a (possibly logarithmic) axis */
static double interp(double a, double b, double f, double logbase)
{
  if (logbase > 1 && a > 0 && b > 0)
    return exp(log(a) + f * (log(b) - log(a)));
  return a + f * (b - a);
}

@implementation GPPlotView

- (id) initWithFrame: (NSRect)r
{
  if ((self = [super initWithFrame: r]) != nil)
    {
      [self setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      [self setPostsFrameChangedNotifications: YES];
      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(frameChanged:)
               name: NSViewFrameDidChangeNotification object: self];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [image release];
  [geometry release];
  [message release];
  [super dealloc];
}

- (void) frameChanged: (NSNotification *)n
{
  if ([delegate respondsToSelector: @selector(plotViewDidResize:)])
    [delegate plotViewDidResize: self];
}

- (BOOL) isOpaque { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)e { return YES; }
- (void) setDelegate: (id)d { delegate = d; }
- (NSImage *) image { return image; }
- (NSDictionary *) geometry { return geometry; }

- (void) setImage: (NSImage *)img geometry: (NSDictionary *)g
{
  ASSIGN(image, img);
  ASSIGN(geometry, g);
  [self setNeedsDisplay: YES];
}

- (void) setIs3D: (BOOL)flag { is3D = flag; }
- (void) setLogX: (double)xb logY: (double)yb { xlog = xb; ylog = yb; }

- (void) setMessage: (NSString *)msg
{
  ASSIGN(message, msg);
  [self setNeedsDisplay: YES];
}

- (void) setBusy: (BOOL)flag
{
  busy = flag;
  [self setNeedsDisplay: YES];
}

- (void) viewDidMoveToWindow
{
  [[self window] setAcceptsMouseMovedEvents: YES];
}

- (void) resetCursorRects
{
  [self addCursorRect: [self visibleRect] cursor: [NSCursor crosshairCursor]];
}

- (void) drawRect: (NSRect)r
{
  NSRect b = [self bounds];
  [[NSColor whiteColor] set];
  NSRectFill(r);
  if (image)
    {
      NSSize is = [image size];
      [image drawInRect: b
               fromRect: NSMakeRect(0, 0, is.width, is.height)
              operation: NSCompositeSourceOver
               fraction: 1.0];
    }
  if (message || (!image && !busy))
    {
      NSString *m = message ? message : @"No plot yet - press Plot (Ctrl-R)";
      NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 12], NSFontAttributeName,
        [NSColor darkGrayColor], NSForegroundColorAttributeName, nil];
      NSSize s = [m sizeWithAttributes: a];
      [m drawAtPoint: NSMakePoint(NSMidX(b) - s.width / 2, NSMidY(b) - s.height / 2)
      withAttributes: a];
    }
  if (busy)
    {
      NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 10], NSFontAttributeName,
        [NSColor grayColor], NSForegroundColorAttributeName, nil];
      [@"rendering..." drawAtPoint: NSMakePoint(6, 4) withAttributes: a];
    }
  if (dragging && !is3D)
    {
      NSRect z = NSMakeRect(MIN(dragStart.x, dragNow.x), MIN(dragStart.y, dragNow.y),
                            fabs(dragNow.x - dragStart.x), fabs(dragNow.y - dragStart.y));
      [[NSColor colorWithCalibratedRed: 0.2 green: 0.4 blue: 1 alpha: 0.15] set];
      NSRectFillUsingOperation(z, NSCompositeSourceOver);
      [[NSColor colorWithCalibratedRed: 0.1 green: 0.2 blue: 0.8 alpha: 1] set];
      NSFrameRect(z);
    }
}

/* ------------------------------------------------------------------ */

- (BOOL) dataPointForViewPoint: (NSPoint)p x: (double *)x y: (double *)y
                             x2: (double *)x2 y2: (double *)y2
{
  NSRect b = [self bounds];
  NSSize is;
  double px, py, fx, fy, tw, th;
  if (image == nil || geometry == nil || is3D)
    return NO;
  is = [image size];
  if (is.width <= 0 || is.height <= 0 || b.size.width <= 0 || b.size.height <= 0)
    return NO;
  px = p.x * is.width / b.size.width;
  py = p.y * is.height / b.size.height;
  tw = G(geometry, @"txmax") - G(geometry, @"txmin");
  th = G(geometry, @"tymax") - G(geometry, @"tymin");
  if (tw <= 0 || th <= 0)
    return NO;
  fx = (px - G(geometry, @"txmin")) / tw;
  fy = (py - G(geometry, @"tymin")) / th;
  if (x)  *x  = interp(G(geometry, @"xmin"), G(geometry, @"xmax"), fx, xlog);
  if (y)  *y  = interp(G(geometry, @"ymin"), G(geometry, @"ymax"), fy, ylog);
  if (x2) *x2 = interp(G(geometry, @"x2min"), G(geometry, @"x2max"), fx, 0);
  if (y2) *y2 = interp(G(geometry, @"y2min"), G(geometry, @"y2max"), fy, 0);
  return YES;
}

- (void) updateReadout: (NSPoint)p
{
  double x, y, x2, y2;
  NSString *s;
  if (![delegate respondsToSelector: @selector(plotView:readout:)])
    return;
  if (is3D)
    s = @"3D: drag to rotate, right-click resets the view";
  else if ([self dataPointForViewPoint: p x: &x y: &y x2: &x2 y2: &y2])
    {
      s = [NSString stringWithFormat: @"x = %-12.6g  y = %-12.6g", x, y];
      if (G(geometry, @"x2min") != G(geometry, @"xmin")
          || G(geometry, @"x2max") != G(geometry, @"xmax")
          || G(geometry, @"y2min") != G(geometry, @"ymin")
          || G(geometry, @"y2max") != G(geometry, @"ymax"))
        s = [s stringByAppendingFormat: @"   x2 = %-10.6g  y2 = %-10.6g", x2, y2];
    }
  else
    s = @"";
  [delegate plotView: self readout: s];
}

- (void) mouseMoved: (NSEvent *)e
{
  [self updateReadout: [self convertPoint: [e locationInWindow] fromView: nil]];
}

- (void) mouseDown: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  if ([e clickCount] == 2 && !is3D)
    {
      double x, y;
      if ([self dataPointForViewPoint: p x: &x y: &y x2: NULL y2: NULL]
          && [delegate respondsToSelector: @selector(plotView:addLabelAtX:y:)])
        [delegate plotView: self addLabelAtX: x y: y];
      return;
    }
  dragging = YES;
  dragStart = dragNow = lastRot = p;
}

- (void) mouseDragged: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  if (!dragging)
    return;
  dragNow = p;
  if (is3D)
    {
      NSSize d = NSMakeSize(p.x - lastRot.x, p.y - lastRot.y);
      lastRot = p;
      if ([delegate respondsToSelector: @selector(plotView:rotateBy:finished:)])
        [delegate plotView: self rotateBy: d finished: NO];
    }
  else
    [self setNeedsDisplay: YES];
  [self updateReadout: p];
}

- (void) mouseUp: (NSEvent *)e
{
  if (!dragging)
    return;
  dragging = NO;
  if (is3D)
    {
      if ([delegate respondsToSelector: @selector(plotView:rotateBy:finished:)])
        [delegate plotView: self rotateBy: NSZeroSize finished: YES];
      return;
    }
  [self setNeedsDisplay: YES];
  if (fabs(dragNow.x - dragStart.x) > 4 && fabs(dragNow.y - dragStart.y) > 4)
    {
      double x1, y1, x2, y2;
      if ([self dataPointForViewPoint: dragStart x: &x1 y: &y1 x2: NULL y2: NULL]
          && [self dataPointForViewPoint: dragNow x: &x2 y: &y2 x2: NULL y2: NULL]
          && [delegate respondsToSelector: @selector(plotView:zoomX::y::)])
        {
          /* keep reversed axes reversed */
          BOOL rx = G(geometry, @"xmin") > G(geometry, @"xmax");
          BOOL ry = G(geometry, @"ymin") > G(geometry, @"ymax");
          [delegate plotView: self
                       zoomX: rx ? MAX(x1, x2) : MIN(x1, x2)
                            : rx ? MIN(x1, x2) : MAX(x1, x2)
                           y: ry ? MAX(y1, y2) : MIN(y1, y2)
                            : ry ? MIN(y1, y2) : MAX(y1, y2)];
        }
    }
}

- (void) rightMouseDown: (NSEvent *)e
{
  if ([delegate respondsToSelector: @selector(plotViewUnzoom:)])
    [delegate plotViewUnzoom: self];
}

- (void) scrollWheel: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  double x, y, xa, xb, ya, yb, f;
  if (is3D || ![self dataPointForViewPoint: p x: &x y: &y x2: NULL y2: NULL])
    return;
  f = [e deltaY] > 0 ? 0.8 : 1.25;
  xa = G(geometry, @"xmin"); xb = G(geometry, @"xmax");
  ya = G(geometry, @"ymin"); yb = G(geometry, @"ymax");
  if (xlog > 1 || ylog > 1)
    return;   /* keep it simple on log axes: use rubber band instead */
  if ([delegate respondsToSelector: @selector(plotView:zoomX::y::)])
    [delegate plotView: self zoomX: x - (x - xa) * f : x + (xb - x) * f
                     y: y - (y - ya) * f : y + (yb - y) * f];
}

@end
