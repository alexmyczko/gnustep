#import "MPGlyphs.h"
#import "MPUI.h"
#include <math.h>

static NSRect R;                 /* current glyph rect */
#define X(v) (R.origin.x + (v) * R.size.width)
#define Y(v) (R.origin.y + (v) * R.size.height)
#define PT(a, b) NSMakePoint(X(a), Y(b))
#define W(v) ((v) * R.size.width)

static NSBezierPath *path(void) { return [NSBezierPath bezierPath]; }
static void strokeP(NSBezierPath *p, CGFloat w)
{
  [p setLineWidth:W(w)];
  [p setLineCapStyle:NSRoundLineCapStyle];
  [p setLineJoinStyle:NSRoundLineJoinStyle];
  [p stroke];
}
static void line(CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2, CGFloat w)
{
  NSBezierPath *p = path();
  [p moveToPoint:PT(x1, y1)]; [p lineToPoint:PT(x2, y2)];
  strokeP(p, w);
}
static NSBezierPath *poly(int n, const CGFloat *v)
{
  NSBezierPath *p = path();
  int i;
  [p moveToPoint:PT(v[0], v[1])];
  for (i = 1; i < n; i++) [p lineToPoint:PT(v[2 * i], v[2 * i + 1])];
  [p closePath];
  return p;
}
static NSBezierPath *polyline(int n, const CGFloat *v)
{
  NSBezierPath *p = path();
  int i;
  [p moveToPoint:PT(v[0], v[1])];
  for (i = 1; i < n; i++) [p lineToPoint:PT(v[2 * i], v[2 * i + 1])];
  return p;
}
static NSBezierPath *oval(CGFloat cx, CGFloat cy, CGFloat rx, CGFloat ry)
{
  return [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(X(cx - rx), Y(cy - ry), W(rx * 2), W(ry * 2))];
}
static NSBezierPath *rrect(CGFloat x, CGFloat y, CGFloat w, CGFloat h, CGFloat rad)
{
  return MPRoundPath(NSMakeRect(X(x), Y(y), W(w), W(h)), W(rad));
}
static void arrowHead(CGFloat x, CGFloat y, CGFloat angleDeg, CGFloat size, CGFloat w)
{
  /* angle: direction the arrow points, 0 = up, 90 = right (flipped coords) */
  double a = angleDeg * M_PI / 180.0;
  double dx = sin(a), dy = -cos(a);
  double px = -dy, py = dx;
  NSBezierPath *p = path();
  [p moveToPoint:PT(x - dx * size + px * size * 0.8, y - dy * size + py * size * 0.8)];
  [p lineToPoint:PT(x, y)];
  [p lineToPoint:PT(x - dx * size - px * size * 0.8, y - dy * size - py * size * 0.8)];
  strokeP(p, w);
}
static void starPath(CGFloat cx, CGFloat cy, CGFloat ro, CGFloat ri, BOOL fill, CGFloat w)
{
  NSBezierPath *p = path();
  int i;
  for (i = 0; i < 10; i++)
    {
      double a = -M_PI / 2 + i * M_PI / 5;
      double rr = (i % 2) ? ri : ro;
      NSPoint q = PT(cx + cos(a) * rr, cy + sin(a) * rr);
      if (i == 0) [p moveToPoint:q]; else [p lineToPoint:q];
    }
  [p closePath];
  if (fill) [p fill]; else { [p setLineJoinStyle:NSRoundLineJoinStyle]; [p setLineWidth:W(w)]; [p stroke]; }
}
static void textGlyph(NSString *s, CGFloat size, NSColor *c)
{
  NSFont *f = MPFont(W(size), MPWeightBold);
  MPDrawTextCentered(s, NSOffsetRect(R, 0, W(0.02)), f, c);
}

/* turn arrow: path from bottom centre going up then bending by angle */
static void turnArrow(double bend, BOOL uturn)
{
  NSBezierPath *p = path();
  if (uturn)
    {
      [p moveToPoint:PT(0.62, 0.88)];
      [p lineToPoint:PT(0.62, 0.42)];
      [p appendBezierPathWithArcWithCenter:PT(0.45, 0.42) radius:W(0.17) startAngle:0 endAngle:180 clockwise:YES];
      [p lineToPoint:PT(0.28, 0.66)];
      strokeP(p, 0.11);
      arrowHead(0.28, 0.70, 180, 0.15, 0.11);
      return;
    }
  double a = bend * M_PI / 180.0;
  double sx = 0.5, sy = 0.9, mx = 0.5, my = 0.5;
  double ex = mx + sin(a) * 0.34, ey = my - cos(a) * 0.34;
  if (bend > 100 || bend < -100) { mx = 0.5 - (bend > 0 ? 0.1 : -0.1); }
  [p moveToPoint:PT(sx, sy)];
  [p lineToPoint:PT(mx, my)];
  [p lineToPoint:PT(ex, ey)];
  strokeP(p, 0.11);
  arrowHead(ex, ey, bend, 0.15, 0.11);
}

@implementation MPGlyphs

