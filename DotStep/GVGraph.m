#import "GVGraph.h"
#include <math.h>

NSString *GVKindName(GVKind k)
{
  switch (k)
    {
    case GVKindGraph: return @"graph";
    case GVKindCluster: return @"cluster";
    case GVKindSubgraph: return @"subgraph";
    case GVKindNode: return @"node";
    case GVKindEdge: return @"edge";
    }
  return @"?";
}

/* ------------------------------------------------------------------ */
/* Colours                                                            */
/* ------------------------------------------------------------------ */

static NSMutableDictionary *x11Colors = nil;

static void loadX11Colors(void)
{
  NSString *txt;
  NSArray *lines;
  NSUInteger i;

  if (x11Colors)
    return;
  x11Colors = [NSMutableDictionary new];
  txt = [NSString stringWithContentsOfFile: @"/usr/share/X11/rgb.txt"];
  if (txt == nil)
    txt = [NSString stringWithContentsOfFile: @"/etc/X11/rgb.txt"];
  lines = [txt componentsSeparatedByString: @"\n"];
  for (i = 0; i < [lines count]; i++)
    {
      const char *l = [[lines objectAtIndex: i] UTF8String];
      int r, g, b, n = 0;
      if (l == NULL || l[0] == '!' || sscanf(l, " %d %d %d %n", &r, &g, &b, &n) < 3)
        continue;
      {
        NSString *nm = [[[NSString stringWithUTF8String: l + n]
          stringByReplacingOccurrencesOfString: @" " withString: @""]
          lowercaseString];
        NSColor *c = [NSColor colorWithCalibratedRed: r / 255.0
                                               green: g / 255.0
                                                blue: b / 255.0
                                               alpha: 1.0];
        if ([nm length])
          [x11Colors setObject: c forKey: nm];
      }
    }
  /* Graphviz-specific aliases */
  [x11Colors setObject: [NSColor colorWithCalibratedWhite: 0.0 alpha: 0.0]
                forKey: @"transparent"];
  [x11Colors setObject: [NSColor colorWithCalibratedWhite: 0.0 alpha: 0.0]
                forKey: @"none"];
  [x11Colors setObject: [NSColor colorWithCalibratedRed: 1 green: 1 blue: 1
                                                   alpha: 1] forKey: @"white"];
  [x11Colors setObject: [NSColor colorWithCalibratedRed: 0 green: 0 blue: 0
                                                   alpha: 1] forKey: @"black"];
}

static int hexval(unichar c)
{
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return 0;
}

NSColor *GVParseColor(NSString *s)
{
  NSUInteger len;
  NSString *lc;
  NSColor *c;

  if (s == nil)
    return [NSColor blackColor];
  s = [s stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  len = [s length];
  if (len == 0)
    return [NSColor blackColor];
  if ([s characterAtIndex: 0] == '#' && (len == 7 || len == 9 || len == 4))
    {
      float r, g, b, a = 1.0;
      if (len == 4)
        {
          r = hexval([s characterAtIndex: 1]) / 15.0;
          g = hexval([s characterAtIndex: 2]) / 15.0;
          b = hexval([s characterAtIndex: 3]) / 15.0;
        }
      else
        {
          r = (hexval([s characterAtIndex: 1]) * 16 + hexval([s characterAtIndex: 2])) / 255.0;
          g = (hexval([s characterAtIndex: 3]) * 16 + hexval([s characterAtIndex: 4])) / 255.0;
          b = (hexval([s characterAtIndex: 5]) * 16 + hexval([s characterAtIndex: 6])) / 255.0;
          if (len == 9)
            a = (hexval([s characterAtIndex: 7]) * 16 + hexval([s characterAtIndex: 8])) / 255.0;
        }
      return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: a];
    }
  {
    unichar c0 = [s characterAtIndex: 0];
    if ((c0 >= '0' && c0 <= '9') || c0 == '.')
      {
        float h = 0, sat = 0, v = 0;
        NSString *t = [s stringByReplacingOccurrencesOfString: @"," withString: @" "];
        if (sscanf([t UTF8String], "%f %f %f", &h, &sat, &v) == 3)
          return [NSColor colorWithCalibratedHue: h saturation: sat
                                      brightness: v alpha: 1.0];
      }
  }
  lc = [[s lowercaseString] stringByReplacingOccurrencesOfString: @" " withString: @""];
  if ([lc hasPrefix: @"/"])
    {
      NSRange r = [lc rangeOfString: @"/" options: NSBackwardsSearch];
      lc = [lc substringFromIndex: NSMaxRange(r)];
    }
  loadX11Colors();
  c = [x11Colors objectForKey: lc];
  return c ? c : [NSColor blackColor];
}

/* ------------------------------------------------------------------ */
/* Fonts                                                              */
/* ------------------------------------------------------------------ */

static NSString *pickFamily(NSArray *candidates)
{
  static NSArray *avail = nil;
  NSUInteger i;
  if (avail == nil)
    avail = [[[NSFontManager sharedFontManager] availableFontFamilies] retain];
  for (i = 0; i < [candidates count]; i++)
    if ([avail containsObject: [candidates objectAtIndex: i]])
      return [candidates objectAtIndex: i];
  return nil;
}

