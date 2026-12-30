#import "MPMapView.h"
#import "MPTiles.h"
#import "MPPlace.h"
#import "MPRoute.h"
#import "MPUI.h"
#import "MPGlyphs.h"
#import "MPVector.h"
#include <math.h>

#define MINZOOM 2.0
#define MAXZOOM 20.0

@implementation MPAnnotation
+ (MPAnnotation *)annotationWithPlace:(MPPlace *)p style:(MPAnnStyle)s
{
  MPAnnotation *a = [[MPAnnotation new] autorelease];
  a->place = [p retain];
  a->style = s;
  return a;
}
- (void)dealloc { [place release]; [super dealloc]; }
- (MPPlace *)place { return place; }
@end

static double now(void) { return [NSDate timeIntervalSinceReferenceDate]; }
static double clampd(double v, double a, double b) { return v < a ? a : v > b ? b : v; }
static double ease(double t) { return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2; }

@implementation MPMapView

- (id)initWithFrame:(NSRect)f
{
  if ((self = [super initWithFrame:f]))
    {
      cx = MPLonToX(13.4); cy = MPLatToY(52.52); zoom = zoomTarget = 12;
      style = [[MPMapStyle styleWithIdent:@"explore"] retain];
      annotations = [NSMutableArray new];
      selectedRoute = 0;
      showScale = YES;
      [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tilesChanged:)
                                                   name:MPTilesChangedNotification object:nil];
    }
  return self;
}

- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [timer invalidate];
  [style release]; [annotations release]; [routes release];
  [super dealloc];
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (void)setDelegate:(id)d { delegate = d; }
- (void)setStyle:(MPMapStyle *)s
{
  [style autorelease]; style = [s retain];
  [self setNeedsDisplay:YES];
}
- (MPMapStyle *)style { return style; }
- (void)setLeftInset:(CGFloat)v { leftInset = v; [self setNeedsDisplay:YES]; }
- (CGFloat)leftInset { return leftInset; }
- (void)setShowScale:(BOOL)b { showScale = b; [self setNeedsDisplay:YES]; }

- (NSRect)usableRect
{
  NSRect b = [self bounds];
  b.origin.x += leftInset; b.size.width -= leftInset;
  if (b.size.width < 100) b = [self bounds];
  return b;
}

/* ---------------- projection ---------------- */

- (double)scale { return 256.0 * pow(2.0, zoom); }
- (double)zoom { return zoom; }

- (NSPoint)pointForWorldX:(double)wx y:(double)wy
{
  NSRect b = [self bounds];
  double s = [self scale];
  /* choose the world copy nearest to the centre */
  double dx = wx - cx;
  dx -= round(dx);
  return NSMakePoint((dx) * s + b.size.width / 2, (wy - cy) * s + b.size.height / 2);
}

- (NSPoint)pointForCoord:(MPCoord)c { return [self pointForWorldX:MPLonToX(c.lon) y:MPLatToY(c.lat)]; }

- (MPCoord)coordForPoint:(NSPoint)p
{
  NSRect b = [self bounds];
  double s = [self scale];
  double wx = cx + (p.x - b.size.width / 2) / s, wy = cy + (p.y - b.size.height / 2) / s;
  wx -= floor(wx);
  return MPCoordMake(MPYToLat(clampd(wy, 0, 1)), MPXToLon(wx));
}

- (MPCoord)centerCoord { return MPCoordMake(MPYToLat(cy), MPXToLon(cx - floor(cx))); }

- (MPCoord)usableCenterCoord
{
  NSRect u = [self usableRect];
  return [self coordForPoint:NSMakePoint(NSMidX(u), NSMidY(u))];
}

- (void)visibleMin:(MPCoord *)mn max:(MPCoord *)mx
{
  NSRect u = [self usableRect];
  MPCoord a = [self coordForPoint:NSMakePoint(NSMinX(u), NSMaxY(u))];
  MPCoord b = [self coordForPoint:NSMakePoint(NSMaxX(u), NSMinY(u))];
  if (b.lon < a.lon) b.lon += 360;
  *mn = a; *mx = b;
}

- (double)metresPerPixel
{
  double lat = MPYToLat(cy);
  return 40075016.686 * cos(lat * M_PI / 180.0) / [self scale];
}

- (void)clampCenter
{
  NSRect b = [self bounds];
  double s = [self scale];
  double half = b.size.height / 2 / s;
  if (half >= 0.5) cy = 0.5;
  else cy = clampd(cy, half, 1 - half);
  if (cx < -10 || cx > 10) cx -= floor(cx);
}

/* ---------------- animation ---------------- */

- (void)ensureTimer
{
  if (!timer)
    {
      timer = [NSTimer timerWithTimeInterval:1.0 / 60 target:self selector:@selector(tick:)
                                    userInfo:nil repeats:YES];
      [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSDefaultRunLoopMode];
      [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSEventTrackingRunLoopMode];
    }
}

- (void)regionChanged
{
  regionDirty = YES;
  lastInteraction = now();
  [self ensureTimer];
}