+ (NSDictionary *)table
{
  static NSDictionary *t = nil;
  if (!t)
    {
      NSArray *names = [@"search xmark caret-left caret-right caret-down star star-solid pin "
        @"location map plus minus car walk bike bus share phone globe clock info directions "
        @"house briefcase cutlery cup wineglass cart fuel parking bed cross pill banknote "
        @"bolt camera tree building train airplane graduationcap book trash swap pencil flag "
        @"dot binoculars copy ellipsis sun cloud rain snow moon fog thunder leaf ticket dumbbell "
        @"scissors wrench bag museum church envelope shield mountain drop ship music "
        @"turn-left turn-right turn-slight-left turn-slight-right turn-sharp-left turn-sharp-right "
        @"uturn straight merge roundabout depart arrive compass list hand layers "
        @"lock person paw _91 _92 _93 _94 cloud-sun poi checkmark arrow-out "
        @"arrow-turn toilet basket tshirt tram gift medkit bike-parking charger scope"
        componentsSeparatedByString:@" "];
      NSMutableDictionary *d = [NSMutableDictionary dictionary];
      NSUInteger i;
      for (i = 0; i < [names count]; i++)
        [d setObject:[NSNumber numberWithInt:(int)i + 1] forKey:[names objectAtIndex:i]];
      t = [d copy];
    }
  return t;
}

+ (BOOL)hasGlyph:(NSString *)n { return [[self table] objectForKey:n] != nil; }