static NSString *familyForFace(NSString *lc, NSString *orig)
{
  static NSString *serif = nil, *sans = nil, *mono = nil;
  static NSArray *avail = nil;
  NSUInteger i;

  if (serif == nil)
    {
      serif = [pickFamily([NSArray arrayWithObjects: @"Liberation Serif",
        @"Nimbus Roman", @"Nimbus Roman No9 L", @"Times", @"Times New Roman",
        @"DejaVu Serif", @"FreeSerif", nil]) retain];
      sans = [pickFamily([NSArray arrayWithObjects: @"Liberation Sans",
        @"Nimbus Sans", @"Nimbus Sans L", @"Helvetica", @"Arial",
        @"DejaVu Sans", @"FreeSans", nil]) retain];
      mono = [pickFamily([NSArray arrayWithObjects: @"Liberation Mono",
        @"Nimbus Mono PS", @"Nimbus Mono L", @"Courier", @"Courier New",
        @"DejaVu Sans Mono", @"FreeMono", nil]) retain];
      avail = [[[NSFontManager sharedFontManager] availableFontFamilies] retain];
    }
  /* exact family match first */
  {
    NSString *fam = orig;
    NSRange dash = [orig rangeOfString: @"-"];
    NSString *suffixes[] = { @" Bold Italic", @" Bold Oblique", @" Bold",
                             @" Italic", @" Oblique", @" Regular", @" Roman" };
    if (dash.location != NSNotFound)
      fam = [orig substringToIndex: dash.location];
    for (i = 0; i < sizeof(suffixes) / sizeof(suffixes[0]); i++)
      if ([fam hasSuffix: suffixes[i]])
        {
          fam = [fam substringToIndex: [fam length] - [suffixes[i] length]];
          break;
        }
    if ([avail containsObject: fam] && ![fam isEqualToString: @"Times"]
        && ![fam isEqualToString: @"Helvetica"] && ![fam isEqualToString: @"Courier"])
      return fam;
  }
  if ([lc rangeOfString: @"courier"].location != NSNotFound
      || [lc rangeOfString: @"mono"].location != NSNotFound
      || [lc rangeOfString: @"consol"].location != NSNotFound)
    return mono;
  if ([lc rangeOfString: @"sans"].location != NSNotFound
      || [lc rangeOfString: @"helvet"].location != NSNotFound
      || [lc rangeOfString: @"arial"].location != NSNotFound
      || [lc rangeOfString: @"verdana"].location != NSNotFound
      || [lc rangeOfString: @"bookman"].location != NSNotFound)
    return sans;
  return serif;
}

NSFont *GVFontForFace(NSString *face, float size, int fontchar)
{
  static NSMutableDictionary *cache = nil;
  NSString *key, *lc, *fam;
  NSFont *f = nil;
  NSFontTraitMask traits = 0;
  int weight = 5;

  if (size < 1)
    size = 1;
  if (face == nil)
    face = @"Times-Roman";
  if (cache == nil)
    cache = [NSMutableDictionary new];
  key = [NSString stringWithFormat: @"%@|%.2f|%d", face, size, fontchar & 3];
  f = [cache objectForKey: key];
  if (f)
    return f;

  lc = [face lowercaseString];
  if ((fontchar & 1) || [lc rangeOfString: @"bold"].location != NSNotFound
      || [lc rangeOfString: @"heavy"].location != NSNotFound
      || [lc rangeOfString: @"black"].location != NSNotFound)
    {
      traits |= NSBoldFontMask;
      weight = 9;
    }
  if ((fontchar & 2) || [lc rangeOfString: @"italic"].location != NSNotFound
      || [lc rangeOfString: @"oblique"].location != NSNotFound)
    traits |= NSItalicFontMask;

  fam = familyForFace(lc, face);
  if (fam)
    f = [[NSFontManager sharedFontManager] fontWithFamily: fam traits: traits
                                                   weight: weight size: size];
  if (f == nil)
    f = [NSFont fontWithName: face size: size];
  if (f == nil)
    {
      f = [NSFont userFontOfSize: size];
      if (traits)
        f = [[NSFontManager sharedFontManager] convertFont: f toHaveTrait: traits];
    }
  if (f)
    [cache setObject: f forKey: key];
  return f;
}

/* ------------------------------------------------------------------ */
/* Ops                                                                */
/* ------------------------------------------------------------------ */

@implementation GVOp
- (void) dealloc
{
  [path release];
  [color release];
  [gradient release];
  [text release];
  [super dealloc];
}
@end

static NSPoint ptFrom(id a)
{
  if ([a isKindOfClass: [NSArray class]] && [a count] >= 2)
    return NSMakePoint([[a objectAtIndex: 0] floatValue],
                       [[a objectAtIndex: 1] floatValue]);
  return NSZeroPoint;
}

static NSRect rectOfPoints(NSPoint *p, NSUInteger n)
{
  NSUInteger i;
  float x0 = 1e30, y0 = 1e30, x1 = -1e30, y1 = -1e30;
  if (n == 0)
    return NSZeroRect;
  for (i = 0; i < n; i++)
    {
      if (p[i].x < x0) x0 = p[i].x;
      if (p[i].y < y0) y0 = p[i].y;
      if (p[i].x > x1) x1 = p[i].x;
      if (p[i].y > y1) y1 = p[i].y;
    }
  return NSMakeRect(x0, y0, x1 - x0, y1 - y0);
}

