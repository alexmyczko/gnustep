/* PTCanvasView.m - rendering and tool interaction */
#import "PTCanvasView.h"
#import "PTDocument.h"
#import "PTState.h"

static NSArray *zoomLevels = nil;

static BOOL isPaintTool(int t)
{
  return t == PTToolPencil || t == PTToolBrush || t == PTToolEraser
    || t == PTToolSpray || t == PTToolLine || t == PTToolRect
    || t == PTToolEllipse || t == PTToolFill || t == PTToolGradient;
}

@interface PTCanvasView (Private)
- (void) beginDrag: (NSEvent *)e button: (int)b;
- (void) continueDrag: (NSEvent *)e;
- (void) endDrag: (NSEvent *)e;
@end

@implementation PTCanvasView

+ (NSArray *) zoomLevels
{
  if (zoomLevels == nil)
    {
      float z[] = { 0.125, 0.25, 0.5, 1, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64 };
      NSMutableArray *a = [NSMutableArray array];
      unsigned i;
      for (i = 0; i < sizeof(z) / sizeof(z[0]); i++)
        [a addObject: [NSNumber numberWithFloat: z[i]]];
      zoomLevels = [a copy];
    }
  return zoomLevels;
}

- (id) initWithFrame: (NSRect)f document: (PTDocument *)d magnifier: (BOOL)mag
{
  if ((self = [super initWithFrame: f]))
    {
      doc = d;
      zoom = mag ? 8 : 1;
      isMagnifier = mag;
      lastPaintX = lastPaintY = -1;
    }
  return self;
}

- (void) dealloc
{
  [self detach];
  [base release];
  [mask release];
  [super dealloc];
}

- (void) detach
{
  [sprayTimer invalidate];
  sprayTimer = nil;
  doc = nil;
}

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)e { return YES; }
- (BOOL) isOpaque { return YES; }

/* ------------------------------------------------------------------ */
/* geometry                                                             */

- (NSPoint) imageOrigin
{
  NSRect b = [self bounds];
  PTImage *img = [doc image];
  float iw = [img width] * zoom, ih = [img height] * zoom;
  return NSMakePoint(floor(MAX(0, (b.size.width - iw) / 2)),
                     floor(MAX(0, (b.size.height - ih) / 2)));
}

- (NSRect) viewRectForImageRect: (PTRect)r
{
  NSPoint o = [self imageOrigin];
  return NSMakeRect(o.x + r.x * zoom, o.y + r.y * zoom, r.w * zoom, r.h * zoom);
}

- (NSPoint) viewPointForImagePoint: (NSPoint)p
{
  NSPoint o = [self imageOrigin];
  return NSMakePoint(o.x + p.x * zoom, o.y + p.y * zoom);
}

- (NSPoint) imagePointForViewPoint: (NSPoint)p
{
  NSPoint o = [self imageOrigin];
  return NSMakePoint((p.x - o.x) / zoom, (p.y - o.y) / zoom);
}

- (PTRect) visibleImageRect
{
  NSRect v = [self visibleRect];
  NSPoint a = [self imagePointForViewPoint: v.origin];
  NSPoint b = [self imagePointForViewPoint:
                      NSMakePoint(NSMaxX(v), NSMaxY(v))];
  int x0 = (int)floor(a.x), y0 = (int)floor(a.y);
  return PTIntersectRect(PTMakeRect(x0, y0, (int)ceil(b.x) - x0,
                                    (int)ceil(b.y) - y0),
                         [[doc image] bounds]);
}

- (void) invalidateImageRect: (PTRect)r
{
  if (PTRectIsEmpty(r))
    return;
  [self setNeedsDisplayInRect: NSInsetRect([self viewRectForImageRect: r], -3, -3)];
}

- (float) zoom { return zoom; }

- (void) updateFrameSize
{
  NSScrollView *sv = [self enclosingScrollView];
  NSSize c = sv ? [sv contentSize] : [self frame].size;
  PTImage *img = [doc image];
  float w = MAX(ceil([img width] * zoom), c.width);
  float h = MAX(ceil([img height] * zoom), c.height);
  if (w != [self frame].size.width || h != [self frame].size.height)
    [self setFrameSize: NSMakeSize(w, h)];
  [self setNeedsDisplay: YES];
}