+ (void)draw:(NSString *)name inRect:(NSRect)r color:(NSColor *)c
{
  int g = [[[self table] objectForKey:name] intValue];
  NSRect saved = R;
  R = r;
  [c set];
  [NSGraphicsContext saveGraphicsState];
  switch (g)
    {
    case 1: /* search */
      [oval(0.43, 0.43, 0.26, 0.26) setLineWidth:W(0.1)];
      strokeP(oval(0.43, 0.43, 0.26, 0.26), 0.1);
      line(0.63, 0.63, 0.86, 0.86, 0.12);
      break;
    case 2: /* xmark */
      line(0.25, 0.25, 0.75, 0.75, 0.11); line(0.75, 0.25, 0.25, 0.75, 0.11);
      break;
    case 3: { CGFloat v[] = {0.62, 0.2, 0.32, 0.5, 0.62, 0.8}; strokeP(polyline(3, v), 0.12); break; }
    case 4: { CGFloat v[] = {0.38, 0.2, 0.68, 0.5, 0.38, 0.8}; strokeP(polyline(3, v), 0.12); break; }
    case 5: { CGFloat v[] = {0.2, 0.38, 0.5, 0.68, 0.8, 0.38}; strokeP(polyline(3, v), 0.12); break; }
    case 6: starPath(0.5, 0.53, 0.42, 0.18, NO, 0.08); break;
    case 7: starPath(0.5, 0.53, 0.44, 0.19, YES, 0); break;
    case 8: /* pin */
      {
        NSBezierPath *p = path();
        [p moveToPoint:PT(0.5, 0.95)];
        [p curveToPoint:PT(0.18, 0.38) controlPoint1:PT(0.38, 0.75) controlPoint2:PT(0.18, 0.58)];
        [p appendBezierPathWithArcWithCenter:PT(0.5, 0.38) radius:W(0.32) startAngle:180 endAngle:0 clockwise:NO];
        [p curveToPoint:PT(0.5, 0.95) controlPoint1:PT(0.82, 0.58) controlPoint2:PT(0.62, 0.75)];
        [p closePath];
        [p appendBezierPath:oval(0.5, 0.38, 0.12, 0.12)];
        [p setWindingRule:NSEvenOddWindingRule];
        [p fill];
        break;
      }
    case 9: { CGFloat v[] = {0.85, 0.15, 0.13, 0.45, 0.5, 0.52, 0.56, 0.88}; [poly(4, v) fill]; break; }
    case 10: /* map */
      {
        CGFloat v[] = {0.1, 0.25, 0.37, 0.15, 0.63, 0.25, 0.9, 0.15, 0.9, 0.75, 0.63, 0.85, 0.37, 0.75, 0.1, 0.85};
        strokeP(poly(8, v), 0.08);
        line(0.37, 0.15, 0.37, 0.75, 0.08); line(0.63, 0.25, 0.63, 0.85, 0.08);
        break;
      }
    case 11: line(0.5, 0.2, 0.5, 0.8, 0.11); line(0.2, 0.5, 0.8, 0.5, 0.11); break;
    case 12: line(0.2, 0.5, 0.8, 0.5, 0.11); break;
    case 13: /* car */
      {
        CGFloat v[] = {0.2, 0.47, 0.3, 0.24, 0.7, 0.24, 0.8, 0.47};
        [poly(4, v) fill];
        [rrect(0.1, 0.45, 0.8, 0.27, 0.08) fill];
        [rrect(0.16, 0.66, 0.16, 0.16, 0.05) fill];
        [rrect(0.68, 0.66, 0.16, 0.16, 0.05) fill];
        NSColor *bg = [NSColor colorWithCalibratedWhite:1 alpha:0.0];
        (void)bg;
        break;
      }
    case 14: /* walk */
      [oval(0.55, 0.15, 0.09, 0.09) fill];
      { CGFloat v[] = {0.52, 0.3, 0.45, 0.58}; strokeP(polyline(2, v), 0.13); }
      { CGFloat v[] = {0.45, 0.58, 0.32, 0.88}; strokeP(polyline(2, v), 0.1); }
      { CGFloat v[] = {0.45, 0.58, 0.58, 0.7, 0.62, 0.9}; strokeP(polyline(3, v), 0.1); }
      { CGFloat v[] = {0.3, 0.48, 0.38, 0.34, 0.52, 0.3, 0.6, 0.44, 0.72, 0.5}; strokeP(polyline(5, v), 0.08); }
      break;
    case 15: /* bike */
      strokeP(oval(0.24, 0.64, 0.17, 0.17), 0.07);
      strokeP(oval(0.76, 0.64, 0.17, 0.17), 0.07);
      { CGFloat v[] = {0.24, 0.64, 0.42, 0.36, 0.66, 0.36, 0.76, 0.64}; strokeP(polyline(4, v), 0.07); }
      { CGFloat v[] = {0.24, 0.64, 0.5, 0.64, 0.66, 0.36}; strokeP(polyline(3, v), 0.07); }
      { CGFloat v[] = {0.38, 0.27, 0.5, 0.64}; strokeP(polyline(2, v), 0.07); }
      line(0.32, 0.26, 0.45, 0.26, 0.07); line(0.62, 0.24, 0.66, 0.36, 0.07);
      break;
    case 16: case 103: /* bus, tram */
      [rrect(0.2, 0.1, 0.6, 0.7, 0.12) fill];
      [[NSColor whiteColor] set];
      [rrect(0.28, 0.2, 0.44, 0.27, 0.04) fill];
      [oval(0.33, 0.63, 0.05, 0.05) fill]; [oval(0.67, 0.63, 0.05, 0.05) fill];
      [c set];
      [rrect(0.24, 0.76, 0.12, 0.14, 0.03) fill]; [rrect(0.64, 0.76, 0.12, 0.14, 0.03) fill];
      break;
    case 17: /* share */
      { CGFloat v[] = {0.35, 0.4, 0.22, 0.4, 0.22, 0.9, 0.78, 0.9, 0.78, 0.4, 0.65, 0.4}; strokeP(polyline(6, v), 0.08); }
      line(0.5, 0.1, 0.5, 0.6, 0.08); arrowHead(0.5, 0.1, 0, 0.14, 0.08);
      break;
    case 18: /* phone */
      {
        NSBezierPath *p = path();
        [p moveToPoint:PT(0.28, 0.12)];
        [p lineToPoint:PT(0.4, 0.3)];
        [p lineToPoint:PT(0.32, 0.42)];
        [p curveToPoint:PT(0.58, 0.68) controlPoint1:PT(0.38, 0.54) controlPoint2:PT(0.46, 0.62)];
        [p lineToPoint:PT(0.7, 0.6)];
        [p lineToPoint:PT(0.88, 0.72)];
        [p lineToPoint:PT(0.78, 0.88)];
        [p curveToPoint:PT(0.12, 0.22) controlPoint1:PT(0.45, 0.88) controlPoint2:PT(0.12, 0.55)];
        [p closePath];
        [p fill];
        break;
      }
    case 19: /* globe */
      strokeP(oval(0.5, 0.5, 0.38, 0.38), 0.07);
      strokeP(oval(0.5, 0.5, 0.16, 0.38), 0.07);
      line(0.12, 0.5, 0.88, 0.5, 0.07);
      line(0.2, 0.3, 0.8, 0.3, 0.05); line(0.2, 0.7, 0.8, 0.7, 0.05);
      break;
    case 20: /* clock */
      strokeP(oval(0.5, 0.5, 0.38, 0.38), 0.08);
      { CGFloat v[] = {0.5, 0.25, 0.5, 0.5, 0.68, 0.6}; strokeP(polyline(3, v), 0.08); }
      break;
    case 21: /* info */
      strokeP(oval(0.5, 0.5, 0.38, 0.38), 0.08);
      line(0.5, 0.45, 0.5, 0.72, 0.1); [oval(0.5, 0.3, 0.06, 0.06) fill];
      break;
    case 22: case 99: /* directions / arrow-turn */
      {
        NSBezierPath *p = path();
        [p moveToPoint:PT(0.32, 0.85)];
        [p lineToPoint:PT(0.32, 0.5)];
        [p curveToPoint:PT(0.45, 0.37) controlPoint1:PT(0.32, 0.42) controlPoint2:PT(0.37, 0.37)];
        [p lineToPoint:PT(0.78, 0.37)];
        strokeP(p, 0.12);
        arrowHead(0.8, 0.37, 90, 0.17, 0.12);
        break;
      }
    case 23: /* house */
      { CGFloat v[] = {0.5, 0.12, 0.9, 0.48, 0.78, 0.48, 0.78, 0.88, 0.22, 0.88, 0.22, 0.48, 0.1, 0.48}; [poly(7, v) fill]; }
      [[NSColor colorWithCalibratedWhite:1 alpha:0.9] set];
      [rrect(0.42, 0.6, 0.16, 0.28, 0.02) fill];
      break;
    case 24: /* briefcase */
      [rrect(0.12, 0.3, 0.76, 0.55, 0.08) fill];
      strokeP(rrect(0.36, 0.15, 0.28, 0.2, 0.05), 0.07);
      break;
    case 25: /* cutlery */
      line(0.33, 0.12, 0.33, 0.88, 0.09);
      line(0.22, 0.12, 0.22, 0.36, 0.06); line(0.44, 0.12, 0.44, 0.36, 0.06);
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.22, 0.36)];
        [p curveToPoint:PT(0.44, 0.36) controlPoint1:PT(0.22, 0.46) controlPoint2:PT(0.44, 0.46)];
        strokeP(p, 0.06); }
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.68, 0.88)]; [p lineToPoint:PT(0.68, 0.12)];
        [p curveToPoint:PT(0.68, 0.55) controlPoint1:PT(0.86, 0.22) controlPoint2:PT(0.86, 0.5)];
        [p closePath]; [p setLineWidth:W(0.06)]; [p fill]; strokeP(p, 0.06);
        line(0.68, 0.5, 0.68, 0.88, 0.09); }
      break;
    case 26: /* cup */
      { CGFloat v[] = {0.15, 0.3, 0.72, 0.3, 0.68, 0.78, 0.19, 0.78}; [poly(4, v) fill]; }
      strokeP(oval(0.74, 0.47, 0.1, 0.1), 0.07);
      line(0.12, 0.86, 0.78, 0.86, 0.06);
      line(0.36, 0.1, 0.36, 0.2, 0.05); line(0.5, 0.1, 0.5, 0.2, 0.05);
      break;
    case 27: /* wineglass */
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.25, 0.12)]; [p lineToPoint:PT(0.75, 0.12)];
        [p curveToPoint:PT(0.5, 0.55) controlPoint1:PT(0.78, 0.45) controlPoint2:PT(0.6, 0.55)];
        [p curveToPoint:PT(0.25, 0.12) controlPoint1:PT(0.4, 0.55) controlPoint2:PT(0.22, 0.45)];
        [p fill]; }
      line(0.5, 0.55, 0.5, 0.86, 0.07); line(0.32, 0.88, 0.68, 0.88, 0.07);
      break;
    case 28: /* cart */
      { CGFloat v[] = {0.08, 0.18, 0.22, 0.18, 0.32, 0.65, 0.8, 0.65}; strokeP(polyline(4, v), 0.07); }
      { CGFloat v[] = {0.25, 0.3, 0.9, 0.3, 0.82, 0.55, 0.3, 0.55}; [poly(4, v) fill]; }
      [oval(0.37, 0.8, 0.07, 0.07) fill]; [oval(0.75, 0.8, 0.07, 0.07) fill];
      break;
    case 29: /* fuel */
      [rrect(0.15, 0.12, 0.45, 0.76, 0.06) fill];
      [[NSColor colorWithCalibratedWhite:1 alpha:0.9] set];
      [rrect(0.23, 0.2, 0.29, 0.2, 0.03) fill];
      [c set];
      { CGFloat v[] = {0.6, 0.45, 0.75, 0.45, 0.75, 0.75, 0.84, 0.75, 0.84, 0.3, 0.72, 0.18}; strokeP(polyline(6, v), 0.06); }
      break;
    case 30: textGlyph(@"P", 0.8, c); break;
    case 31: /* bed */
      line(0.12, 0.25, 0.12, 0.85, 0.08); line(0.12, 0.7, 0.88, 0.7, 0.08); line(0.88, 0.55, 0.88, 0.85, 0.08);
      [oval(0.28, 0.48, 0.09, 0.08) fill];
      [rrect(0.4, 0.42, 0.48, 0.2, 0.06) fill];
      break;
    case 32: /* cross */
      [rrect(0.38, 0.12, 0.24, 0.76, 0.03) fill]; [rrect(0.12, 0.38, 0.76, 0.24, 0.03) fill];
      break;
    case 33: /* pill */
      {
        NSAffineTransform *t = [NSAffineTransform transform];
        [t translateXBy:X(0.5) yBy:Y(0.5)]; [t rotateByDegrees:45]; [t translateXBy:-X(0.5) yBy:-Y(0.5)];
        [t concat];
        strokeP(rrect(0.32, 0.1, 0.36, 0.8, 0.18), 0.08);
        [rrect(0.32, 0.5, 0.36, 0.4, 0.18) fill];
        break;
      }
    case 34: /* banknote */
      strokeP(rrect(0.08, 0.25, 0.84, 0.5, 0.06), 0.07);
      textGlyph(@"$", 0.45, c);
      break;
    case 35: { CGFloat v[] = {0.58, 0.06, 0.2, 0.56, 0.48, 0.56, 0.42, 0.94, 0.8, 0.42, 0.52, 0.42}; [poly(6, v) fill]; break; }
    case 36: /* camera */
      [rrect(0.08, 0.3, 0.84, 0.55, 0.1) fill];
      { CGFloat v[] = {0.32, 0.3, 0.38, 0.18, 0.62, 0.18, 0.68, 0.3}; [poly(4, v) fill]; }
      [[NSColor whiteColor] set]; strokeP(oval(0.5, 0.57, 0.15, 0.15), 0.07);
      break;
    case 37: /* tree */
      [oval(0.5, 0.38, 0.3, 0.28) fill]; [oval(0.34, 0.5, 0.18, 0.16) fill]; [oval(0.66, 0.5, 0.18, 0.16) fill];
      line(0.5, 0.5, 0.5, 0.9, 0.1);
      break;
    case 38: /* building */
      [rrect(0.22, 0.1, 0.56, 0.8, 0.04) fill];
      {
        int i, j;
        [[NSColor colorWithCalibratedWhite:1 alpha:0.85] set];
        for (i = 0; i < 3; i++) for (j = 0; j < 2; j++)
          [rrect(0.32 + j * 0.22, 0.2 + i * 0.2, 0.14, 0.12, 0.02) fill];
      }
      break;
    case 39: /* train */
      [rrect(0.22, 0.08, 0.56, 0.68, 0.16) fill];
      [[NSColor whiteColor] set];
      [rrect(0.3, 0.18, 0.4, 0.22, 0.04) fill];
      [oval(0.36, 0.58, 0.05, 0.05) fill]; [oval(0.64, 0.58, 0.05, 0.05) fill];
      [c set];
      line(0.32, 0.8, 0.22, 0.92, 0.07); line(0.68, 0.8, 0.78, 0.92, 0.07);
      break;
    case 40: /* airplane */
      {
        CGFloat v[] = {0.5, 0.06, 0.56, 0.12, 0.56, 0.4, 0.92, 0.6, 0.92, 0.68, 0.56, 0.58, 0.56, 0.8, 0.68, 0.9,
                       0.68, 0.95, 0.5, 0.9, 0.32, 0.95, 0.32, 0.9, 0.44, 0.8, 0.44, 0.58, 0.08, 0.68, 0.08, 0.6,
                       0.44, 0.4, 0.44, 0.12};
        [poly(18, v) fill];
        break;
      }
    case 41: /* graduationcap */
      { CGFloat v[] = {0.5, 0.18, 0.95, 0.4, 0.5, 0.62, 0.05, 0.4}; [poly(4, v) fill]; }
      { CGFloat v[] = {0.25, 0.5, 0.25, 0.72, 0.5, 0.84, 0.75, 0.72, 0.75, 0.5}; [poly(5, v) fill]; }
      line(0.88, 0.44, 0.88, 0.72, 0.05);
      break;
    case 42: /* book */
      { CGFloat v[] = {0.5, 0.25, 0.1, 0.15, 0.1, 0.8, 0.5, 0.9}; [poly(4, v) fill]; }
      { CGFloat v[] = {0.53, 0.25, 0.9, 0.15, 0.9, 0.8, 0.53, 0.9}; [poly(4, v) fill]; }
      break;
    case 43: /* trash */
      line(0.15, 0.25, 0.85, 0.25, 0.08); strokeP(rrect(0.38, 0.1, 0.24, 0.15, 0.04), 0.07);
      { CGFloat v[] = {0.23, 0.3, 0.77, 0.3, 0.72, 0.9, 0.28, 0.9}; [poly(4, v) fill]; }
      break;
    case 44: /* swap */
      line(0.32, 0.15, 0.32, 0.85, 0.08); arrowHead(0.32, 0.15, 0, 0.14, 0.08);
      line(0.68, 0.15, 0.68, 0.85, 0.08); arrowHead(0.68, 0.85, 180, 0.14, 0.08);
      break;
    case 45: /* pencil */
      { CGFloat v[] = {0.7, 0.12, 0.88, 0.3, 0.35, 0.83, 0.12, 0.88, 0.17, 0.65}; [poly(5, v) fill]; }
      break;
    case 46: /* flag */
      line(0.22, 0.1, 0.22, 0.92, 0.08);
      { CGFloat v[] = {0.22, 0.12, 0.82, 0.12, 0.7, 0.32, 0.82, 0.52, 0.22, 0.52}; [poly(5, v) fill]; }
      break;
    case 47: [oval(0.5, 0.5, 0.25, 0.25) fill]; break;
    case 48: /* binoculars */
      [oval(0.27, 0.65, 0.18, 0.18) fill]; [oval(0.73, 0.65, 0.18, 0.18) fill];
      [rrect(0.13, 0.2, 0.25, 0.45, 0.08) fill]; [rrect(0.62, 0.2, 0.25, 0.45, 0.08) fill];
      [rrect(0.36, 0.38, 0.28, 0.16, 0.03) fill];
      break;
    case 49: /* copy */
      strokeP(rrect(0.3, 0.3, 0.55, 0.58, 0.08), 0.07);
      { CGFloat v[] = {0.2, 0.7, 0.15, 0.7, 0.15, 0.12, 0.65, 0.12, 0.65, 0.2}; strokeP(polyline(5, v), 0.07); }
      break;
    case 50: [oval(0.2, 0.5, 0.08, 0.08) fill]; [oval(0.5, 0.5, 0.08, 0.08) fill]; [oval(0.8, 0.5, 0.08, 0.08) fill]; break;
    case 51: /* sun */
      {
        int i;
        [oval(0.5, 0.5, 0.2, 0.2) fill];
        for (i = 0; i < 8; i++)
          {
            double a = i * M_PI / 4;
            line(0.5 + cos(a) * 0.3, 0.5 + sin(a) * 0.3, 0.5 + cos(a) * 0.42, 0.5 + sin(a) * 0.42, 0.07);
          }
        break;
      }
    case 52: case 53: case 54: case 56: case 57: case 95: /* cloud family */
      {
        CGFloat dy = (g == 52 || g == 95) ? 0.08 : -0.04;
        if (g == 95)
          { /* cloud-sun */
            int i; NSColor *sun = MPHex(0xE3B637); [sun set];
            [oval(0.36, 0.3, 0.14, 0.14) fill];
            for (i = 0; i < 6; i++) { double a = M_PI + i * M_PI / 5; (void)a; }
            [c set];
          }
        [oval(0.38, 0.5 + dy, 0.18, 0.17) fill];
        [oval(0.6, 0.44 + dy, 0.22, 0.22) fill];
        [rrect(0.14, 0.5 + dy, 0.72, 0.2, 0.1) fill];
        if (g == 53) { line(0.32, 0.78, 0.27, 0.9, 0.06); line(0.5, 0.78, 0.45, 0.9, 0.06); line(0.68, 0.78, 0.63, 0.9, 0.06); }
        if (g == 54) { [oval(0.3, 0.84, 0.04, 0.04) fill]; [oval(0.5, 0.88, 0.04, 0.04) fill]; [oval(0.7, 0.84, 0.04, 0.04) fill]; }
        if (g == 56) { line(0.2, 0.8, 0.8, 0.8, 0.05); line(0.28, 0.9, 0.72, 0.9, 0.05); }
        if (g == 57) { CGFloat v[] = {0.55, 0.7, 0.4, 0.84, 0.54, 0.84, 0.45, 0.97}; strokeP(polyline(4, v), 0.06); }
        break;
      }
    case 55: /* moon */
      {
        NSBezierPath *p = oval(0.5, 0.5, 0.34, 0.34);
        [p appendBezierPath:oval(0.66, 0.38, 0.28, 0.28)];
        [p setWindingRule:NSEvenOddWindingRule];
        [NSGraphicsContext saveGraphicsState];
        [oval(0.5, 0.5, 0.34, 0.34) addClip];
        [p fill];
        [NSGraphicsContext restoreGraphicsState];
        break;
      }
    case 58: /* leaf */
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.18, 0.85)];
        [p curveToPoint:PT(0.85, 0.15) controlPoint1:PT(0.1, 0.3) controlPoint2:PT(0.5, 0.15)];
        [p curveToPoint:PT(0.18, 0.85) controlPoint1:PT(0.85, 0.55) controlPoint2:PT(0.6, 0.9)];
        [p fill]; }
      break;
    case 59: /* ticket */
      {
        NSBezierPath *p = rrect(0.1, 0.25, 0.8, 0.5, 0.06);
        [p appendBezierPath:oval(0.1, 0.5, 0.08, 0.08)];
        [p appendBezierPath:oval(0.9, 0.5, 0.08, 0.08)];
        [p setWindingRule:NSEvenOddWindingRule];
        [p fill];
        break;
      }
    case 60: /* dumbbell */
      line(0.25, 0.5, 0.75, 0.5, 0.09);
      [rrect(0.12, 0.28, 0.14, 0.44, 0.04) fill]; [rrect(0.74, 0.28, 0.14, 0.44, 0.04) fill];
      break;
    case 61: /* scissors */
      strokeP(oval(0.3, 0.75, 0.12, 0.12), 0.07); strokeP(oval(0.7, 0.75, 0.12, 0.12), 0.07);
      line(0.37, 0.65, 0.68, 0.12, 0.07); line(0.63, 0.65, 0.32, 0.12, 0.07);
      break;
    case 62: /* wrench */
      line(0.25, 0.8, 0.6, 0.42, 0.14);
      strokeP(oval(0.66, 0.34, 0.15, 0.15), 0.1);
      break;
    case 63: /* bag */
      [rrect(0.18, 0.35, 0.64, 0.55, 0.08) fill];
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.36, 0.42)];
        [p curveToPoint:PT(0.64, 0.42) controlPoint1:PT(0.36, 0.05) controlPoint2:PT(0.64, 0.05)];
        strokeP(p, 0.07); }
      break;
    case 64: /* museum */
      { CGFloat v[] = {0.5, 0.1, 0.92, 0.32, 0.08, 0.32}; [poly(3, v) fill]; }
      { int i; for (i = 0; i < 4; i++) [rrect(0.17 + i * 0.19, 0.38, 0.09, 0.4, 0.01) fill]; }
      [rrect(0.08, 0.8, 0.84, 0.1, 0.01) fill];
      break;
    case 65: /* church */
      line(0.5, 0.05, 0.5, 0.35, 0.07); line(0.38, 0.17, 0.62, 0.17, 0.07);
      { CGFloat v[] = {0.5, 0.32, 0.8, 0.55, 0.8, 0.92, 0.2, 0.92, 0.2, 0.55}; [poly(5, v) fill]; }
      break;
    case 66: /* envelope */
      [rrect(0.1, 0.22, 0.8, 0.56, 0.06) fill];
      [[NSColor whiteColor] set];
      { CGFloat v[] = {0.14, 0.28, 0.5, 0.55, 0.86, 0.28}; strokeP(polyline(3, v), 0.06); }
      break;
    case 67: /* shield */
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.5, 0.08)]; [p lineToPoint:PT(0.85, 0.2)];
        [p curveToPoint:PT(0.5, 0.92) controlPoint1:PT(0.85, 0.6) controlPoint2:PT(0.7, 0.8)];
        [p curveToPoint:PT(0.15, 0.2) controlPoint1:PT(0.3, 0.8) controlPoint2:PT(0.15, 0.6)];
        [p closePath]; [p fill]; }
      break;
    case 68: { CGFloat v[] = {0.05, 0.85, 0.38, 0.22, 0.52, 0.45, 0.65, 0.32, 0.95, 0.85}; [poly(5, v) fill]; break; }
    case 69: /* drop */
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.5, 0.08)];
        [p curveToPoint:PT(0.5, 0.9) controlPoint1:PT(0.95, 0.6) controlPoint2:PT(0.8, 0.9)];
        [p curveToPoint:PT(0.5, 0.08) controlPoint1:PT(0.2, 0.9) controlPoint2:PT(0.05, 0.6)];
        [p fill]; }
      break;
    case 70: /* ship */
      { CGFloat v[] = {0.08, 0.55, 0.92, 0.55, 0.78, 0.8, 0.22, 0.8}; [poly(4, v) fill]; }
      [rrect(0.3, 0.3, 0.4, 0.22, 0.04) fill]; line(0.5, 0.12, 0.5, 0.3, 0.07);
      break;
    case 71: /* music */
      [oval(0.3, 0.75, 0.13, 0.1) fill]; [oval(0.72, 0.67, 0.13, 0.1) fill];
      line(0.42, 0.75, 0.42, 0.2, 0.07); line(0.84, 0.67, 0.84, 0.12, 0.07);
      { CGFloat v[] = {0.42, 0.2, 0.84, 0.12, 0.84, 0.25, 0.42, 0.33}; [poly(4, v) fill]; }
      break;
    case 72: turnArrow(-90, NO); break;
    case 73: turnArrow(90, NO); break;
    case 74: turnArrow(-45, NO); break;
    case 75: turnArrow(45, NO); break;
    case 76: turnArrow(-135, NO); break;
    case 77: turnArrow(135, NO); break;
    case 78: turnArrow(0, YES); break;
    case 79: line(0.5, 0.9, 0.5, 0.15, 0.11); arrowHead(0.5, 0.13, 0, 0.15, 0.11); break;
    case 80: /* merge */
      line(0.5, 0.5, 0.5, 0.12, 0.11); arrowHead(0.5, 0.12, 0, 0.15, 0.11);
      { CGFloat v[] = {0.25, 0.9, 0.25, 0.75, 0.5, 0.5}; strokeP(polyline(3, v), 0.1); }
      { CGFloat v[] = {0.75, 0.9, 0.75, 0.75, 0.5, 0.5}; strokeP(polyline(3, v), 0.1); }
      break;
    case 81: /* roundabout */
      strokeP(oval(0.5, 0.48, 0.2, 0.2), 0.1);
      line(0.5, 0.68, 0.5, 0.92, 0.11);
      line(0.66, 0.36, 0.84, 0.18, 0.11); arrowHead(0.86, 0.16, 45, 0.13, 0.1);
      break;
    case 82: [oval(0.5, 0.5, 0.3, 0.3) fill]; [[NSColor whiteColor] set]; [oval(0.5, 0.5, 0.12, 0.12) fill]; break;
    case 83: /* arrive: flag */
      line(0.25, 0.1, 0.25, 0.92, 0.09);
      {
        int i, j;
        for (i = 0; i < 2; i++) for (j = 0; j < 4; j++)
          if ((i + j) % 2 == 0) [rrect(0.25 + j * 0.15, 0.12 + i * 0.2, 0.15, 0.2, 0) fill];
        strokeP(rrect(0.25, 0.12, 0.6, 0.4, 0), 0.04);
      }
      break;
    case 84: /* compass */
      { CGFloat v[] = {0.5, 0.08, 0.62, 0.5, 0.38, 0.5}; [MPHex(0xD4473C) set]; [poly(3, v) fill]; }
      { CGFloat v[] = {0.5, 0.92, 0.62, 0.5, 0.38, 0.5}; [c set]; [poly(3, v) fill]; }
      break;
    case 85: /* list */
      { int i; for (i = 0; i < 3; i++) { [oval(0.18, 0.25 + i * 0.25, 0.06, 0.06) fill]; line(0.34, 0.25 + i * 0.25, 0.85, 0.25 + i * 0.25, 0.08); } }
      break;
    case 86: /* hand */
      [rrect(0.25, 0.4, 0.55, 0.5, 0.18) fill];
      { int i; for (i = 0; i < 4; i++) [rrect(0.25 + i * 0.14, 0.12 + (i == 0 || i == 3 ? 0.08 : 0), 0.12, 0.45, 0.06) fill]; }
      break;
    case 87: /* layers (guides) */
      strokeP(rrect(0.18, 0.12, 0.64, 0.5, 0.08), 0.06);
      [rrect(0.1, 0.32, 0.8, 0.56, 0.1) fill];
      break;
    case 88: /* lock */
      [rrect(0.2, 0.45, 0.6, 0.45, 0.08) fill];
      strokeP(rrect(0.32, 0.12, 0.36, 0.5, 0.18), 0.08);
      break;
    case 89: /* person */
      [oval(0.5, 0.3, 0.17, 0.17) fill];
      { NSBezierPath *p = path(); [p moveToPoint:PT(0.15, 0.9)];
        [p curveToPoint:PT(0.85, 0.9) controlPoint1:PT(0.15, 0.5) controlPoint2:PT(0.85, 0.5)];
        [p closePath]; [p fill]; }
      break;
    case 90: /* paw */
      [oval(0.5, 0.65, 0.2, 0.17) fill];
      [oval(0.22, 0.42, 0.08, 0.1) fill]; [oval(0.4, 0.26, 0.08, 0.1) fill];
      [oval(0.6, 0.26, 0.08, 0.1) fill]; [oval(0.78, 0.42, 0.08, 0.1) fill];
      break;
    case 96: /* poi */
      strokeP(oval(0.5, 0.5, 0.38, 0.38), 0.07);
      [oval(0.5, 0.42, 0.12, 0.12) fill]; line(0.5, 0.5, 0.5, 0.72, 0.07);
      break;
    case 97: { CGFloat v[] = {0.2, 0.52, 0.42, 0.74, 0.82, 0.28}; strokeP(polyline(3, v), 0.12); break; }
    case 98: line(0.25, 0.75, 0.75, 0.25, 0.1); { CGFloat v[] = {0.38, 0.25, 0.75, 0.25, 0.75, 0.62}; strokeP(polyline(3, v), 0.1); } break;
    case 100: /* toilet */
      [oval(0.3, 0.2, 0.09, 0.09) fill]; [rrect(0.2, 0.34, 0.2, 0.56, 0.06) fill];
      [oval(0.7, 0.2, 0.09, 0.09) fill];
      { CGFloat v[] = {0.7, 0.32, 0.86, 0.7, 0.54, 0.7}; [poly(3, v) fill]; }
      line(0.64, 0.7, 0.64, 0.9, 0.06); line(0.76, 0.7, 0.76, 0.9, 0.06);
      break;
    case 101: /* basket */
      { CGFloat v[] = {0.08, 0.4, 0.92, 0.4, 0.8, 0.88, 0.2, 0.88}; [poly(4, v) fill]; }
      line(0.3, 0.4, 0.45, 0.12, 0.07); line(0.7, 0.4, 0.55, 0.12, 0.07);
      break;
    case 102: /* tshirt */
      { CGFloat v[] = {0.35, 0.12, 0.65, 0.12, 0.92, 0.3, 0.82, 0.48, 0.72, 0.42, 0.72, 0.9, 0.28, 0.9, 0.28, 0.42, 0.18, 0.48, 0.08, 0.3}; [poly(10, v) fill]; }
      break;
    case 104: /* gift */
      [rrect(0.14, 0.42, 0.72, 0.48, 0.05) fill]; [rrect(0.08, 0.28, 0.84, 0.16, 0.04) fill];
      [[NSColor whiteColor] set]; line(0.5, 0.28, 0.5, 0.9, 0.06);
      [c set];
      strokeP(oval(0.38, 0.18, 0.1, 0.07), 0.05); strokeP(oval(0.62, 0.18, 0.1, 0.07), 0.05);
      break;
    case 105: /* medkit */
      [rrect(0.1, 0.28, 0.8, 0.6, 0.08) fill]; strokeP(rrect(0.36, 0.14, 0.28, 0.18, 0.05), 0.06);
      [[NSColor whiteColor] set];
      [rrect(0.45, 0.42, 0.1, 0.34, 0.01) fill]; [rrect(0.33, 0.54, 0.34, 0.1, 0.01) fill];
      break;
    case 106: textGlyph(@"P", 0.6, c); break;
    case 107: /* charger */
      [rrect(0.2, 0.12, 0.42, 0.78, 0.06) fill];
      [[NSColor whiteColor] set];
      { CGFloat v[] = {0.45, 0.22, 0.3, 0.5, 0.42, 0.5, 0.36, 0.75, 0.52, 0.44, 0.4, 0.44}; [poly(6, v) fill]; }
      [c set];
      { CGFloat v[] = {0.62, 0.4, 0.78, 0.4, 0.78, 0.75, 0.86, 0.75, 0.86, 0.3}; strokeP(polyline(5, v), 0.05); }
      break;
    case 108: /* scope (viewpoint) */
      strokeP(oval(0.5, 0.5, 0.32, 0.32), 0.07); [oval(0.5, 0.5, 0.08, 0.08) fill];
      line(0.5, 0.06, 0.5, 0.22, 0.07); line(0.5, 0.78, 0.5, 0.94, 0.07);
      line(0.06, 0.5, 0.22, 0.5, 0.07); line(0.78, 0.5, 0.94, 0.5, 0.07);
      break;
    default:
      [oval(0.5, 0.5, 0.18, 0.18) fill];
      break;
    }
  [NSGraphicsContext restoreGraphicsState];
  R = saved;
}