static NSGradient *makeGradient(NSDictionary *d, GVOp *o)
{
  NSArray *stops = [d objectForKey: @"stops"];
  NSMutableArray *cols = [NSMutableArray array];
  CGFloat locs[64];
  NSUInteger i, n = [stops count];
  id p0 = [d objectForKey: @"p0"], p1 = [d objectForKey: @"p1"];

  if (n > 64) n = 64;
  for (i = 0; i < n; i++)
    {
      NSDictionary *s = [stops objectAtIndex: i];
      [cols addObject: GVParseColor([s objectForKey: @"color"])];
      locs[i] = [[s objectForKey: @"frac"] floatValue];
    }
  if (n == 1)
    {
      [cols addObject: [cols objectAtIndex: 0]];
      locs[1] = 1.0;
      n = 2;
    }
  if (n == 0)
    return nil;
  o->p0 = ptFrom(p0);
  o->p1 = ptFrom(p1);
  if ([p0 count] >= 3) o->r0 = [[p0 objectAtIndex: 2] floatValue];
  if ([p1 count] >= 3) o->r1 = [[p1 objectAtIndex: 2] floatValue];
  return [[NSGradient alloc] initWithColors: cols atLocations: locs
                                 colorSpace: [NSColorSpace genericRGBColorSpace]];
}

static void sampleBezier(NSPoint *pts, NSUInteger n, NSMutableData *out)
{
  NSUInteger i;
  int k;
  if (n == 0)
    return;
  [out appendBytes: &pts[0] length: sizeof(NSPoint)];
  for (i = 0; i + 3 < n; i += 3)
    for (k = 1; k <= 12; k++)
      {
        float t = k / 12.0, u = 1 - t;
        NSPoint q;
        q.x = u*u*u*pts[i].x + 3*u*u*t*pts[i+1].x + 3*u*t*t*pts[i+2].x + t*t*t*pts[i+3].x;
        q.y = u*u*u*pts[i].y + 3*u*u*t*pts[i+1].y + 3*u*t*t*pts[i+2].y + t*t*t*pts[i+3].y;
        [out appendBytes: &q length: sizeof(NSPoint)];
      }
}

/* Convert a JSON op list into GVOp objects; collect polylines for edges. */
static NSArray *prepareOps(NSArray *list, NSMutableArray *polys, float *curSize)
{
  NSMutableArray *res = [NSMutableArray array];
  NSUInteger i;
  float fsize = 14.0;

  if (![list isKindOfClass: [NSArray class]])
    return res;
  for (i = 0; i < [list count]; i++)
    {
      NSDictionary *d = [list objectAtIndex: i];
      NSString *ops = [d objectForKey: @"op"];
      GVOp *o;
      if (![ops length])
        continue;
      o = [[GVOp new] autorelease];
      o->op = [ops characterAtIndex: 0];
      if ([ops isEqualToString: @"t"])
        o->op = 't';
      switch (o->op)
        {
        case 'E': case 'e':
          {
            NSArray *r = [d objectForKey: @"rect"];
            float cx = [[r objectAtIndex: 0] floatValue];
            float cy = [[r objectAtIndex: 1] floatValue];
            float w = [[r objectAtIndex: 2] floatValue];
            float h = [[r objectAtIndex: 3] floatValue];
            o->bounds = NSMakeRect(cx - w, cy - h, 2 * w, 2 * h);
            o->path = [[NSBezierPath bezierPathWithOvalInRect: o->bounds] retain];
            break;
          }
        case 'P': case 'p': case 'L': case 'B': case 'b':
          {
            NSArray *pa = [d objectForKey: @"points"];
            NSUInteger n = [pa count], j;
            NSPoint *pts = malloc(sizeof(NSPoint) * (n + 1));
            NSBezierPath *bp = [NSBezierPath new];
            for (j = 0; j < n; j++)
              pts[j] = ptFrom([pa objectAtIndex: j]);
            if (n > 0)
              {
                [bp moveToPoint: pts[0]];
                if (o->op == 'B' || o->op == 'b')
                  {
                    for (j = 1; j + 2 < n; j += 3)
                      [bp curveToPoint: pts[j+2] controlPoint1: pts[j]
                         controlPoint2: pts[j+1]];
                  }
                else
                  for (j = 1; j < n; j++)
                    [bp lineToPoint: pts[j]];
                if (o->op == 'P' || o->op == 'p' || o->op == 'B')
                  [bp closePath];
              }
            if (polys && n > 0)
              {
                NSMutableData *md = [NSMutableData data];
                if (o->op == 'B' || o->op == 'b')
                  sampleBezier(pts, n, md);
                else
                  {
                    [md appendBytes: pts length: n * sizeof(NSPoint)];
                    if (o->op != 'L')
                      [md appendBytes: pts length: sizeof(NSPoint)];
                  }
                [polys addObject: md];
              }
            o->bounds = rectOfPoints(pts, n);
            o->path = bp;
            free(pts);
            break;
          }
        case 'T':
          o->pt = ptFrom([d objectForKey: @"pt"]);
          o->align = [[d objectForKey: @"align"] length]
            ? [[d objectForKey: @"align"] characterAtIndex: 0] : 'c';
          o->width = [[d objectForKey: @"width"] floatValue];
          o->text = [[[d objectForKey: @"text"] description] retain];
          {
            float x = o->pt.x;
            if (o->align == 'c') x -= o->width / 2;
            else if (o->align == 'r') x -= o->width;
            o->bounds = NSMakeRect(x, o->pt.y - fsize * 0.3, o->width, fsize * 1.2);
          }
          break;
        case 't':
          o->fontchar = [[d objectForKey: @"fontchar"] intValue];
          break;
        case 'F':
          o->fontSize = [[d objectForKey: @"size"] floatValue];
          fsize = o->fontSize;
          o->text = [[d objectForKey: @"face"] retain];
          break;
        case 'C': case 'c':
          {
            NSString *g = [d objectForKey: @"grad"];
            if ([g isEqualToString: @"linear"] || [g isEqualToString: @"radial"])
              {
                o->radial = [g isEqualToString: @"radial"];
                o->gradient = makeGradient(d, o);
              }
            else
              o->color = [GVParseColor([d objectForKey: @"color"]) retain];
            break;
          }
        case 'S':
          o->text = [[d objectForKey: @"style"] retain];
          break;
        case 'I':
          {
            NSArray *r = [d objectForKey: @"pos"];
            NSArray *s = [d objectForKey: @"size"];
            o->pt = ptFrom(r);
            o->size = NSMakeSize([[s objectAtIndex: 0] floatValue],
                                 [[s objectAtIndex: 1] floatValue]);
            if ([r count] >= 4)   /* some versions emit [x,y,w,h] */
              o->size = NSMakeSize([[r objectAtIndex: 2] floatValue],
                                   [[r objectAtIndex: 3] floatValue]);
            o->text = [[d objectForKey: @"name"] retain];
            o->bounds = NSMakeRect(o->pt.x, o->pt.y, o->size.width, o->size.height);
            break;
          }
        default:
          continue;
        }
      [res addObject: o];
    }
  if (curSize)
    *curSize = fsize;
  return res;
}