- (void)tick:(NSTimer *)t
{
  BOOL busy = NO;
  double tnow = now();
  if (flying)
    {
      double p = clampd((tnow - flyT0) / flyDur, 0, 1), e = ease(p);
      cx = fx0 + (fx1 - fx0) * e;
      cy = fy0 + (fy1 - fy0) * e;
      zoom = fz0 + (fz1 - fz0) * e - flyBump * sin(M_PI * p);
      zoomTarget = zoom;
      if (p >= 1) { flying = NO; zoom = zoomTarget = fz1; }
      busy = YES;
    }
  if (zooming)
    {
      NSRect b = [self bounds];
      double before = [self scale];
      double wx = cx + (anchorX - b.size.width / 2) / before;
      double wy = cy + (anchorY - b.size.height / 2) / before;
      double dz = zoomTarget - zoom;
      if (fabs(dz) < 0.004) { zoom = zoomTarget; zooming = NO; }
      else zoom += dz * 0.22;
      double after = [self scale];
      cx = wx - (anchorX - b.size.width / 2) / after;
      cy = wy - (anchorY - b.size.height / 2) / after;
      busy = YES;
    }
  if (coasting)
    {
      double s = [self scale];
      cx -= velX / 60.0 / s; cy -= velY / 60.0 / s;
      velX *= 0.92; velY *= 0.92;
      if (fabs(velX) < 8 && fabs(velY) < 8) coasting = NO;
      busy = YES;
    }
  if (busy) { [self clampCenter]; regionDirty = YES; lastInteraction = tnow; }
  if (busy || fading) [self setNeedsDisplay:YES];
  if (!busy && regionDirty && tnow - lastInteraction > 0.35)
    {
      regionDirty = NO;
      [delegate mapViewRegionDidChange:self];
    }
  if (!busy && !fading && !regionDirty && !dragging)
    { [timer invalidate]; timer = nil; }
}

- (void)stopAnimations { flying = NO; zooming = NO; coasting = NO; zoomTarget = zoom; }

- (void)setCenter:(MPCoord)c zoom:(double)z animated:(BOOL)anim
{
  z = clampd(z, MINZOOM, MAXZOOM);
  if (!anim)
    {
      [self stopAnimations];
      cx = MPLonToX(c.lon); cy = MPLatToY(c.lat); zoom = zoomTarget = z;
      [self clampCenter];
      [self setNeedsDisplay:YES];
      [self regionChanged];
      return;
    }
  [self stopAnimations];
  double tx = MPLonToX(c.lon), ty = MPLatToY(c.lat);
  /* go the short way round */
  double dx = tx - cx; dx -= round(dx); tx = cx + dx;
  fx0 = cx; fy0 = cy; fz0 = zoom; fx1 = tx; fy1 = ty; fz1 = z;
  NSRect b = [self bounds];
  double dist = hypot(dx, ty - cy) * 256.0 * pow(2.0, MIN(fz0, fz1));
  double vp = MAX(200, MIN(b.size.width, b.size.height));
  flyBump = dist > vp ? clampd(log2(dist / vp) * 0.9, 0, 9) : 0;
  flyDur = 0.45 + 0.12 * flyBump + 0.04 * fabs(fz1 - fz0);
  if (flyDur > 1.8) flyDur = 1.8;
  flyT0 = now();
  flying = YES;
  [self regionChanged];
}

- (void)flyTo:(MPCoord)c zoom:(double)z
{
  /* centre c in the usable rect: offset the real centre to the left */
  NSRect b = [self bounds], u = [self usableRect];
  z = clampd(z, MINZOOM, MAXZOOM);
  double s = 256.0 * pow(2.0, z);
  double offx = (NSMidX(u) - NSMidX(b)) / s;
  double offy = (NSMidY(u) - NSMidY(b)) / s;
  double wx = MPLonToX(c.lon) - offx, wy = MPLatToY(c.lat) - offy;
  [self setCenter:MPCoordMake(MPYToLat(wy), MPXToLon(wx)) zoom:z animated:YES];
}

- (void)fitMin:(MPCoord)mn max:(MPCoord)mx animated:(BOOL)anim maxZoom:(double)mz
{
  NSRect u = NSInsetRect([self usableRect], 70, 70);
  if (u.size.width < 50 || u.size.height < 50) u = [self usableRect];
  double x0 = MPLonToX(mn.lon), x1 = MPLonToX(mx.lon);
  double y0 = MPLatToY(mx.lat), y1 = MPLatToY(mn.lat);
  double w = MAX(fabs(x1 - x0), 1e-9), h = MAX(fabs(y1 - y0), 1e-9);
  double z = log2(MIN(u.size.width / (w * 256), u.size.height / (h * 256)));
  z = clampd(z, MINZOOM, MIN(mz, MAXZOOM));
  MPCoord c = MPCoordMake(MPYToLat((y0 + y1) / 2), MPXToLon((x0 + x1) / 2));
  if (anim) [self flyTo:c zoom:z];
  else
    {
      NSRect b = [self bounds], uu = [self usableRect];
      double s = 256.0 * pow(2.0, z);
      double wx = (x0 + x1) / 2 - (NSMidX(uu) - NSMidX(b)) / s;
      double wy = (y0 + y1) / 2 - (NSMidY(uu) - NSMidY(b)) / s;
      [self setCenter:MPCoordMake(MPYToLat(wy), MPXToLon(wx)) zoom:z animated:NO];
    }
}

- (void)zoomBy:(double)dz
{
  NSRect u = [self usableRect];
  if (flying) [self stopAnimations];
  anchorX = NSMidX(u); anchorY = NSMidY(u);
  zoomTarget = clampd(round((zooming ? zoomTarget : zoom) + dz), MINZOOM, MAXZOOM);
  zooming = YES;
  [self regionChanged];
}