+ (void)drawBadge:(NSString *)glyph inRect:(NSRect)r color:(NSColor *)bg
{
  [bg set];
  [[NSBezierPath bezierPathWithOvalInRect:r] fill];
  CGFloat in = r.size.width * 0.22;
  [self draw:glyph inRect:NSInsetRect(r, in, in) color:[NSColor whiteColor]];
}

+ (NSImage *)appIconOfSize:(CGFloat)s
{
  NSImage *img = [[[NSImage alloc] initWithSize:NSMakeSize(s, s)] autorelease];
  [img lockFocus];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy:0 yBy:s]; [t scaleXBy:1 yBy:-1]; [t concat];
  NSRect r = NSMakeRect(s * 0.06, s * 0.06, s * 0.88, s * 0.88);
  NSBezierPath *clip = MPRoundPath(r, s * 0.2);
  MPDrawSoftShadow(r, s * 0.2, 0.08);
  [NSGraphicsContext saveGraphicsState];
  [clip addClip];

  /* slate tile with a three-panel folded paper map */
  [MPHex(0x36414D) set]; NSRectFill(r);
  {
    CGFloat x0 = s * 0.17, w = s * 0.22, top = s * 0.2, bot = s * 0.8, dy = s * 0.05;
    unsigned panel[3] = { 0xE4E1D9, 0xD0CCC2, 0xE4E1D9 };
    int i;
    for (i = 0; i < 3; i++)
      {
        CGFloat xa = x0 + i * w, xb = xa + w, ya = (i % 2) ? dy : 0, yb = (i % 2) ? 0 : dy;
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p moveToPoint:NSMakePoint(xa, top + ya)]; [p lineToPoint:NSMakePoint(xb, top + yb)];
        [p lineToPoint:NSMakePoint(xb, bot + yb)]; [p lineToPoint:NSMakePoint(xa, bot + ya)];
        [p closePath]; [MPHex(panel[i]) set]; [p fill];
      }
    /* lake on the left panel, wood on the right */
    [MPHex(0xA3C2D6) set];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(s * 0.2, s * 0.55, s * 0.15, s * 0.17)] fill];
    [MPHex(0xAFC6A0) set];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(s * 0.64, s * 0.26, s * 0.14, s * 0.15)] fill];
    /* dashed cobalt route across the folds */
    NSBezierPath *rt = [NSBezierPath bezierPath];
    [rt moveToPoint:NSMakePoint(s * 0.22, s * 0.36)];
    [rt curveToPoint:NSMakePoint(s * 0.76, s * 0.7) controlPoint1:NSMakePoint(s * 0.5, s * 0.3)
       controlPoint2:NSMakePoint(s * 0.45, s * 0.72)];
    CGFloat dash[2] = { s * 0.06, s * 0.04 };
    [rt setLineDash:dash count:2 phase:0];
    [rt setLineCapStyle:NSRoundLineCapStyle];
    [rt setLineWidth:s * 0.035]; [MPHex(0x3366CC) set]; [rt stroke];
  }
  [NSGraphicsContext restoreGraphicsState];
  MPStrokeRound(r, s * 0.2, [NSColor colorWithCalibratedWhite:0 alpha:0.12], MAX(1, s / 128));
  /* pin */
  NSRect pr = NSMakeRect(s * 0.64, s * 0.37, s * 0.24, s * 0.34);
  [self draw:@"pin" inRect:NSOffsetRect(pr, 0, s * 0.012) color:[NSColor colorWithCalibratedWhite:0 alpha:0.18]];
  [self draw:@"pin" inRect:pr color:MPHex(0xD4473C)];
  [img unlockFocus];
  return img;
}
@end

void MPDrawGlyphForImage(NSString *g, NSRect r, NSColor *c)
{
  [MPGlyphs draw:g inRect:NSInsetRect(r, r.size.width * 0.08, r.size.height * 0.08) color:c];
}