/* ------------------------------------------------------------------ */
/* Objects                                                            */
/* ------------------------------------------------------------------ */

static NSRect parseRect(NSString *s)
{
  float a, b, c, d;
  if (s && sscanf([s UTF8String], "%f,%f,%f,%f", &a, &b, &c, &d) == 4)
    return NSMakeRect(a, b, c - a, d - b);
  return NSZeroRect;
}

static BOOL parsePoint(NSString *s, NSPoint *p)
{
  float a, b;
  if (s && sscanf([s UTF8String], "%f,%f", &a, &b) == 2)
    {
      p->x = a;
      p->y = b;
      return YES;
    }
  return NO;
}

static float distToSegment(NSPoint p, NSPoint a, NSPoint b)
{
  float dx = b.x - a.x, dy = b.y - a.y, t;
  float l2 = dx * dx + dy * dy;
  if (l2 <= 0)
    return hypotf(p.x - a.x, p.y - a.y);
  t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2;
  if (t < 0) t = 0;
  if (t > 1) t = 1;
  return hypotf(p.x - (a.x + t * dx), p.y - (a.y + t * dy));
}

@implementation GVObject

- (id) init
{
  self = [super init];
  parent = -1;
  gvid = -1;
  return self;
}

- (void) dealloc
{
  [name release];
  [attrs release];
  [bodyOps release];
  [labelOps release];
  [polylines release];
  [tailName release];
  [headName release];
  [super dealloc];
}

- (NSString *) attr: (NSString *)key
{
  return [attrs objectForKey: key];
}

- (NSString *) displayName
{
  if (kind == GVKindEdge)
    {
      NSString *k = [attrs objectForKey: @"key"];
      NSString *s = [NSString stringWithFormat: @"%@ %@ %@", tailName,
                              [name length] ? name : @"->", headName];
      if (k)
        s = [s stringByAppendingFormat: @" [key=%@]", k];
      return s;
    }
  return name ? name : @"";
}

- (BOOL) containsPoint: (NSPoint)p tolerance: (float)tol
{
  NSUInteger i;
  if (kind == GVKindEdge)
    {
      for (i = 0; i < [polylines count]; i++)
        {
          NSData *d = [polylines objectAtIndex: i];
          const NSPoint *pts = [d bytes];
          NSUInteger n = [d length] / sizeof(NSPoint), j;
          for (j = 0; j + 1 < n; j++)
            if (distToSegment(p, pts[j], pts[j + 1]) <= tol)
              return YES;
        }
      for (i = 0; i < [labelOps count]; i++)
        {
          GVOp *o = [labelOps objectAtIndex: i];
          if (o->op == 'T' && NSPointInRect(p, NSInsetRect(o->bounds, -2, -2)))
            return YES;
        }
      return NO;
    }
  if (kind == GVKindNode)
    {
      if (NSPointInRect(p, hitRect))
        return YES;
      for (i = 0; i < [labelOps count]; i++)
        {
          GVOp *o = [labelOps objectAtIndex: i];
          if (o->op == 'T' && NSPointInRect(p, o->bounds))
            return YES;
        }
      return NO;
    }
  return NSPointInRect(p, hitRect);
}
@end