- (void) setZoom: (float)z aroundImagePoint: (NSPoint)ip
{
  NSRect vis = [self visibleRect];
  NSPoint vp = [self viewPointForImagePoint: ip], nvp;
  float rx = vp.x - vis.origin.x, ry = vp.y - vis.origin.y;
  z = MAX(0.125, MIN(z, 64));
  zoom = z;
  [self updateFrameSize];
  nvp = [self viewPointForImagePoint: ip];
  [self scrollPoint: NSMakePoint(floor(nvp.x - rx), floor(nvp.y - ry))];
  [self setNeedsDisplay: YES];
  [doc updateZoomPopup];
  [doc updateStatus];
  if (!isMagnifier)
    [[doc magnifier] setNeedsDisplay: YES];
  else
    [[doc canvas] setNeedsDisplay: YES];
}

- (NSPoint) visibleCenterImagePoint
{
  NSRect vis = [self visibleRect];
  return [self imagePointForViewPoint:
                 NSMakePoint(NSMidX(vis), NSMidY(vis))];
}

- (void) setZoom: (float)z
{
  [self setZoom: z aroundImagePoint: [self visibleCenterImagePoint]];
}

- (float) stepZoom: (int)dir
{
  NSArray *lv = [PTCanvasView zoomLevels];
  int i, n = [lv count];
  if (dir > 0)
    {
      for (i = 0; i < n; i++)
        if ([[lv objectAtIndex: i] floatValue] > zoom + 0.001)
          return [[lv objectAtIndex: i] floatValue];
      return [[lv lastObject] floatValue];
    }
  for (i = n - 1; i >= 0; i--)
    if ([[lv objectAtIndex: i] floatValue] < zoom - 0.001)
      return [[lv objectAtIndex: i] floatValue];
  return [[lv objectAtIndex: 0] floatValue];
}

- (void) zoomIn: (id)sender { [self setZoom: [self stepZoom: 1]]; }
- (void) zoomOut: (id)sender { [self setZoom: [self stepZoom: -1]]; }

- (void) zoomFit: (id)sender
{
  NSScrollView *sv = [self enclosingScrollView];
  NSSize c = [sv contentSize];
  PTImage *img = [doc image];
  float z = MIN((c.width - 8) / [img width], (c.height - 8) / [img height]);
  NSArray *lv = [PTCanvasView zoomLevels];
  int i;
  float best = [[lv objectAtIndex: 0] floatValue];
  for (i = 0; i < (int)[lv count]; i++)
    if ([[lv objectAtIndex: i] floatValue] <= z)
      best = [[lv objectAtIndex: i] floatValue];
  [self setZoom: best aroundImagePoint:
          NSMakePoint([img width] / 2.0, [img height] / 2.0)];
}

- (void) centerOnImagePoint: (NSPoint)ip
{
  NSRect vis = [self visibleRect];
  NSPoint vp = [self viewPointForImagePoint: ip];
  [self scrollPoint: NSMakePoint(floor(vp.x - vis.size.width / 2),
                                 floor(vp.y - vis.size.height / 2))];
  [self setNeedsDisplay: YES];
}

/* ------------------------------------------------------------------ */
/* drawing                                                              */

- (PTRect) brushFootprintAt: (int)x : (int)y
{
  PTState *st = [PTState shared];
  int t = st->tool, s;
  if (t == PTToolPencil)
    return PTMakeRect(x, y, 1, 1);
  if (st->shape == PTShapeCustom && st->customBrush)
    {
      int bw = [st->customBrush width], bh = [st->customBrush height];
      return PTMakeRect(x - bw / 2, y - bh / 2, bw, bh);
    }
  s = st->size;
  if (t == PTToolSpray)
    s = (s < 3 ? 8 : s) * 2 + 1;
  return PTMakeRect(x - (s - 1) / 2, y - (s - 1) / 2, s, s);
}