- (void)tilesChanged:(NSNotification *)n { [self setNeedsDisplay:YES]; }

/* ---------------- annotations ---------------- */

- (NSArray *)annotations { return annotations; }
- (void)setAnnotations:(NSArray *)a { [annotations setArray:a]; [self setNeedsDisplay:YES]; }
- (void)addAnnotation:(MPAnnotation *)a { [annotations addObject:a]; [self setNeedsDisplay:YES]; }
- (void)removeAnnotation:(MPAnnotation *)a { [annotations removeObjectIdenticalTo:a]; [self setNeedsDisplay:YES]; }
- (void)selectAnnotation:(MPAnnotation *)a
{
  NSEnumerator *e = [annotations objectEnumerator];
  MPAnnotation *x;
  while ((x = [e nextObject])) x->selected = (x == a);
  [self setNeedsDisplay:YES];
}
- (MPAnnotation *)annotationForPlace:(MPPlace *)p
{
  NSEnumerator *e = [annotations objectEnumerator];
  MPAnnotation *x;
  while ((x = [e nextObject])) if (x->place == p || [x->place isSameAs:p]) return x;
  return nil;
}

- (void)setRoutes:(NSArray *)r selected:(int)i
{
  [routes autorelease]; routes = [r retain];
  selectedRoute = i;
  hasHighlight = NO;
  [self setNeedsDisplay:YES];
}
- (void)setHighlightStepRange:(NSRange)r at:(MPCoord)c
{
  highlightRange = r; highlightCoord = c; hasHighlight = YES;
  [self setNeedsDisplay:YES];
}
- (void)clearHighlight { hasHighlight = NO; [self setNeedsDisplay:YES]; }

- (void)setUserLocation:(MPCoord)c accuracy:(double)m
{
  userLoc = c; userAccuracy = m; hasUserLoc = YES;
  [self setNeedsDisplay:YES];
}
- (BOOL)hasUserLocation { return hasUserLoc; }
- (MPCoord)userLocation { return userLoc; }

/* ---------------- drawing ---------------- */

static int cmpTriple(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }

static NSRect imageSubRect(NSImage *img, int d, int sx, int sy)
{
  /* the (sx,sy) sub-square at depth d of an image; image coords are y-up */
  NSSize s = [img size];
  double sub = s.width / (1 << d);
  return NSMakeRect(sx * sub, s.height - (sy + 1) * sub, sub, sub);
}

- (BOOL)drawFallbackForZ:(int)z x:(int)x y:(int)y inRect:(NSRect)r overlay:(BOOL)ov
{
  MPTileCache *tc = [MPTileCache shared];
  int d;
  for (d = 1; d <= 6 && z - d >= 0; d++)
    {
      int px = x >> d, py = y >> d;
      NSImage *img = [tc tileForStyle:style overlay:ov z:z - d x:px y:py load:NO loadedAt:NULL];
      if (img)
        {
          int mask = (1 << d) - 1;
          [img drawInRect:r fromRect:imageSubRect(img, d, x & mask, y & mask)
                operation:NSCompositeSourceOver fraction:1.0 respectFlipped:YES hints:nil];
          return YES;
        }
    }
  /* children (when zooming out) */
  if (z + 1 <= style->maxZoom)
    {
      int i, found = 0;
      NSImage *kids[4];
      for (i = 0; i < 4; i++)
        {
          kids[i] = [tc tileForStyle:style overlay:ov z:z + 1 x:x * 2 + (i & 1) y:y * 2 + (i >> 1)
                                load:NO loadedAt:NULL];
          if (kids[i]) found++;
        }
      if (found)
        {
          double hw = r.size.width / 2, hh = r.size.height / 2;
          for (i = 0; i < 4; i++)
            if (kids[i])
              [kids[i] drawInRect:NSMakeRect(r.origin.x + (i & 1) * hw, r.origin.y + (i >> 1) * hh, hw, hh)
                         fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:1.0
                   respectFlipped:YES hints:nil];
          return found == 4;
        }
    }
  return NO;
}