/* ------------------------------------------------------------------ */
/* Graph                                                              */
/* ------------------------------------------------------------------ */

static NSSet *skipKeys(void)
{
  static NSSet *s = nil;
  if (s == nil)
    s = [[NSSet alloc] initWithObjects: @"objects", @"edges", @"nodes",
           @"subgraphs", @"tail", @"head", @"_gvid", @"_subgraph_cnt",
           @"directed", @"strict", nil];
  return s;
}

static NSDictionary *attrsOf(NSDictionary *d)
{
  NSMutableDictionary *a = [NSMutableDictionary dictionary];
  NSEnumerator *e = [d keyEnumerator];
  NSString *k;
  NSSet *skip = skipKeys();
  while ((k = [e nextObject]) != nil)
    {
      id v;
      if ([skip containsObject: k] || [k isEqualToString: @"name"]
          || ([k hasPrefix: @"_"] && [k hasSuffix: @"draw_"]))
        continue;
      v = [d objectForKey: k];
      if ([v isKindOfClass: [NSString class]])
        [a setObject: v forKey: k];
      else if ([v isKindOfClass: [NSNumber class]])
        [a setObject: [v stringValue] forKey: k];
      else if (v != nil && ![v isKindOfClass: [NSNull class]])
        [a setObject: [v description] forKey: k];
    }
  return a;
}

static GVObject *makeObject(NSDictionary *d, GVKind kind)
{
  GVObject *o = [[GVObject new] autorelease];
  NSMutableArray *body = [NSMutableArray array];
  NSMutableArray *label = [NSMutableArray array];
  NSMutableArray *polys = (kind == GVKindEdge) ? [NSMutableArray array] : nil;
  NSString *bodyKeys[] = { @"_draw_", @"_tdraw_", @"_hdraw_" };
  NSString *labelKeys[] = { @"_ldraw_", @"_tldraw_", @"_hldraw_" };
  int i;
  NSRect r = NSZeroRect;
  BOOL have = NO;

  o->kind = kind;
  o->name = [[[d objectForKey: @"name"] description] retain];
  o->attrs = [attrsOf(d) retain];
  o->gvid = [d objectForKey: @"_gvid"] ? [[d objectForKey: @"_gvid"] intValue] : -1;
  for (i = 0; i < 3; i++)
    {
      NSArray *l = prepareOps([d objectForKey: bodyKeys[i]], polys, NULL);
      if ([l count])
        {
          /* a sentinel separates op lists so state is reset between them */
          if ([body count])
            [body addObject: [NSNull null]];
          [body addObjectsFromArray: l];
        }
      l = prepareOps([d objectForKey: labelKeys[i]], NULL, NULL);
      if ([l count])
        {
          if ([label count])
            [label addObject: [NSNull null]];
          [label addObjectsFromArray: l];
        }
    }
  o->bodyOps = [body retain];
  o->labelOps = [label retain];
  o->polylines = [polys retain];

  {
    NSArray *lists[2] = { body, label };
    int k;
    for (k = 0; k < 2; k++)
      {
        NSUInteger j;
        for (j = 0; j < [lists[k] count]; j++)
          {
            GVOp *op = [lists[k] objectAtIndex: j];
            NSRect ob;
            if ((id)op == (id)[NSNull null] || NSEqualRects(op->bounds, NSZeroRect))
              continue;
            ob = NSInsetRect(op->bounds, -1, -1);
            r = have ? NSUnionRect(r, ob) : ob;
            have = YES;
          }
      }
  }

  if (kind == GVKindNode)
    {
      NSPoint p;
      float w = [[o->attrs objectForKey: @"width"] floatValue] * 72.0;
      float h = [[o->attrs objectForKey: @"height"] floatValue] * 72.0;
      if (parsePoint([o->attrs objectForKey: @"pos"], &p))
        {
          o->hitRect = NSMakeRect(p.x - w / 2, p.y - h / 2, w, h);
          r = have ? NSUnionRect(r, o->hitRect) : o->hitRect;
          have = YES;
        }
    }
  else if (kind == GVKindCluster || kind == GVKindSubgraph || kind == GVKindGraph)
    {
      o->hitRect = parseRect([o->attrs objectForKey: @"bb"]);
      if (!NSIsEmptyRect(o->hitRect))
        {
          r = have ? NSUnionRect(r, o->hitRect) : o->hitRect;
          have = YES;
        }
    }
  o->bounds = NSInsetRect(r, -6, -6);
  return o;
}

@implementation GVGraph

- (void) dealloc
{
  [name release];
  [root release];
  [clusters release];
  [subgraphs release];
  [nodes release];
  [edges release];
  [outputOrder release];
  [imageBase release];
  [super dealloc];
}