- (void) strokeAnts: (NSRect)r phase: (int)phase color: (NSColor *)c2
{
  NSBezierPath *p = [NSBezierPath bezierPathWithRect: NSInsetRect(r, 0.5, 0.5)];
  CGFloat dash[2] = { 4, 4 };
  [p setLineWidth: 1];
  [[NSColor whiteColor] set];
  [p stroke];
  [p setLineDash: dash count: 2 phase: phase];
  [c2 set];
  [p stroke];
}

- (void) drawRect: (NSRect)rect
{
  PTImage *img = [doc image];
  PTPixel *comp = [doc compositePixels];
  int iw, ih, x0, y0, x1, y1, w, h, i, j;
  NSRect ir, R;
  NSPoint o;
  NSBitmapImageRep *rep;
  unsigned char *out;
  int *cols;

  [[NSColor colorWithCalibratedWhite: 0.42 alpha: 1] set];
  NSRectFill(rect);
  if (img == nil || comp == NULL)
    return;
  iw = [img width];
  ih = [img height];
  o = [self imageOrigin];
  ir = [self viewRectForImageRect: [img bounds]];
  R = NSIntersectionRect(rect, ir);
  if (NSIsEmptyRect(R))
    return;
  x0 = (int)floor(NSMinX(R)); y0 = (int)floor(NSMinY(R));
  x1 = (int)ceil(NSMaxX(R));  y1 = (int)ceil(NSMaxY(R));
  x1 = MIN(x1, (int)ceil(NSMaxX(ir)));
  y1 = MIN(y1, (int)ceil(NSMaxY(ir)));
  w = x1 - x0;
  h = y1 - y0;
  if (w <= 0 || h <= 0)
    return;

  rep = [[NSBitmapImageRep alloc]
          initWithBitmapDataPlanes: NULL pixelsWide: w pixelsHigh: h
                     bitsPerSample: 8 samplesPerPixel: 3 hasAlpha: NO
                          isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
                       bytesPerRow: w * 3 bitsPerPixel: 24];
  out = [rep bitmapData];
  cols = malloc(sizeof(int) * w);
  for (i = 0; i < w; i++)
    cols[i] = MAX(0, MIN(iw - 1, (int)floor((x0 + i + 0.5 - o.x) / zoom)));
  for (j = 0; j < h; j++)
    {
      int vy = y0 + j;
      int iy = MAX(0, MIN(ih - 1, (int)floor((vy + 0.5 - o.y) / zoom)));
      PTPixel *row = comp + iy * iw;
      /* GNUstep draws NSBitmapImageRep rows bottom-up in a flipped view,
       * so fill the buffer in reverse row order to keep row 0 at the top */
      unsigned char *op = out + (h - 1 - j) * w * 3;
      for (i = 0; i < w; i++, op += 3)
        {
          PTPixel p = row[cols[i]];
          int a = PTA(p);
          if (a == 255)
            {
              op[0] = PTR(p); op[1] = PTG(p); op[2] = PTB(p);
            }
          else
            {
              int vx = x0 + i;
              int ck = (((vx - (int)o.x) >> 3) + ((vy - (int)o.y) >> 3)) & 1 ? 200 : 240;
              op[0] = (PTR(p) * a + ck * (255 - a)) / 255;
              op[1] = (PTG(p) * a + ck * (255 - a)) / 255;
              op[2] = (PTB(p) * a + ck * (255 - a)) / 255;
            }
        }
    }
  free(cols);
  [rep drawInRect: NSMakeRect(x0, y0, w, h)];
  [rep release];

  /* pixel grid */
  if ([doc showGrid] && zoom >= 4)
    {
      PTRect vr = [self visibleImageRect];
      [[NSColor colorWithCalibratedWhite: 0 alpha: 0.18] set];
      for (i = vr.x; i <= vr.x + vr.w; i++)
        NSRectFillUsingOperation(NSMakeRect(o.x + i * zoom, y0, 1, h),
                                 NSCompositeSourceOver);
      for (j = vr.y; j <= vr.y + vr.h; j++)
        NSRectFillUsingOperation(NSMakeRect(x0, o.y + j * zoom, w, 1),
                                 NSCompositeSourceOver);
    }
  /* tile grid */
  if ([doc showTileGrid])
    {
      int tw = MAX(1, [doc tileWidth]), th = MAX(1, [doc tileHeight]);
      [[NSColor colorWithCalibratedRed: 0.1 green: 0.35 blue: 1 alpha: 0.6] set];
      for (i = 0; i <= iw; i += tw)
        if (o.x + i * zoom >= x0 - 1 && o.x + i * zoom <= x1)
          NSRectFillUsingOperation(NSMakeRect(o.x + i * zoom, y0, 1, h),
                                   NSCompositeSourceOver);
      for (j = 0; j <= ih; j += th)
        if (o.y + j * zoom >= y0 - 1 && o.y + j * zoom <= y1)
          NSRectFillUsingOperation(NSMakeRect(x0, o.y + j * zoom, w, 1),
                                   NSCompositeSourceOver);
    }

  /* selection / floating selection */
  if (!PTRectIsEmpty([doc selection]))
    [self strokeAnts: [self viewRectForImageRect: [doc selection]]
               phase: [doc antsPhase]
               color: [doc hasFloat] ? [NSColor blueColor] : [NSColor blackColor]];

  /* the other view's area */
  if (!isMagnifier && [doc magnifier])
    {
      PTRect mr = [[doc magnifier] visibleImageRect];
      NSBezierPath *p = [NSBezierPath bezierPathWithRect:
        NSInsetRect([self viewRectForImageRect: mr], 0.5, 0.5)];
      [[NSColor redColor] set];
      [p stroke];
    }

  /* brush outline */
  if (hoverIn && !tracking && isPaintTool([PTState shared]->tool)
      && [PTState shared]->tool != PTToolFill
      && [PTState shared]->tool != PTToolGradient && zoom >= 2)
    {
      NSRect br = [self viewRectForImageRect:
                          [self brushFootprintAt: hoverX : hoverY]];
      NSBezierPath *p = [NSBezierPath bezierPathWithRect: NSInsetRect(br, 0.5, 0.5)];
      [[NSColor colorWithCalibratedWhite: 1 alpha: 0.8] set];
      [p stroke];
      p = [NSBezierPath bezierPathWithRect: NSInsetRect(br, -0.5, -0.5)];
      [[NSColor colorWithCalibratedWhite: 0 alpha: 0.8] set];
      [p stroke];
    }
}

