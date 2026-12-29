/* PTImage.m - layers, compositing and whole-image geometry */
#import "PTImage.h"

PTPixel PTBlendOver(PTPixel dst, PTPixel src, int op)
{
  int sa = PTA(src) * op / 255;
  int da, oa, k;
  if (sa <= 0)
    return dst;
  if (sa >= 255)
    return src | 0xff000000u;
  da = PTA(dst);
  k = da * (255 - sa) / 255;   /* remaining weight of dst */
  oa = sa + k;
  if (oa <= 0)
    return 0;
  return PTMakePixel((PTR(src) * sa + PTR(dst) * k) / oa,
                     (PTG(src) * sa + PTG(dst) * k) / oa,
                     (PTB(src) * sa + PTB(dst) * k) / oa, oa);
}

PTPixel PTErase(PTPixel dst, int op)
{
  int a = PTA(dst) * (255 - op) / 255;
  if (a <= 0)
    return 0;
  return (dst & 0x00ffffffu) | ((PTPixel)a << 24);
}

int PTColorDistance(PTPixel a, PTPixel b)
{
  int dr = PTR(a) - PTR(b), dg = PTG(a) - PTG(b);
  int db = PTB(a) - PTB(b), dA = PTA(a) - PTA(b);
  return dr * dr + dg * dg + db * db + dA * dA;
}

NSString *PTHexForPixel(PTPixel p)
{
  return [NSString stringWithFormat: @"#%02X%02X%02X%02X",
                   PTR(p), PTG(p), PTB(p), PTA(p)];
}

NSString *PTBlendModeName(int mode)
{
  static NSString *names[] = { @"Normal", @"Multiply", @"Screen", @"Add",
    @"Darken", @"Lighten", @"Difference", @"Overlay" };
  if (mode < 0 || mode >= PTBlendCount)
    return @"Normal";
  return names[mode];
}

PTRect PTIntersectRect(PTRect a, PTRect b)
{
  int x0 = MAX(a.x, b.x), y0 = MAX(a.y, b.y);
  int x1 = MIN(a.x + a.w, b.x + b.w), y1 = MIN(a.y + a.h, b.y + b.h);
  if (x1 <= x0 || y1 <= y0)
    return PTMakeRect(0, 0, 0, 0);
  return PTMakeRect(x0, y0, x1 - x0, y1 - y0);
}

PTRect PTUnionRect(PTRect a, PTRect b)
{
  int x0, y0, x1, y1;
  if (PTRectIsEmpty(a)) return b;
  if (PTRectIsEmpty(b)) return a;
  x0 = MIN(a.x, b.x); y0 = MIN(a.y, b.y);
  x1 = MAX(a.x + a.w, b.x + b.w); y1 = MAX(a.y + a.h, b.y + b.h);
  return PTMakeRect(x0, y0, x1 - x0, y1 - y0);
}

PTRect PTRectFromPoints(int x0, int y0, int x1, int y1)
{
  return PTMakeRect(MIN(x0, x1), MIN(y0, y1),
                    abs(x1 - x0) + 1, abs(y1 - y0) + 1);
}

/* ------------------------------------------------------------------ */

@implementation PTLayer

- (id) initWithWidth: (int)w height: (int)h
{
  return [self initWithWidth: w height: h pixels: NULL];
}

- (id) initWithWidth: (int)w height: (int)h pixels: (const PTPixel *)px
{
  if ((self = [super init]))
    {
      width = MAX(w, 1);
      height = MAX(h, 1);
      data = [[NSMutableData alloc]
               initWithLength: (NSUInteger)width * height * 4];
      if (px)
        memcpy([data mutableBytes], px, (size_t)width * height * 4);
      name = [@"Layer" copy];
      visible = YES;
      opacity = 255;
      mode = PTBlendNormal;
    }
  return self;
}

- (void) dealloc
{
  [name release];
  [data release];
  [super dealloc];
}

- (id) copyWithZone: (NSZone *)z
{
  PTLayer *l = [[PTLayer allocWithZone: z] initWithWidth: width
                                                  height: height
                                                  pixels: [self pixels]];
  [l setName: name];
  [l setVisible: visible];
  [l setOpacity: opacity];
  [l setMode: mode];
  return l;
}