+ (GVGraph *) graphWithJSONData: (NSData *)data error: (NSString **)err
{
  NSError *e = nil;
  NSDictionary *d;
  GVGraph *g;
  NSArray *objs, *eds;
  int subCount, i;
  NSMutableDictionary *byId = [NSMutableDictionary dictionary];

  if ([data length] == 0)
    {
      if (err) *err = @"empty layout output";
      return nil;
    }
  d = [NSJSONSerialization JSONObjectWithData: data options: 0 error: &e];
  if (![d isKindOfClass: [NSDictionary class]])
    {
      if (err) *err = [NSString stringWithFormat: @"cannot parse JSON layout: %@",
                                [e localizedDescription]];
      return nil;
    }
  g = [[GVGraph new] autorelease];
  g->name = [[[d objectForKey: @"name"] description] retain];
  g->directed = [[d objectForKey: @"directed"] boolValue];
  g->strict = [[d objectForKey: @"strict"] boolValue];
  g->root = [makeObject(d, GVKindGraph) retain];
  g->root->gvid = -1;
  g->bb = parseRect([d objectForKey: @"bb"]);
  g->clusters = [NSMutableArray new];
  g->subgraphs = [NSMutableArray new];
  g->nodes = [NSMutableArray new];
  g->edges = [NSMutableArray new];
  g->outputOrder = [[g->root->attrs objectForKey: @"outputorder"] retain];

  objs = [d objectForKey: @"objects"];
  subCount = [[d objectForKey: @"_subgraph_cnt"] intValue];
  for (i = 0; i < (int)[objs count]; i++)
    {
      NSDictionary *od = [objs objectAtIndex: i];
      BOOL isSub = (i < subCount) || [od objectForKey: @"nodes"] != nil
        || [od objectForKey: @"_subgraph_cnt"] != nil;
      GVObject *o;
      if (isSub)
        {
          NSString *nm = [[od objectForKey: @"name"] description];
          BOOL cl = [nm hasPrefix: @"cluster"]
            || [[od objectForKey: @"cluster"] isEqual: @"true"]
            || [od objectForKey: @"_draw_"] != nil;
          o = makeObject(od, cl ? GVKindCluster : GVKindSubgraph);
          [(cl ? g->clusters : g->subgraphs) addObject: o];
        }
      else
        {
          o = makeObject(od, GVKindNode);
          [g->nodes addObject: o];
        }
      if (o->gvid < 0)
        o->gvid = i;
      [byId setObject: o forKey: [NSNumber numberWithInt: o->gvid]];
    }
  /* parent links (subgraph membership) */
  for (i = 0; i < (int)[objs count]; i++)
    {
      NSDictionary *od = [objs objectAtIndex: i];
      NSArray *subs = [od objectForKey: @"subgraphs"];
      NSArray *ns = [od objectForKey: @"nodes"];
      int me = [od objectForKey: @"_gvid"] ? [[od objectForKey: @"_gvid"] intValue] : i;
      NSUInteger j;
      for (j = 0; j < [subs count]; j++)
        ((GVObject *)[byId objectForKey: [subs objectAtIndex: j]])->parent = me;
      for (j = 0; j < [ns count]; j++)
        {
          GVObject *n = [byId objectForKey: [ns objectAtIndex: j]];
          /* innermost wins: subgraphs are listed outer to inner */
          if (n) n->parent = me;
        }
    }

  eds = [d objectForKey: @"edges"];
  for (i = 0; i < (int)[eds count]; i++)
    {
      NSDictionary *ed = [eds objectAtIndex: i];
      GVObject *o = makeObject(ed, GVKindEdge);
      GVObject *t = [byId objectForKey: [ed objectForKey: @"tail"]];
      GVObject *h = [byId objectForKey: [ed objectForKey: @"head"]];
      o->tailName = [t->name retain];
      o->headName = [h->name retain];
      [o->name release];
      o->name = [(g->directed ? @"->" : @"--") retain];
      if (o->gvid < 0)
        o->gvid = i;
      [g->edges addObject: o];
    }
  if (NSIsEmptyRect(g->bb))
    g->bb = g->root->bounds;
  return g;
}

- (NSArray *) allObjects
{
  NSMutableArray *a = [NSMutableArray arrayWithObject: root];
  [a addObjectsFromArray: clusters];
  [a addObjectsFromArray: subgraphs];
  [a addObjectsFromArray: nodes];
  [a addObjectsFromArray: edges];
  return a;
}

- (NSSize) pad
{
  NSString *p = [root->attrs objectForKey: @"pad"];
  float a, b;
  if (p)
    {
      int n = sscanf([p UTF8String], "%f,%f", &a, &b);
      if (n == 2)
        return NSMakeSize(a * 72, b * 72);
      if (n == 1)
        return NSMakeSize(a * 72, a * 72);
    }
  return NSMakeSize(4, 4);
}

/* ---- rendering --------------------------------------------------- */

typedef struct {
  NSColor *pen, *fill;
  GVOp *penGrad, *fillGrad;
  NSString *face;
  float size;
  float lw;
  int dash;            /* 0 solid, 1 dashed, 2 dotted */
  BOOL invis;
  int fontchar;
} DrawState;