/* ------------------------------------------------------------------ */
/* hover / status                                                       */

- (BOOL) hoverPoint: (int *)x : (int *)y
{
  *x = hoverX;
  *y = hoverY;
  return hoverIn;
}

- (void) invalidateHover
{
  if (hoverIn)
    [self invalidateImageRect: [self brushFootprintAt: hoverX : hoverY]];
}

- (void) setHoverFromWindowPoint: (NSPoint)wp
{
  NSPoint p = [self convertPoint: wp fromView: nil];
  NSPoint ip = [self imagePointForViewPoint: p];
  int x = (int)floor(ip.x), y = (int)floor(ip.y);
  BOOL inside = NSPointInRect(p, [self visibleRect])
    && x >= 0 && y >= 0 && x < [[doc image] width] && y < [[doc image] height];
  if (inside == hoverIn && x == hoverX && y == hoverY)
    return;
  [self invalidateHover];
  hoverIn = inside;
  hoverX = x;
  hoverY = y;
  [self invalidateHover];
  if (inside)
    [doc updateStatus];
}

- (void) resetHover
{
  hoverIn = NO;
}

- (void) mouseMoved: (NSEvent *)e
{
  NSEnumerator *en = [[doc canvases] objectEnumerator];
  PTCanvasView *c;
  while ((c = [en nextObject]))
    [c setHoverFromWindowPoint: [e locationInWindow]];
}

/* ------------------------------------------------------------------ */
/* painting                                                             */