- (void)drawTileLayer:(BOOL)ov inRect:(NSRect)dirty
{
  NSRect b = [self bounds];
  MPTileCache *tc = [MPTileCache shared];
  int maxZ = style->maxZoom;
  int z = (int)floor(zoom + 0.35);
  if (z > maxZ) z = maxZ;
  if (z < 0) z = 0;
  int n = 1 << z;
  double ts = 256.0 * pow(2.0, zoom - z);
  double ox = b.size.width / 2 - cx * n * ts, oy = b.size.height / 2 - cy * n * ts;
  int tx0 = (int)floor((NSMinX(dirty) - ox) / ts), tx1 = (int)floor((NSMaxX(dirty) - ox) / ts);
  int ty0 = (int)floor((NSMinY(dirty) - oy) / ts), ty1 = (int)floor((NSMaxY(dirty) - oy) / ts);
  if (ty0 < 0) ty0 = 0;
  if (ty1 > n - 1) ty1 = n - 1;
  double t = now();
  BOOL exact = fabs(ts - 256.0) < 0.01;
  [[NSGraphicsContext currentContext] setImageInterpolation:
     exact ? NSImageInterpolationNone : (flying || zooming || dragging || coasting ? NSImageInterpolationLow : NSImageInterpolationHigh)];
  /* load centre tiles first: the network queue is LIFO, so request outer tiles first */
  int ctx = (int)floor((b.size.width / 2 - ox) / ts), cty = (int)floor((b.size.height / 2 - oy) / ts);
  int cnt = (tx1 - tx0 + 1) * (ty1 - ty0 + 1), k = 0;
  if (cnt <= 0 || cnt > 4000) return;
  int *ord = malloc(sizeof(int) * 3 * cnt);
  int x, y;
  for (y = ty0; y <= ty1; y++)
    for (x = tx0; x <= tx1; x++)
      {
        ord[k * 3] = -((x - ctx) * (x - ctx) + (y - cty) * (y - cty));
        ord[k * 3 + 1] = x; ord[k * 3 + 2] = y; k++;
      }
  qsort(ord, cnt, sizeof(int) * 3, cmpTriple);
  for (k = 0; k < cnt; k++)
    {
      x = ord[k * 3 + 1]; y = ord[k * 3 + 2];
      double l = floor(ox + x * ts), r = floor(ox + (x + 1) * ts);
      double tp = floor(oy + y * ts), bt = floor(oy + (y + 1) * ts);
      NSRect rect = NSMakeRect(l, tp, r - l, bt - tp);
      double loaded = 0;
      NSImage *img = [tc tileForStyle:style overlay:ov z:z x:x y:y load:YES loadedAt:&loaded];
      if (img)
        {
          double a = loaded > 0 ? clampd((t - loaded) / 0.22, 0, 1) : 1;
          if (a < 1)
            {
              fading = YES;
              [self drawFallbackForZ:z x:((x % n) + n) % n y:y inRect:rect overlay:ov];
            }
          [img drawInRect:rect fromRect:NSZeroRect operation:NSCompositeSourceOver fraction:a
           respectFlipped:YES hints:nil];
        }
      else
        [self drawFallbackForZ:z x:((x % n) + n) % n y:y inRect:rect overlay:ov];
    }
  free(ord);
}

- (void)strokeRoute:(MPRoute *)r selected:(BOOL)sel
{
  NSUInteger n = [r pointCount], i;
  const MPCoord *p = [r points];
  if (n < 2) return;
  NSBezierPath *path = [NSBezierPath bezierPath];
  NSPoint last = NSZeroPoint;
  NSRect vis = NSInsetRect([self bounds], -200, -200);
  BOOL moved = NO, lastIn = NO;
  for (i = 0; i < n; i++)
    {
      NSPoint q = [self pointForCoord:p[i]];
      BOOL in = NSPointInRect(q, vis);
      if (!moved) { [path moveToPoint:q]; last = q; moved = YES; lastIn = in; continue; }
      if (i != n - 1 && fabs(q.x - last.x) + fabs(q.y - last.y) < 1.5) continue;
      if (!in && !lastIn && i != n - 1) { [path moveToPoint:q]; last = q; continue; }
      [path lineToPoint:q];
      last = q; lastIn = in;
    }
  [path setLineCapStyle:NSRoundLineCapStyle];
  [path setLineJoinStyle:NSRoundLineJoinStyle];
  BOOL walk = r->mode == MPModeWalk;
  if (sel)
    {
      if (walk)
        {
          CGFloat dash[2] = {0.1, 11};
          [path setLineDash:dash count:2 phase:0];
          [path setLineWidth:9]; [MPHex(0x2650A8) set]; [path stroke];
          [path setLineWidth:6.5]; [MPHex(0x5B88E0) set]; [path stroke];
        }
      else
        {
          [path setLineWidth:10]; [MPHex(0x244A98) set]; [path stroke];
          [path setLineWidth:7]; [MPHex(r->mode == MPModeCycle ? 0x2E8E59 : 0x3F72D4) set]; [path stroke];
          if (r->mode == MPModeCycle)
            { [path setLineWidth:10]; [MPHex(0x226B45) set]; [path stroke];
              [path setLineWidth:7]; [MPHex(0x40A870) set]; [path stroke]; }
        }
    }
  else
    {
      if (walk) { CGFloat dash[2] = {0.1, 11}; [path setLineDash:dash count:2 phase:0]; }
      [path setLineWidth:9]; [MPHexA(0x7489AD, 0.9) set]; [path stroke];
      [path setLineWidth:6]; [MPHex(0xB6C3DA) set]; [path stroke];
    }
}

static void drawHaloText(NSString *s, NSPoint centreTop, NSFont *f, NSColor *c, NSColor *halo, CGFloat maxW)
{
  s = MPTruncate(s, f, maxW);
  NSSize sz = [s sizeWithAttributes:MPAttrs(f, c)];
  NSPoint p = NSMakePoint(round(centreTop.x - sz.width / 2), round(centreTop.y));
  NSDictionary *ha = MPAttrs(f, halo);
  int dx, dy;
  for (dx = -1; dx <= 1; dx++)
    for (dy = -1; dy <= 1; dy++)
      if (dx || dy) [s drawAtPoint:NSMakePoint(p.x + dx * 1.2, p.y + dy * 1.2) withAttributes:ha];
  [s drawAtPoint:p withAttributes:MPAttrs(f, c)];
}