- (int) width { return width; }
- (int) height { return height; }
- (PTPixel *) pixels { return (PTPixel *)[data mutableBytes]; }
- (NSMutableData *) data { return data; }

- (void) setData: (NSData *)d width: (int)w height: (int)h
{
  NSMutableData *n = [d mutableCopy];
  [data release];
  data = n;
  width = w;
  height = h;
}

- (NSString *) name { return name; }
- (void) setName: (NSString *)n { ASSIGNCOPY(name, n); }
- (BOOL) visible { return visible; }
- (void) setVisible: (BOOL)v { visible = v; }
- (int) opacity { return opacity; }
- (void) setOpacity: (int)o { opacity = PTClamp255(o); }
- (int) mode { return mode; }
- (void) setMode: (int)m { mode = (m >= 0 && m < PTBlendCount) ? m : 0; }

- (void) fill: (PTPixel)p rect: (PTRect)r
{
  PTPixel *px = [self pixels];
  int x, y;
  r = PTIntersectRect(r, PTMakeRect(0, 0, width, height));
  for (y = r.y; y < r.y + r.h; y++)
    for (x = r.x; x < r.x + r.w; x++)
      px[y * width + x] = p;
}

- (PTLayer *) copyRect: (PTRect)r
{
  PTLayer *l;
  PTPixel *s = [self pixels], *d;
  int y;
  r = PTIntersectRect(r, PTMakeRect(0, 0, width, height));
  if (PTRectIsEmpty(r))
    return nil;
  l = [[PTLayer alloc] initWithWidth: r.w height: r.h];
  d = [l pixels];
  for (y = 0; y < r.h; y++)
    memcpy(d + y * r.w, s + (r.y + y) * width + r.x, (size_t)r.w * 4);
  return [l autorelease];
}

- (void) drawLayer: (PTLayer *)src atX: (int)ox y: (int)oy over: (BOOL)over
{
  PTPixel *d = [self pixels], *s = [src pixels];
  int sw = [src width], sh = [src height];
  PTRect r = PTIntersectRect(PTMakeRect(ox, oy, sw, sh),
                             PTMakeRect(0, 0, width, height));
  int x, y;
  for (y = r.y; y < r.y + r.h; y++)
    {
      PTPixel *sp = s + (y - oy) * sw + (r.x - ox);
      PTPixel *dp = d + y * width + r.x;
      if (!over)
        memcpy(dp, sp, (size_t)r.w * 4);
      else
        for (x = 0; x < r.w; x++)
          dp[x] = PTBlendOver(dp[x], sp[x], 255);
    }
}

@end

/* ------------------------------------------------------------------ */

static inline int blendChannel(int mode, int b, int s)
{
  switch (mode)
    {
    case PTBlendMultiply: return b * s / 255;
    case PTBlendScreen: return 255 - (255 - b) * (255 - s) / 255;
    case PTBlendAdd: return MIN(255, b + s);
    case PTBlendDarken: return MIN(b, s);
    case PTBlendLighten: return MAX(b, s);
    case PTBlendDifference: return abs(b - s);
    case PTBlendOverlay:
      return b < 128 ? 2 * b * s / 255
                     : 255 - 2 * (255 - b) * (255 - s) / 255;
    default: return s;
    }
}

/* composite src over dst with a layer opacity and blend mode
 * (W3C compositing: the blended colour is used where dst is opaque) */
static inline PTPixel compositePixel(PTPixel dst, PTPixel src, int op, int mode)
{
  int da, r, g, b;
  if (mode == PTBlendNormal || PTA(dst) == 0)
    return PTBlendOver(dst, src, op);
  if (PTA(src) == 0)
    return dst;
  da = PTA(dst);
  r = (PTR(src) * (255 - da) + blendChannel(mode, PTR(dst), PTR(src)) * da) / 255;
  g = (PTG(src) * (255 - da) + blendChannel(mode, PTG(dst), PTG(src)) * da) / 255;
  b = (PTB(src) * (255 - da) + blendChannel(mode, PTB(dst), PTB(src)) * da) / 255;
  return PTBlendOver(dst, PTMakePixel(r, g, b, PTA(src)), op);
}