- (PTPaintCtx) ctx
{
  PTState *st = [PTState shared];
  PTLayer *l = [[doc image] activeLayer];
  PTPaintCtx c;
  memset(&c, 0, sizeof(c));
  c.px = [l pixels];
  c.base = base ? [base bytes] : NULL;
  c.mask = mask ? [mask mutableBytes] : NULL;
  c.w = [l width];
  c.h = [l height];
  c.clip = [doc paintClip];
  c.color = button == 1 ? st->bg : st->fg;
  c.opacity = st->opacity * 255 / 100;
  c.erase = (dragTool == PTToolEraser);
  c.mirror = st->mirror;
  c.size = (dragTool == PTToolPencil) ? 1 : st->size;
  c.shape = (dragTool == PTToolPencil) ? PTShapeSquare : st->shape;
  if (c.shape == PTShapeCustom && st->customBrush == nil)
    c.shape = PTShapeRound;
  c.fade = (dragTool == PTToolPencil) ? 0 : st->fade;
  c.custom = st->customBrush;
  c.customUseColor = st->customUseColor;
  c.dirty = PTMakeRect(0, 0, 0, 0);
  return c;
}

- (void) startStroke
{
  PTLayer *l = [[doc image] activeLayer];
  [base release];
  [mask release];
  base = [[l data] mutableCopy];
  mask = [[NSMutableData alloc] initWithLength: (NSUInteger)[l width] * [l height]];
  shapeDirty = PTMakeRect(0, 0, 0, 0);
}

- (void) endStroke
{
  [base release];
  base = nil;
  [mask release];
  mask = nil;
}

- (void) pickAt: (int)x : (int)y
{
  PTState *st = [PTState shared];
  PTImage *img = [doc image];
  PTPixel *src, p;
  int i;
  if (x < 0 || y < 0 || x >= [img width] || y >= [img height])
    return;
  src = st->sampleMerged ? [doc compositePixels] : [[img activeLayer] pixels];
  p = src[y * [img width] + x];
  if (button == 1)
    st->bg = p;
  else
    st->fg = p;
  st->paletteMark = -1;
  for (i = 0; i < st->paletteCount; i++)
    if ((st->palette[i] | 0xff000000u) == (p | 0xff000000u))
      {
        st->paletteMark = i;
        break;
      }
  [st changed];
}

/* restore the area of the previous shape preview from the stroke base */
- (void) restoreShapeArea
{
  PTLayer *l = [[doc image] activeLayer];
  PTPixel *px = [l pixels];
  const PTPixel *b = [base bytes];
  unsigned char *m = [mask mutableBytes];
  int w = [l width], y;
  PTRect r = PTIntersectRect(shapeDirty, [[doc image] bounds]);
  for (y = r.y; y < r.y + r.h; y++)
    {
      memcpy(px + y * w + r.x, b + y * w + r.x, sizeof(PTPixel) * r.w);
      memset(m + y * w + r.x, 0, r.w);
    }
}

- (void) drawShapeTo: (int)ex : (int)ey shift: (BOOL)shift
{
  PTState *st = [PTState shared];
  PTPaintCtx c;
  PTRect dirty;

  [self restoreShapeArea];
  c = [self ctx];
  if (shift)
    {
      int dx = ex - sx, dy = ey - sy;
      if (dragTool == PTToolRect || dragTool == PTToolEllipse)
        {
          int m = MAX(abs(dx), abs(dy));
          ex = sx + (dx < 0 ? -m : m);
          ey = sy + (dy < 0 ? -m : m);
        }
      else
        {
          /* snap to 0 / 45 / 90 degrees */
          if (abs(dx) > 2 * abs(dy)) ey = sy;
          else if (abs(dy) > 2 * abs(dx)) ex = sx;
          else
            {
              int m = MAX(abs(dx), abs(dy));
              ex = sx + (dx < 0 ? -m : m);
              ey = sy + (dy < 0 ? -m : m);
            }
        }
    }
  switch (dragTool)
    {
    case PTToolLine:
      PTPaintLine(&c, sx, sy, ex, ey);
      break;
    case PTToolRect:
      PTPaintRect(&c, sx, sy, ex, ey, st->filled);
      break;
    case PTToolEllipse:
      PTPaintEllipse(&c, sx, sy, ex, ey, st->filled);
      break;
    case PTToolGradient:
      PTPaintGradient(&c, button == 1 ? st->bg : st->fg,
                      button == 1 ? st->fg : st->bg, sx, sy, ex, ey,
                      st->gradientDithered, st->gradientRadial);
      break;
    }
  dirty = PTUnionRect(shapeDirty, c.dirty);
  shapeDirty = c.dirty;
  [doc imageChanged: dirty];
  [doc setStatus: [NSString stringWithFormat: @"%@  %d,%d -> %d,%d  (%d x %d)",
                            PTToolName(dragTool), sx, sy, ex, ey,
                            abs(ex - sx) + 1, abs(ey - sy) + 1]];
}