static void resetState(DrawState *s)
{
  s->pen = [NSColor blackColor];
  s->fill = [NSColor blackColor];
  s->penGrad = s->fillGrad = nil;
  s->face = @"Times-Roman";
  s->size = 14;
  s->lw = 1;
  s->dash = 0;
  s->invis = NO;
  s->fontchar = 0;
}

static void applyStyle(DrawState *s, NSString *style)
{
  NSArray *parts = [style componentsSeparatedByString: @","];
  NSUInteger i;
  for (i = 0; i < [parts count]; i++)
    {
      NSString *p = [[parts objectAtIndex: i] stringByTrimmingCharactersInSet:
                       [NSCharacterSet whitespaceCharacterSet]];
      if ([p isEqualToString: @"solid"]) s->dash = 0;
      else if ([p isEqualToString: @"dashed"]) s->dash = 1;
      else if ([p isEqualToString: @"dotted"]) s->dash = 2;
      else if ([p isEqualToString: @"bold"]) s->lw = 2;
      else if ([p isEqualToString: @"invis"] || [p isEqualToString: @"invisible"])
        s->invis = YES;
      else if ([p hasPrefix: @"setlinewidth"])
        {
          NSRange r = [p rangeOfString: @"("];
          if (r.location != NSNotFound)
            s->lw = [[p substringFromIndex: r.location + 1] floatValue];
        }
    }
}

static void preparePath(NSBezierPath *p, DrawState *s)
{
  [p setLineWidth: s->lw];
  [p setLineJoinStyle: NSMiterLineJoinStyle];
  [p setLineCapStyle: NSButtLineCapStyle];
  if (s->dash == 1)
    {
      CGFloat pat[2] = { 6, 6 };
      [p setLineDash: pat count: 2 phase: 0];
    }
  else if (s->dash == 2)
    {
      CGFloat pat[2] = { 1.5, 4 };
      [p setLineDash: pat count: 2 phase: 0];
      [p setLineCapStyle: NSRoundLineCapStyle];
    }
  else
    [p setLineDash: NULL count: 0 phase: 0];
}

static void fillPath(NSBezierPath *p, DrawState *s)
{
  if (s->fillGrad && s->fillGrad->gradient)
    {
      GVOp *g = s->fillGrad;
      [NSGraphicsContext saveGraphicsState];
      [p addClip];
      if (g->radial)
        [g->gradient drawFromCenter: g->p0 radius: g->r0
                           toCenter: g->p1 radius: g->r1
                            options: NSGradientDrawsBeforeStartingLocation
                                   | NSGradientDrawsAfterEndingLocation];
      else
        [g->gradient drawFromPoint: g->p0 toPoint: g->p1
                           options: NSGradientDrawsBeforeStartingLocation
                                  | NSGradientDrawsAfterEndingLocation];
      [NSGraphicsContext restoreGraphicsState];
    }
  else
    {
      [s->fill set];
      [p fill];
    }
}

static void strokePath(NSBezierPath *p, DrawState *s)
{
  NSColor *c = s->pen;
  if (s->penGrad && s->penGrad->gradient)
    c = [s->penGrad->gradient interpolatedColorAtLocation: 0.0];
  if ([c alphaComponent] <= 0.0)
    return;
  preparePath(p, s);
  [c set];
  [p stroke];
}

static NSMutableDictionary *imageCache = nil;

static void drawImage(GVOp *o, NSString *base)
{
  NSImage *img;
  NSString *path = o->text;
  if (![path length])
    return;
  if (![path isAbsolutePath] && base)
    path = [base stringByAppendingPathComponent: path];
  if (imageCache == nil)
    imageCache = [NSMutableDictionary new];
  img = [imageCache objectForKey: path];
  if (img == nil)
    {
      img = [[[NSImage alloc] initWithContentsOfFile: path] autorelease];
      if (img == nil)
        img = (id)[NSNull null];
      [imageCache setObject: img forKey: path];
    }
  if ((id)img == (id)[NSNull null])
    {
      NSBezierPath *bp = [NSBezierPath bezierPathWithRect: o->bounds];
      [[NSColor redColor] set];
      [bp stroke];
      return;
    }
  [img drawInRect: o->bounds fromRect: NSZeroRect
        operation: NSCompositeSourceOver fraction: 1.0];
}