@implementation PTImage

- (id) initWithWidth: (int)w height: (int)h background: (PTPixel)bg
{
  if ((self = [super init]))
    {
      PTLayer *l;
      width = MAX(w, 1);
      height = MAX(h, 1);
      layers = [NSMutableArray new];
      l = [[PTLayer alloc] initWithWidth: width height: height];
      [l setName: @"Background"];
      if (bg)
        [l fill: bg rect: [self bounds]];
      [layers addObject: l];
      [l release];
      active = 0;
    }
  return self;
}

- (void) dealloc
{
  [layers release];
  [super dealloc];
}

- (id) copyWithZone: (NSZone *)z
{
  PTImage *c = [[PTImage allocWithZone: z] init];
  NSEnumerator *e = [layers objectEnumerator];
  PTLayer *l;
  c->width = width;
  c->height = height;
  c->active = active;
  c->layers = [NSMutableArray new];
  while ((l = [e nextObject]))
    {
      PTLayer *lc = [l copy];
      [c->layers addObject: lc];
      [lc release];
    }
  return c;
}

- (int) width { return width; }
- (int) height { return height; }
- (NSMutableArray *) layers { return layers; }
- (int) layerCount { return (int)[layers count]; }
- (PTLayer *) layerAtIndex: (int)i { return [layers objectAtIndex: i]; }
- (PTLayer *) activeLayer { return [layers objectAtIndex: active]; }
- (int) activeIndex { return active; }

- (void) setActiveIndex: (int)i
{
  active = MAX(0, MIN(i, (int)[layers count] - 1));
}

- (PTRect) bounds { return PTMakeRect(0, 0, width, height); }

- (void) compositeRect: (PTRect)r into: (PTPixel *)dest
{
  int n = [layers count], i, x, y;
  r = PTIntersectRect(r, [self bounds]);
  for (y = r.y; y < r.y + r.h; y++)
    memset(dest + y * width + r.x, 0, (size_t)r.w * 4);
  for (i = 0; i < n; i++)
    {
      PTLayer *l = [layers objectAtIndex: i];
      PTPixel *s = [l pixels];
      int op = [l opacity], mode = [l mode];
      if (![l visible] || op == 0)
        continue;
      for (y = r.y; y < r.y + r.h; y++)
        {
          PTPixel *sp = s + y * width + r.x, *dp = dest + y * width + r.x;
          if (mode == PTBlendNormal && op == 255)
            {
              for (x = 0; x < r.w; x++)
                {
                  PTPixel p = sp[x];
                  if (PTA(p) == 255) dp[x] = p;
                  else if (PTA(p)) dp[x] = PTBlendOver(dp[x], p, 255);
                }
            }
          else
            for (x = 0; x < r.w; x++)
              dp[x] = compositePixel(dp[x], sp[x], op, mode);
        }
    }
}

- (PTLayer *) flattened
{
  PTLayer *l = [[PTLayer alloc] initWithWidth: width height: height];
  [self compositeRect: [self bounds] into: [l pixels]];
  [l setName: @"Background"];
  return [l autorelease];
}

- (PTLayer *) addLayerNamed: (NSString *)n above: (int)idx
{
  PTLayer *l = [[PTLayer alloc] initWithWidth: width height: height];
  int at = MAX(0, MIN(idx + 1, (int)[layers count]));
  [l setName: n];
  [layers insertObject: l atIndex: at];
  [l release];
  active = at;
  return l;
}

- (void) removeLayerAtIndex: (int)i
{
  if ([layers count] <= 1 || i < 0 || i >= (int)[layers count])
    return;
  [layers removeObjectAtIndex: i];
  if (active >= (int)[layers count])
    active = [layers count] - 1;
}