- (void) sprayTick: (NSTimer *)t
{
  PTPaintCtx c;
  PTState *st = [PTState shared];
  if (!tracking || dragTool != PTToolSpray || doc == nil)
    return;
  c = [self ctx];
  PTPaintSpray(&c, lx, ly, st->size < 3 ? 8 : st->size, st->sprayDensity);
  [doc imageChanged: c.dirty];
}

- (NSPoint) eventImagePoint: (NSEvent *)e
{
  return [self imagePointForViewPoint:
                 [self convertPoint: [e locationInWindow] fromView: nil]];
}

- (void) beginDrag: (NSEvent *)e button: (int)b
{
  PTState *st = [PTState shared];
  NSPoint ip = [self eventImagePoint: e];
  int x = (int)floor(ip.x), y = (int)floor(ip.y);
  unsigned mods = [e modifierFlags];
  int tool = st->tool;
  PTPaintCtx c;

  if (doc == nil)
    return;
  [doc becameActive];
  [[self window] makeFirstResponder: self];
  button = b;
  if (b == 2 || spaceDown)
    tool = PTToolHand;
  else if ((mods & NSControlKeyMask) && isPaintTool(tool))
    tool = PTToolPicker;
  dragTool = tool;
  tracking = YES;
  sx = lx = x;
  sy = ly = y;
  [self invalidateHover];
  if (tool != PTToolMove && tool != PTToolHand && tool != PTToolZoom
      && [doc hasFloat])
    [doc anchorFloat];

  switch (tool)
    {
    case PTToolHand:
      panStart = [e locationInWindow];
      panOrigin = [self visibleRect].origin;
      break;
    case PTToolZoom:
      tracking = NO;
      [self setZoom: b == 0 ? [self stepZoom: 1] : [self stepZoom: -1]
        aroundImagePoint: ip];
      break;
    case PTToolPicker:
      [self pickAt: x : y];
      break;
    case PTToolSelect:
      shapeDirty = PTMakeRect(0, 0, 0, 0);   /* used as "moved" flag */
      break;
    case PTToolMove:
      if (![doc hasFloat])
        [doc liftSelection];
      break;
    case PTToolFill:
      {
        PTImage *img = [doc image];
        [doc pushUndo: @"Fill"];
        [self startStroke];
        c = [self ctx];
        PTPaintFill(&c, st->sampleMerged ? [doc compositePixels] : [base bytes],
                    x, y, st->tolerance, st->contiguous);
        [doc imageChanged: c.dirty];
        [self endStroke];
        tracking = NO;
        (void)img;
      }
      break;
    case PTToolPencil:
    case PTToolBrush:
    case PTToolEraser:
      [doc pushUndo: PTToolName(tool)];
      [self startStroke];
      c = [self ctx];
      if ((mods & NSShiftKeyMask) && lastPaintX >= 0)
        PTPaintLine(&c, lastPaintX, lastPaintY, x, y);
      else
        PTPaintStamp(&c, x, y);
      [doc imageChanged: c.dirty];
      break;
    case PTToolSpray:
      [doc pushUndo: @"Airbrush"];
      [self startStroke];
      [self sprayTick: nil];
      sprayTimer = [NSTimer timerWithTimeInterval: 0.04 target: self
                                         selector: @selector(sprayTick:)
                                         userInfo: nil repeats: YES];
      [[NSRunLoop currentRunLoop] addTimer: sprayTimer forMode: NSDefaultRunLoopMode];
      [[NSRunLoop currentRunLoop] addTimer: sprayTimer forMode: NSEventTrackingRunLoopMode];
      break;
    case PTToolLine:
    case PTToolRect:
    case PTToolEllipse:
    case PTToolGradient:
      [doc pushUndo: PTToolName(tool)];
      [self startStroke];
      [self drawShapeTo: x : y shift: NO];
      break;
    }
}