static NSBezierPath *balloonPath(NSPoint tip, CGFloat r)
{
  NSBezierPath *p = [NSBezierPath bezierPath];
  NSPoint c = NSMakePoint(tip.x, tip.y - r * 2.05);
  [p moveToPoint:tip];
  [p curveToPoint:NSMakePoint(c.x - r, c.y + r * 0.15)
    controlPoint1:NSMakePoint(tip.x - r * 0.25, tip.y - r * 0.5)
    controlPoint2:NSMakePoint(c.x - r, c.y + r * 0.75)];
  [p appendBezierPathWithArcWithCenter:c radius:r startAngle:171 endAngle:9 clockwise:NO];
  [p curveToPoint:tip controlPoint1:NSMakePoint(c.x + r, c.y + r * 0.75)
    controlPoint2:NSMakePoint(tip.x + r * 0.25, tip.y - r * 0.5)];
  [p closePath];
  return p;
}

- (void)drawBalloonAt:(NSPoint)p color:(NSColor *)c glyph:(NSString *)g ann:(MPAnnotation *)a big:(BOOL)big
{
  CGFloat r = big ? 19 : 14;
  /* shadow ellipse */
  [[NSColor colorWithCalibratedWhite:0 alpha:0.18] set];
  [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(p.x - 7, p.y - 3, 14, 6)] fill];
  NSBezierPath *bp = balloonPath(NSMakePoint(p.x, p.y - 1), r);
  [NSGraphicsContext saveGraphicsState];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:0 yBy:1.5]; [[t transformBezierPath:bp] setLineWidth:1];
  [[NSColor colorWithCalibratedWhite:0 alpha:0.12] set];
  [[t transformBezierPath:bp] fill];
  [NSGraphicsContext restoreGraphicsState];
  [c set]; [bp fill];
  [[NSColor colorWithCalibratedWhite:1 alpha:0.95] set];
  [bp setLineWidth:2]; [bp stroke];
  NSRect gr = NSMakeRect(p.x - r * 0.62, p.y - 1 - r * 2.05 - r * 0.62, r * 1.24, r * 1.24);
  if ([g isEqual:@"pin"])
    {
      [[NSColor whiteColor] set];
      [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(gr, r * 0.32, r * 0.32)] fill];
    }
  else
    [MPGlyphs draw:g inRect:gr color:[NSColor whiteColor]];
  if (a) a->hitRect = NSMakeRect(p.x - r - 2, p.y - r * 3.1 - 2, r * 2 + 4, r * 3.1 + 4);
}

- (void)drawAnnotation:(MPAnnotation *)a labels:(NSMutableArray *)labelRects
{
  MPPlace *pl = a->place;
  NSPoint p = [self pointForCoord:pl->coord];
  NSRect vis = NSInsetRect([self bounds], -60, -80);
  if (!NSPointInRect(p, vis)) { a->hitRect = NSZeroRect; return; }
  p.x = round(p.x); p.y = round(p.y);
  NSColor *c = pl->color ? pl->color : MPHex(0xD4473C);
  BOOL dark = style->dark;
  NSColor *textC = dark ? [NSColor whiteColor] : MPLabel();
  NSColor *haloC = dark ? [NSColor colorWithCalibratedWhite:0 alpha:0.7] : [NSColor colorWithCalibratedWhite:1 alpha:0.9];
  switch (a->style)
    {
    case MPAnnPin:
      [self drawBalloonAt:p color:MPHex(0xD4473C) glyph:@"pin" ann:a big:a->selected];
      break;
    case MPAnnEnd:
      [self drawBalloonAt:p color:MPHex(0xD4473C) glyph:@"pin" ann:a big:YES];
      break;
    case MPAnnStart:
      {
        NSRect r = NSMakeRect(p.x - 9, p.y - 9, 18, 18);
        MPDrawSoftShadow(r, 9, 0.12);
        [[NSColor whiteColor] set]; [[NSBezierPath bezierPathWithOvalInRect:r] fill];
        [MPHex(0x3F72D4) set]; [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 4, 4)] fill];
        a->hitRect = NSInsetRect(r, -4, -4);
        break;
      }
    case MPAnnStop:
      {
        NSRect r = NSMakeRect(p.x - 11, p.y - 11, 22, 22);
        MPDrawSoftShadow(r, 11, 0.12);
        [[NSColor whiteColor] set]; [[NSBezierPath bezierPathWithOvalInRect:r] fill];
        [MPHex(0xDE8A2E) set]; [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 2, 2)] fill];
        MPDrawTextCentered([NSString stringWithFormat:@"%d", a->number], r, MPFont(11, MPWeightBold),
                           [NSColor whiteColor]);
        a->hitRect = NSInsetRect(r, -3, -3);
        break;
      }
    case MPAnnPOI:
    default:
      if (a->selected)
        [self drawBalloonAt:p color:c glyph:pl->glyph ann:a big:YES];
      else
        {
          CGFloat d = 24;
          NSRect r = NSMakeRect(p.x - d / 2, p.y - d / 2, d, d);
          [[NSColor colorWithCalibratedWhite:0 alpha:0.16] set];
          [[NSBezierPath bezierPathWithOvalInRect:NSOffsetRect(NSInsetRect(r, -1.5, -1.5), 0, 1)] fill];
          [[NSColor whiteColor] set];
          [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, -1.5, -1.5)] fill];
          [MPGlyphs drawBadge:pl->glyph inRect:r color:c];
          a->hitRect = NSInsetRect(r, -4, -4);
        }
      break;
    }
  /* label under the marker */
  if (a->style == MPAnnStart || a->style == MPAnnStop) return;
  if (!a->selected && (flying || zooming)) return;
  NSFont *f = MPFont(a->selected ? 13 : 11.5, a->selected ? MPWeightSemibold : MPWeightMedium);
  NSString *s = [pl title];
  CGFloat w = MIN(MPTextWidth(s, f), 150);
  NSRect lr = NSMakeRect(p.x - w / 2, p.y + (a->selected ? 4 : 14), w, [f pointSize] + 4);
  if (!a->selected)
    {
      NSEnumerator *e = [labelRects objectEnumerator];
      NSValue *v;
      while ((v = [e nextObject]))
        if (NSIntersectsRect([v rectValue], lr)) return;
    }
  [labelRects addObject:[NSValue valueWithRect:lr]];
  drawHaloText(s, NSMakePoint(p.x, lr.origin.y), f, textC, haloC, 150);
}