- (void) moveLayerFrom: (int)from to: (int)to
{
  PTLayer *l;
  int n = [layers count];
  if (from < 0 || from >= n || to < 0 || to >= n || from == to)
    return;
  l = [[layers objectAtIndex: from] retain];
  [layers removeObjectAtIndex: from];
  [layers insertObject: l atIndex: to];
  [l release];
  if (active == from)
    active = to;
}

- (BOOL) mergeDown: (int)i
{
  PTLayer *top, *bot;
  PTPixel *s, *d;
  int k, n = width * height;
  if (i <= 0 || i >= (int)[layers count])
    return NO;
  top = [layers objectAtIndex: i];
  bot = [layers objectAtIndex: i - 1];
  if ([top visible])
    {
      s = [top pixels];
      d = [bot pixels];
      for (k = 0; k < n; k++)
        d[k] = compositePixel(d[k], s[k], [top opacity], [top mode]);
    }
  [layers removeObjectAtIndex: i];
  active = i - 1;
  return YES;
}

- (void) flatten
{
  PTLayer *f = [self flattened];
  [layers removeAllObjects];
  [layers addObject: f];
  active = 0;
}

- (void) resizeCanvasTo: (int)w : (int)h offsetX: (int)ox y: (int)oy
{
  int i, n = [layers count];
  w = MAX(w, 1);
  h = MAX(h, 1);
  for (i = 0; i < n; i++)
    {
      PTLayer *old = [layers objectAtIndex: i];
      PTLayer *l = [[PTLayer alloc] initWithWidth: w height: h];
      [l setName: [old name]];
      [l setVisible: [old visible]];
      [l setOpacity: [old opacity]];
      [l setMode: [old mode]];
      [l drawLayer: old atX: ox y: oy over: NO];
      [layers replaceObjectAtIndex: i withObject: l];
      [l release];
    }
  width = w;
  height = h;
}

- (void) cropTo: (PTRect)r
{
  r = PTIntersectRect(r, [self bounds]);
  if (PTRectIsEmpty(r))
    return;
  [self resizeCanvasTo: r.w : r.h offsetX: -r.x y: -r.y];
}

static void replaceLayerPixels(PTLayer *dst, PTLayer *src)
{
  [dst setData: [src data] width: [src width] height: [src height]];
}

- (void) scaleTo: (int)w : (int)h smooth: (BOOL)smooth
{
  NSEnumerator *e = [layers objectEnumerator];
  PTLayer *l;
  w = MAX(w, 1);
  h = MAX(h, 1);
  while ((l = [e nextObject]))
    replaceLayerPixels(l, PTScaleLayer(l, w, h, smooth));
  width = w;
  height = h;
}

- (void) flipHorizontal
{
  NSEnumerator *e = [layers objectEnumerator];
  PTLayer *l;
  while ((l = [e nextObject]))
    PTFlipLayer(l, YES);
}

- (void) flipVertical
{
  NSEnumerator *e = [layers objectEnumerator];
  PTLayer *l;
  while ((l = [e nextObject]))
    PTFlipLayer(l, NO);
}

- (void) rotate: (int)q
{
  NSEnumerator *e = [layers objectEnumerator];
  PTLayer *l;
  q = ((q % 4) + 4) % 4;
  if (q == 0)
    return;
  while ((l = [e nextObject]))
    replaceLayerPixels(l, PTRotateLayer(l, q));
  if (q != 2)
    {
      int t = width;
      width = height;
      height = t;
    }
}

@end

/* ------------------------------------------------------------------ */