- (void) continueDrag: (NSEvent *)e
{
  NSPoint ip = [self eventImagePoint: e];
  int x = (int)floor(ip.x), y = (int)floor(ip.y);
  BOOL shift = ([e modifierFlags] & NSShiftKeyMask) != 0;
  PTPaintCtx c;

  if (!tracking || doc == nil)
    return;
  [self mouseMoved: e];
  switch (dragTool)
    {
    case PTToolHand:
      {
        NSPoint p = [e locationInWindow];
        [self scrollPoint: NSMakePoint(panOrigin.x - (p.x - panStart.x),
                                       panOrigin.y + (p.y - panStart.y))];
        if (!isMagnifier)
          [[doc magnifier] setNeedsDisplay: YES];
        else
          [[doc canvas] setNeedsDisplay: YES];
      }
      break;
    case PTToolPicker:
      if (x != lx || y != ly)
        [self pickAt: x : y];
      break;
    case PTToolSelect:
      {
        int ex = x, ey = y;
        if (shift)
          {
            int m = MAX(abs(x - sx), abs(y - sy));
            ex = sx + (x < sx ? -m : m);
            ey = sy + (y < sy ? -m : m);
          }
        shapeDirty = PTMakeRect(0, 0, 1, 1);
        [doc setSelection: PTIntersectRect(PTRectFromPoints(sx, sy, ex, ey),
                                           [[doc image] bounds])];
      }
      break;
    case PTToolMove:
      if (x != lx || y != ly)
        [doc moveFloatBy: x - lx : y - ly];
      break;
    case PTToolPencil:
    case PTToolBrush:
    case PTToolEraser:
      if (x != lx || y != ly)
        {
          c = [self ctx];
          PTPaintLine(&c, lx, ly, x, y);
          [doc imageChanged: c.dirty];
        }
      break;
    case PTToolSpray:
      lx = x;
      ly = y;
      [self sprayTick: nil];
      break;
    case PTToolLine:
    case PTToolRect:
    case PTToolEllipse:
    case PTToolGradient:
      [self drawShapeTo: x : y shift: shift];
      break;
    }
  lx = x;
  ly = y;
}

- (void) endDrag: (NSEvent *)e
{
  if (!tracking)
    return;
  [sprayTimer invalidate];
  sprayTimer = nil;
  tracking = NO;
  switch (dragTool)
    {
    case PTToolSelect:
      if (PTRectIsEmpty(shapeDirty))
        [doc setSelection: PTMakeRect(0, 0, 0, 0)];
      break;
    case PTToolPencil:
    case PTToolBrush:
    case PTToolEraser:
    case PTToolLine:
      lastPaintX = lx;
      lastPaintY = ly;
      break;
    }
  [self endStroke];
  [doc updateStatus];
  [self invalidateHover];
}

- (void) cancelStroke
{
  [sprayTimer invalidate];
  sprayTimer = nil;
  tracking = NO;
  [self endStroke];
}

- (void) mouseDown: (NSEvent *)e { [self beginDrag: e button: 0]; }
- (void) rightMouseDown: (NSEvent *)e { [self beginDrag: e button: 1]; }
- (void) otherMouseDown: (NSEvent *)e { [self beginDrag: e button: 2]; }
- (void) mouseDragged: (NSEvent *)e { [self continueDrag: e]; }
- (void) rightMouseDragged: (NSEvent *)e { [self continueDrag: e]; }
- (void) otherMouseDragged: (NSEvent *)e { [self continueDrag: e]; }
- (void) mouseUp: (NSEvent *)e { [self endDrag: e]; }
- (void) rightMouseUp: (NSEvent *)e { [self endDrag: e]; }
- (void) otherMouseUp: (NSEvent *)e { [self endDrag: e]; }