static void drawText(GVOp *o, DrawState *s)
{
  NSFont *f;
  NSMutableDictionary *a;
  NSSize sz;
  float x, y, size = s->size;
  NSColor *c = s->pen;

  if (![o->text length])
    return;
  if (s->penGrad && s->penGrad->gradient)
    c = [s->penGrad->gradient interpolatedColorAtLocation: 0.0];
  if (s->fontchar & (8 | 16))
    size *= 0.8;
  f = GVFontForFace(s->face, size, s->fontchar);
  if (f == nil)
    return;
  a = [NSMutableDictionary dictionaryWithObjectsAndKeys:
         f, NSFontAttributeName, c, NSForegroundColorAttributeName, nil];
  if (s->fontchar & 4)
    [a setObject: [NSNumber numberWithInt: NSUnderlineStyleSingle]
          forKey: NSUnderlineStyleAttributeName];
  sz = [o->text sizeWithAttributes: a];
  if (o->width > 0 && sz.width > o->width * 1.03)
    {
      f = GVFontForFace(s->face, size * o->width / sz.width, s->fontchar);
      [a setObject: f forKey: NSFontAttributeName];
      sz = [o->text sizeWithAttributes: a];
    }
  x = o->pt.x;
  if (o->align == 'c')
    x -= sz.width / 2;
  else if (o->align == 'r')
    x -= sz.width;
  y = o->pt.y + [f descender];
  if (s->fontchar & 8)
    y += s->size * 0.35;
  else if (s->fontchar & 16)
    y -= s->size * 0.2;
  [o->text drawAtPoint: NSMakePoint(x, y) withAttributes: a];
  if (s->fontchar & 32)
    {
      NSBezierPath *bp = [NSBezierPath bezierPath];
      float sy = y - [f descender] + [f xHeight] / 2;
      if ([f xHeight] <= 0) sy = y - [f descender] + size * 0.28;
      [bp moveToPoint: NSMakePoint(x, sy)];
      [bp lineToPoint: NSMakePoint(x + sz.width, sy)];
      [bp setLineWidth: size / 14.0];
      [c set];
      [bp stroke];
    }
  if (s->fontchar & 64)
    {
      NSBezierPath *bp = [NSBezierPath bezierPath];
      float oy = o->pt.y + [f ascender];
      [bp moveToPoint: NSMakePoint(x, oy)];
      [bp lineToPoint: NSMakePoint(x + sz.width, oy)];
      [bp setLineWidth: 1];
      [c set];
      [bp stroke];
    }
}

- (void) runOps: (NSArray *)ops
{
  DrawState s;
  NSUInteger i, n = [ops count];

  resetState(&s);
  for (i = 0; i < n; i++)
    {
      GVOp *o = [ops objectAtIndex: i];
      if ((id)o == (id)[NSNull null])
        {
          resetState(&s);
          continue;
        }
      switch (o->op)
        {
        case 'c':
          s.pen = o->color ? o->color : s.pen;
          s.penGrad = o->gradient ? o : nil;
          break;
        case 'C':
          s.fill = o->color ? o->color : s.fill;
          s.fillGrad = o->gradient ? o : nil;
          break;
        case 'S':
          applyStyle(&s, o->text);
          break;
        case 'F':
          s.face = o->text;
          s.size = o->fontSize;
          break;
        case 't':
          s.fontchar = o->fontchar;
          break;
        case 'E': case 'P': case 'B':
          if (s.invis) break;
          fillPath(o->path, &s);
          strokePath(o->path, &s);
          break;
        case 'e': case 'p': case 'b': case 'L':
          if (s.invis) break;
          strokePath(o->path, &s);
          break;
        case 'T':
          if (s.invis) break;
          drawText(o, &s);
          break;
        case 'I':
          if (s.invis) break;
          drawImage(o, imageBase);
          break;
        }
    }
}

- (void) drawObject: (GVObject *)o labels: (BOOL)labels
{
  [self runOps: o->bodyOps];
  if (labels)
    [self runOps: o->labelOps];
}

- (void) drawList: (NSArray *)list dirty: (NSRect)dirty
{
  NSUInteger i, n = [list count];
  for (i = 0; i < n; i++)
    {
      GVObject *o = [list objectAtIndex: i];
      if (NSIntersectsRect(o->bounds, dirty))
        [self drawObject: o labels: YES];
    }
}

- (void) drawRect: (NSRect)dirty
{
  [self runOps: root->bodyOps];
  [self drawList: clusters dirty: dirty];
  if ([outputOrder isEqualToString: @"edgesfirst"])
    {
      [self drawList: edges dirty: dirty];
      [self drawList: nodes dirty: dirty];
    }
  else
    {
      [self drawList: nodes dirty: dirty];
      [self drawList: edges dirty: dirty];
    }
  [self runOps: root->labelOps];
}

/* ---- queries ----------------------------------------------------- */

- (GVObject *) objectAtPoint: (NSPoint)p tolerance: (float)tol
{
  NSInteger i;
  GVObject *best = nil;
  float bestArea = 1e30;

  for (i = [nodes count] - 1; i >= 0; i--)
    if ([[nodes objectAtIndex: i] containsPoint: p tolerance: tol])
      return [nodes objectAtIndex: i];
  for (i = [edges count] - 1; i >= 0; i--)
    if ([[edges objectAtIndex: i] containsPoint: p tolerance: tol])
      return [edges objectAtIndex: i];
  for (i = 0; i < (NSInteger)[clusters count]; i++)
    {
      GVObject *c = [clusters objectAtIndex: i];
      float area = c->hitRect.size.width * c->hitRect.size.height;
      if (NSPointInRect(p, c->hitRect) && area < bestArea)
        {
          best = c;
          bestArea = area;
        }
    }
  return best ? best : root;
}

- (GVObject *) objectNamed: (NSString *)n kind: (GVKind)k
{
  NSArray *a = [self allObjects];
  NSUInteger i;
  for (i = 0; i < [a count]; i++)
    {
      GVObject *o = [a objectAtIndex: i];
      if (o->kind == k && [[o displayName] isEqualToString: n])
        return o;
    }
  return nil;
}
@end