PTLayer *PTScaleLayer(PTLayer *l, int w, int h, BOOL smooth)
{
  int sw = [l width], sh = [l height], x, y;
  PTLayer *o = [[[PTLayer alloc] initWithWidth: w height: h] autorelease];
  PTPixel *s = [l pixels], *d = [o pixels];

  if (!smooth)
    {
      for (y = 0; y < h; y++)
        {
          int sy = (int)((long long)y * sh / h);
          for (x = 0; x < w; x++)
            d[y * w + x] = s[sy * sw + (int)((long long)x * sw / w)];
        }
      return o;
    }
  if (w <= sw && h <= sh)
    {
      /* box filter (area average) when shrinking, premultiplied */
      for (y = 0; y < h; y++)
        {
          int y0 = (int)((long long)y * sh / h);
          int y1 = MAX(y0 + 1, (int)((long long)(y + 1) * sh / h));
          for (x = 0; x < w; x++)
            {
              int x0 = (int)((long long)x * sw / w);
              int x1 = MAX(x0 + 1, (int)((long long)(x + 1) * sw / w));
              long r = 0, g = 0, b = 0, a = 0, n = 0;
              int i, j;
              for (j = y0; j < y1; j++)
                for (i = x0; i < x1; i++)
                  {
                    PTPixel p = s[j * sw + i];
                    int pa = PTA(p);
                    r += PTR(p) * pa; g += PTG(p) * pa; b += PTB(p) * pa;
                    a += pa; n++;
                  }
              d[y * w + x] = a ? PTMakePixel(r / a, g / a, b / a, a / n) : 0;
            }
        }
      return o;
    }
  /* bilinear, premultiplied */
  for (y = 0; y < h; y++)
    {
      double fy = (y + 0.5) * sh / h - 0.5;
      int y0 = (int)floor(fy), y1;
      double ty = fy - y0;
      if (y0 < 0) { y0 = 0; ty = 0; }
      y1 = MIN(y0 + 1, sh - 1);
      for (x = 0; x < w; x++)
        {
          double fx = (x + 0.5) * sw / w - 0.5;
          int x0 = (int)floor(fx), x1, k;
          double tx = fx - x0, wt[4], r = 0, g = 0, b = 0, a = 0;
          PTPixel p[4];
          if (x0 < 0) { x0 = 0; tx = 0; }
          x1 = MIN(x0 + 1, sw - 1);
          p[0] = s[y0 * sw + x0]; p[1] = s[y0 * sw + x1];
          p[2] = s[y1 * sw + x0]; p[3] = s[y1 * sw + x1];
          wt[0] = (1 - tx) * (1 - ty); wt[1] = tx * (1 - ty);
          wt[2] = (1 - tx) * ty; wt[3] = tx * ty;
          for (k = 0; k < 4; k++)
            {
              double pa = PTA(p[k]) * wt[k];
              r += PTR(p[k]) * pa; g += PTG(p[k]) * pa; b += PTB(p[k]) * pa;
              a += pa;
            }
          d[y * w + x] = a > 0.001
            ? PTMakePixel((int)(r / a + 0.5), (int)(g / a + 0.5),
                          (int)(b / a + 0.5), (int)(a + 0.5))
            : 0;
        }
    }
  return o;
}

PTLayer *PTRotateLayer(PTLayer *l, int q)
{
  int w = [l width], h = [l height], x, y;
  int nw = (q == 2) ? w : h, nh = (q == 2) ? h : w;
  PTLayer *o = [[[PTLayer alloc] initWithWidth: nw height: nh] autorelease];
  PTPixel *s = [l pixels], *d = [o pixels];
  for (y = 0; y < h; y++)
    for (x = 0; x < w; x++)
      {
        PTPixel p = s[y * w + x];
        if (q == 1)      d[x * nw + (h - 1 - y)] = p;
        else if (q == 2) d[(h - 1 - y) * nw + (w - 1 - x)] = p;
        else             d[(w - 1 - x) * nw + y] = p;
      }
  return o;
}

void PTFlipLayer(PTLayer *l, BOOL horizontal)
{
  int w = [l width], h = [l height], x, y;
  PTPixel *p = [l pixels], t;
  if (horizontal)
    {
      for (y = 0; y < h; y++)
        for (x = 0; x < w / 2; x++)
          {
            t = p[y * w + x];
            p[y * w + x] = p[y * w + (w - 1 - x)];
            p[y * w + (w - 1 - x)] = t;
          }
    }
  else
    {
      for (y = 0; y < h / 2; y++)
        for (x = 0; x < w; x++)
          {
            t = p[y * w + x];
            p[y * w + x] = p[(h - 1 - y) * w + x];
            p[(h - 1 - y) * w + x] = t;
          }
    }
}