- (void) scrollWheel: (NSEvent *)e
{
  unsigned mods = [e modifierFlags];
  if (mods & (NSControlKeyMask | NSCommandKeyMask | NSAlternateKeyMask))
    {
      NSPoint ip = [self eventImagePoint: e];
      if ([e deltaY] > 0)
        [self setZoom: [self stepZoom: 1] aroundImagePoint: ip];
      else if ([e deltaY] < 0)
        [self setZoom: [self stepZoom: -1] aroundImagePoint: ip];
      return;
    }
  [super scrollWheel: e];
  if (!isMagnifier)
    [[doc magnifier] setNeedsDisplay: YES];
  else
    [[doc canvas] setNeedsDisplay: YES];
}

/* ------------------------------------------------------------------ */
/* keyboard                                                             */

- (void) nudge: (int)dx : (int)dy
{
  if (![doc hasFloat])
    {
      if (PTRectIsEmpty([doc selection]) && [PTState shared]->tool != PTToolMove)
        return;
      [doc liftSelection];
    }
  [doc moveFloatBy: dx : dy];
}

- (void) keyDown: (NSEvent *)e
{
  NSString *chars = [e charactersIgnoringModifiers];
  unsigned mods = [e modifierFlags];
  PTState *st = [PTState shared];
  int step = (mods & NSShiftKeyMask) ? 10 : 1, t;
  unichar ch;

  if ([chars length] == 0 || (mods & (NSCommandKeyMask | NSControlKeyMask)))
    {
      [super keyDown: e];
      return;
    }
  ch = [chars characterAtIndex: 0];
  switch (ch)
    {
    case ' ': spaceDown = YES; return;
    case NSLeftArrowFunctionKey:  [self nudge: -step : 0]; return;
    case NSRightArrowFunctionKey: [self nudge: step : 0]; return;
    case NSUpArrowFunctionKey:    [self nudge: 0 : -step]; return;
    case NSDownArrowFunctionKey:  [self nudge: 0 : step]; return;
    case '\r': case 3: [doc anchorFloat]; return;
    case 27:
      if ([doc hasFloat]) [doc anchorFloat];
      else [doc setSelection: PTMakeRect(0, 0, 0, 0)];
      return;
    case 127: case 8: case NSDeleteFunctionKey:
      [NSApp sendAction: @selector(delete:) to: nil from: self];
      return;
    case '+': case '=': [self zoomIn: nil]; return;
    case '-': [self zoomOut: nil]; return;
    case '1': [self setZoom: 1]; return;
    case '0': [self zoomFit: nil]; return;
    case '[': st->size = MAX(1, st->size - 1); [st changed]; [self invalidateHover]; return;
    case ']': st->size = MIN(64, st->size + 1); [st changed]; [self invalidateHover]; return;
    case 'x': [st swapColors]; return;
    case 'd': st->fg = 0xff000000u; st->bg = 0xffffffffu; [st changed]; return;
    case 'm':
      if ([doc magnifier] && hoverIn && !isMagnifier)
        {
          [[doc magnifier] centerOnImagePoint: NSMakePoint(hoverX + 0.5, hoverY + 0.5)];
          [self setNeedsDisplay: YES];
        }
      return;
    }
  for (t = 0; t < PTToolCount; t++)
    if ([PTToolKey(t) characterAtIndex: 0] == ch)
      {
        [st setTool: t];
        return;
      }
  [super keyDown: e];
}

- (void) keyUp: (NSEvent *)e
{
  NSString *chars = [e charactersIgnoringModifiers];
  if ([chars length] && [chars characterAtIndex: 0] == ' ')
    spaceDown = NO;
  else
    [super keyUp: e];
}

@end