- (void)drawUserLocation
{
  NSPoint p = [self pointForCoord:userLoc];
  double mpp = [self metresPerPixel];
  double rad = userAccuracy / mpp;
  if (rad > 9 && rad < 2000)
    {
      NSRect hr = NSMakeRect(p.x - rad, p.y - rad, rad * 2, rad * 2);
      [MPHexA(0x3F72D4, 0.12) set]; [[NSBezierPath bezierPathWithOvalInRect:hr] fill];
      NSBezierPath *bp = [NSBezierPath bezierPathWithOvalInRect:hr];
      [bp setLineWidth:1]; [MPHexA(0x3F72D4, 0.35) set]; [bp stroke];
    }
  NSRect r = NSMakeRect(p.x - 10, p.y - 10, 20, 20);
  MPDrawSoftShadow(r, 10, 0.15);
  [[NSColor whiteColor] set]; [[NSBezierPath bezierPathWithOvalInRect:r] fill];
  [MPHex(0x3F72D4) set]; [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 3.5, 3.5)] fill];
}

- (void)drawScale
{
  NSRect u = [self usableRect];
  double mpp = [self metresPerPixel];
  BOOL metric = MPUseMetric();
  double unit = metric ? 1.0 : 0.3048;               /* metres per base unit (m or ft) */
  double maxPx = 110, maxLen = maxPx * mpp / unit;
  double nice[] = {1, 2, 5};
  double len = 1, p10 = pow(10, floor(log10(maxLen)));
  int i;
  for (i = 2; i >= 0; i--) if (nice[i] * p10 <= maxLen) { len = nice[i] * p10; break; }
  NSString *label;
  if (metric) label = len >= 1000 ? [NSString stringWithFormat:@"%g km", len / 1000] : [NSString stringWithFormat:@"%g m", len];
  else
    {
      double miles = maxLen / 5280.0;
      if (miles >= 0.2)
        {
          double p = pow(10, floor(log10(miles))); double l2 = p;
          for (i = 2; i >= 0; i--) if (nice[i] * p <= miles) { l2 = nice[i] * p; break; }
          len = l2 * 5280;
          label = [NSString stringWithFormat:@"%g mi", l2];
        }
      else label = [NSString stringWithFormat:@"%g ft", len];
    }
  double px = len * unit / mpp;
  NSPoint o = NSMakePoint(NSMinX(u) + 16, NSMinY(u) + 22);
  NSColor *fg = style->dark ? [NSColor whiteColor] : MPHex(0x3C4148);
  NSColor *halo = style->dark ? [NSColor colorWithCalibratedWhite:0 alpha:0.6] : [NSColor colorWithCalibratedWhite:1 alpha:0.85];
  NSRect bar = NSMakeRect(o.x, o.y, px, 4);
  MPFillRound(NSInsetRect(bar, -1.5, -1.5), 3, halo);
  MPFillRound(NSMakeRect(o.x, o.y, px / 2, 4), 1, fg);
  MPFillRound(NSMakeRect(o.x + px / 2, o.y, px / 2, 4), 1, style->dark ? MPHex(0x7F868E) : MPHex(0xFFFFFF));
  MPStrokeRound(bar, 1, fg, 1);
  drawHaloText(@"0", NSMakePoint(o.x, o.y - 16), MPFont(10.5, MPWeightSemibold), fg, halo, 100);
  drawHaloText(label, NSMakePoint(o.x + px, o.y - 16), MPFont(10.5, MPWeightSemibold), fg, halo, 100);
}

- (void)drawAttribution
{
  NSRect b = [self bounds];
  NSFont *f = MPFont(10, MPWeightRegular);
  NSString *s = style->attribution;
  CGFloat w = MIN(MPTextWidth(s, f) + 12, b.size.width - leftInset - 20);
  NSRect r = NSMakeRect(NSMaxX(b) - w - 6, NSMaxY(b) - 20, w, 16);
  MPFillRound(r, 5, [NSColor colorWithCalibratedWhite:1 alpha:style->dark ? 0.55 : 0.72]);
  MPDrawText(s, NSMakePoint(r.origin.x + 6, r.origin.y + 2), f, MPHex(0x3C4148), w - 12);
  attributionRect = r;
}

- (void)drawRect:(NSRect)dirty
{
  static int timing = -1;
  if (timing < 0) timing = getenv("MP_TIMING") != NULL;
  double t0 = timing ? now() : 0;
  fading = NO;
  NSRect b = [self bounds];
  [style->background set];
  NSRectFill(dirty);
  MPTileCache *tc = [MPTileCache shared];
  [tc beginFrame];
  [self drawTileLayer:NO inRect:b];
  if (style->overlayTemplate) [self drawTileLayer:YES inRect:b];
  [tc endFrame];
  [[NSGraphicsContext currentContext] setImageInterpolation:NSImageInterpolationHigh];

  /* routes: alternatives first */
  int i;
  for (i = (int)[routes count] - 1; i >= 0; i--)
    if (i != selectedRoute) [self strokeRoute:[routes objectAtIndex:i] selected:NO];
  if (selectedRoute >= 0 && selectedRoute < (int)[routes count])
    [self strokeRoute:[routes objectAtIndex:selectedRoute] selected:YES];
  if (hasHighlight)
    {
      NSPoint p = [self pointForCoord:highlightCoord];
      NSRect r = NSMakeRect(p.x - 8, p.y - 8, 16, 16);
      MPDrawSoftShadow(r, 8, 0.2);
      [[NSColor whiteColor] set]; [[NSBezierPath bezierPathWithOvalInRect:r] fill];
      NSBezierPath *bp = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(r, 2, 2)];
      [bp setLineWidth:3]; [MPHex(0x3F72D4) set]; [bp stroke];
    }

  if (style->vector || style->vectorLabels)
    {
      NSMutableArray *sp = [NSMutableArray array];
      NSEnumerator *ae = [annotations objectEnumerator];
      MPAnnotation *an;
      while ((an = [ae nextObject])) [sp addObject:[NSValue valueWithPoint:[self pointForCoord:an->place->coord]]];
      [[MPVector shared] setSuppressedPoints:sp];
    }
  if (style->vector || style->vectorLabels)
    [[MPVector shared] drawLabelsInView:self palette:style->palette labelsOnImagery:!style->vector];

  if (hasUserLoc) [self drawUserLocation];

  /* annotations: route waypoints and selection last */
  NSMutableArray *labels = [NSMutableArray array];
  NSEnumerator *e = [annotations objectEnumerator];
  MPAnnotation *a;
  MPAnnotation *sel = nil;
  while ((a = [e nextObject]))
    if (a->selected) sel = a;
  if (sel)
    {
      NSPoint sp = [self pointForCoord:sel->place->coord];
      [labels addObject:[NSValue valueWithRect:NSMakeRect(sp.x - 60, sp.y + 2, 120, 18)]];
    }
  e = [annotations objectEnumerator];
  while ((a = [e nextObject]))
    if (!a->selected && a->style == MPAnnPOI)
      [self drawAnnotation:a labels:labels];
  e = [annotations objectEnumerator];
  while ((a = [e nextObject]))
    if (!a->selected && a->style != MPAnnPOI)
      [self drawAnnotation:a labels:labels];
  if (sel) [self drawAnnotation:sel labels:labels];

  if (showScale) [self drawScale];
  [self drawAttribution];
  if (timing) fprintf(stderr, "frame %.1f ms (z %.2f)\n", (now() - t0) * 1000, zoom);
}

/* ---------------- events ---------------- */

- (MPAnnotation *)annotationAt:(NSPoint)p
{
  NSEnumerator *e = [annotations reverseObjectEnumerator];
  MPAnnotation *a;
  /* selected first */
  while ((a = [e nextObject]))
    if (a->selected && NSPointInRect(p, a->hitRect)) return a;
  e = [annotations reverseObjectEnumerator];
  while ((a = [e nextObject]))
    if (NSPointInRect(p, a->hitRect)) return a;
  return nil;
}

static double segDist(NSPoint p, NSPoint a, NSPoint b)
{
  double dx = b.x - a.x, dy = b.y - a.y, l = dx * dx + dy * dy;
  double t = l > 0 ? clampd(((p.x - a.x) * dx + (p.y - a.y) * dy) / l, 0, 1) : 0;
  return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy));
}

- (int)routeAt:(NSPoint)p
{
  int i;
  for (i = 0; i < (int)[routes count]; i++)
    {
      if (i == selectedRoute) continue;
      MPRoute *r = [routes objectAtIndex:i];
      NSUInteger n = [r pointCount], k;
      const MPCoord *pts = [r points];
      NSPoint prev = NSZeroPoint;
      for (k = 0; k < n; k++)
        {
          NSPoint q = [self pointForCoord:pts[k]];
          if (k && segDist(p, prev, q) < 8) return i;
          prev = q;
        }
    }
  return -1;
}

- (void)mouseDown:(NSEvent *)ev
{
  [[self window] makeFirstResponder:self];
  NSPoint p = [self convertPoint:[ev locationInWindow] fromView:nil];
  if (NSPointInRect(p, attributionRect))
    {
      [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:style->attributionURL]];
      return;
    }
  if ([ev clickCount] == 2)
    {
      [self stopAnimations];
      anchorX = p.x; anchorY = p.y;
      zoomTarget = clampd(round(zoom) + (([ev modifierFlags] & NSAlternateKeyMask) ? -1 : 1), MINZOOM, MAXZOOM);
      zooming = YES;
      [self regionChanged];
      return;
    }
  [self stopAnimations];
  downPoint = lastDrag = p;
  lastDragTime = now();
  dragging = NO;
  velX = velY = 0;
  downAnnotation = [self annotationAt:p];
}

- (void)mouseDragged:(NSEvent *)ev
{
  NSPoint p = [self convertPoint:[ev locationInWindow] fromView:nil];
  if (!dragging && hypot(p.x - downPoint.x, p.y - downPoint.y) < 3) return;
  if (!dragging) { dragging = YES; [[NSCursor closedHandCursor] set]; }
  double s = [self scale], t = now(), dt = MAX(t - lastDragTime, 1.0 / 240);
  double dx = p.x - lastDrag.x, dy = p.y - lastDrag.y;
  cx -= dx / s; cy -= dy / s;
  [self clampCenter];
  velX = velX * 0.5 + 0.5 * dx / dt;
  velY = velY * 0.5 + 0.5 * dy / dt;
  lastDrag = p; lastDragTime = t;
  [self setNeedsDisplay:YES];
  [self regionChanged];
}

- (void)mouseUp:(NSEvent *)ev
{
  NSPoint p = [self convertPoint:[ev locationInWindow] fromView:nil];
  if (dragging)
    {
      dragging = NO;
      [[NSCursor arrowCursor] set];
      if (now() - lastDragTime < 0.08 && hypot(velX, velY) > 150)
        {
          double sp = hypot(velX, velY), maxV = 4000;
          if (sp > maxV) { velX *= maxV / sp; velY *= maxV / sp; }
          coasting = YES;
          [self ensureTimer];
        }
      return;
    }
  if ([ev clickCount] > 1) return;
  MPAnnotation *a = [self annotationAt:p];
  if (a && a == downAnnotation) { [delegate mapView:self didClickAnnotation:a]; return; }
  int r = [self routeAt:p];
  if (r >= 0) { [delegate mapView:self didClickRoute:r]; return; }
  if (style->vector || style->vectorLabels)
    {
      MPPlace *poi = [[MPVector shared] poiAtPoint:p];
      if (poi) { [delegate mapView:self didClickPOI:poi]; return; }
    }
  [delegate mapView:self didClickEmptyAt:[self coordForPoint:p]];
}

- (void)scrollWheel:(NSEvent *)ev
{
  NSPoint p = [self convertPoint:[ev locationInWindow] fromView:nil];
  double d = [ev deltaY];
  if (d == 0) return;
  if (flying) [self stopAnimations];
  coasting = NO;
  anchorX = p.x; anchorY = p.y;
  double step = clampd(d, -3, 3) * 0.5;
  zoomTarget = clampd((zooming ? zoomTarget : zoom) + step, MINZOOM, MAXZOOM);
  zooming = YES;
  [self regionChanged];
}

- (void)keyDown:(NSEvent *)ev
{
  NSString *c = [ev charactersIgnoringModifiers];
  if (![c length]) return;
  unichar k = [c characterAtIndex:0];
  double s = [self scale], step = 120 / s;
  [self stopAnimations];
  switch (k)
    {
    case NSLeftArrowFunctionKey: cx -= step; break;
    case NSRightArrowFunctionKey: cx += step; break;
    case NSUpArrowFunctionKey: cy -= step; break;
    case NSDownArrowFunctionKey: cy += step; break;
    case '+': case '=': [self zoomBy:1]; return;
    case '-': case '_': [self zoomBy:-1]; return;
    default: [super keyDown:ev]; return;
    }
  [self clampCenter];
  [self setNeedsDisplay:YES];
  [self regionChanged];
}

- (NSMenu *)menuForEvent:(NSEvent *)ev
{
  NSPoint p = [self convertPoint:[ev locationInWindow] fromView:nil];
  contextCoord = [self coordForPoint:p];
  NSMenu *m = [[[NSMenu alloc] initWithTitle:@"Map"] autorelease];
  NSArray *items = [NSArray arrayWithObjects:@"Drop Pin", @"What's Here?", @"-",
                            @"Directions From Here", @"Directions To Here", @"-",
                            @"Centre Map Here", @"Copy Coordinates",
                            @"Edit on OpenStreetMap", nil];
  NSEnumerator *e = [items objectEnumerator];
  NSString *t;
  while ((t = [e nextObject]))
    {
      if ([t isEqual:@"-"]) { [m addItem:[NSMenuItem separatorItem]]; continue; }
      NSMenuItem *it = [m addItemWithTitle:t action:@selector(contextItem:) keyEquivalent:@""];
      [it setTarget:self];
    }
  return m;
}

- (void)contextItem:(id)sender
{
  NSString *t = [sender title];
  if ([t isEqual:@"Centre Map Here"]) { [self flyTo:contextCoord zoom:zoom]; return; }
  [delegate mapView:self contextAction:t at:contextCoord];
}

- (void)rightMouseDown:(NSEvent *)ev
{
  NSMenu *m = [self menuForEvent:ev];
  [NSMenu popUpContextMenu:m withEvent:ev forView:self];
}

- (void)setFrameSize:(NSSize)s
{
  [super setFrameSize:s];
  [self clampCenter];
}

- (NSImage *)snapshot
{
  NSRect b = [self bounds];
  [self lockFocus];
  NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithFocusedViewRect:b] autorelease];
  [self unlockFocus];
  NSImage *img = [[[NSImage alloc] initWithSize:b.size] autorelease];
  [img addRepresentation:rep];
  return img;
}
@end
