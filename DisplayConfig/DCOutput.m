#import "DCOutput.h"
#include <math.h>

@implementation DCMode

+ (DCMode *) width: (int)w height: (int)h refresh: (double)r
{
  DCMode *m = [[DCMode new] autorelease];
  m->width = w;
  m->height = h;
  m->refresh = r;
  return m;
}

- (id) copyWithZone: (NSZone *)z
{
  DCMode *m = [[DCMode allocWithZone: z] init];
  m->width = width;
  m->height = height;
  m->refresh = refresh;
  m->preferred = preferred;
  m->current = current;
  m->remembered = remembered;
  m->xid = [xid copy];
  m->name = [name copy];
  return m;
}

- (void) dealloc
{
  [xid release];
  [name release];
  [super dealloc];
}

- (NSString *) sizeString
{
  return [NSString stringWithFormat: @"%d × %d", width, height];
}

- (NSString *) refreshString
{
  if (refresh <= 0)
    return @"auto";
  if (fabs(refresh - floor(refresh + 0.5)) < 0.005)
    return [NSString stringWithFormat: @"%.0f Hz", refresh];
  return [NSString stringWithFormat: @"%.2f Hz", refresh];
}

- (BOOL) sameSizeAs: (DCMode *)m
{
  return m && m->width == width && m->height == height;
}

- (BOOL) isEqualToMode: (DCMode *)m
{
  return [self sameSizeAs: m] && fabs(m->refresh - refresh) < 0.01;
}

- (NSString *) description
{
  return [NSString stringWithFormat: @"%dx%d@%.3f", width, height, refresh];
}
@end

@implementation DCOutput

- (id) init
{
  if ((self = [super init]))
    {
      modes = [NSMutableArray new];
      scale = 1.0;
      connected = YES;
      xBrightness = 1.0;
      xGamma[0] = xGamma[1] = xGamma[2] = 1.0;
    }
  return self;
}

- (id) copyWithZone: (NSZone *)z
{
  DCOutput *o = [[DCOutput allocWithZone: z] init];
  NSEnumerator *e = [modes objectEnumerator];
  DCMode *m;
  o->name = [name copy];
  o->desc = [desc copy];
  o->make = [make copy];
  o->model = [model copy];
  o->serial = [serial copy];
  o->mmWidth = mmWidth;
  o->mmHeight = mmHeight;
  o->connected = connected;
  o->enabled = enabled;
  while ((m = [e nextObject]) != nil)
    {
      DCMode *c = [[m copy] autorelease];
      [o->modes addObject: c];
      if (m == mode)
        o->mode = [c retain];
    }
  if (mode && o->mode == nil)
    o->mode = [mode copy];
  o->x = x;
  o->y = y;
  o->rotation = rotation;
  o->flipX = flipX;
  o->flipY = flipY;
  o->scale = scale;
  o->adaptiveSync = adaptiveSync;
  o->hasAdaptiveSync = hasAdaptiveSync;
  o->primary = primary;
  o->mirrorOf = [mirrorOf copy];
  o->xBrightness = xBrightness;
  memcpy(o->xGamma, xGamma, sizeof xGamma);
  return o;
}

- (void) dealloc
{
  [name release];
  [desc release];
  [make release];
  [model release];
  [serial release];
  [modes release];
  [mode release];
  [mirrorOf release];
  [super dealloc];
}

- (NSString *) displayName
{
  NSString *mm = nil;
  if ([make length] && [model length])
    mm = [NSString stringWithFormat: @"%@ %@", make, model];
  else if ([model length])
    mm = model;
  else if ([make length])
    mm = make;
  if (mm == nil && [desc length] && ![desc isEqualToString: name])
    {
      /* wlroots descriptions end in " (NAME)" */
      NSString *suffix = [NSString stringWithFormat: @" (%@)", name];
      mm = [desc hasSuffix: suffix]
        ? [desc substringToIndex: [desc length] - [suffix length]] : desc;
    }
  if ([mm length])
    return [NSString stringWithFormat: @"%@ – %@", name,
              [mm stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceCharacterSet]]];
  return name;
}

- (NSSize) pixelSize
{
  DCMode *m = mode ? mode : [self preferredMode];
  int w = m ? m->width : 1920, h = m ? m->height : 1080;   /* unknown: guess */
  if (rotation == 90 || rotation == 270)
    return NSMakeSize(h, w);
  return NSMakeSize(w, h);
}

- (NSSize) logicalSizeWithScale: (BOOL)useScale
{
  NSSize s = [self pixelSize];
  if (useScale && scale > 0.01)
    {
      /* wlroots rounds the logical size */
      s.width = floor(s.width / scale + 0.5);
      s.height = floor(s.height / scale + 0.5);
    }
  return s;
}

static NSComparisonResult bySize(id a, id b, void *ctx)
{
  DCMode *m = a, *n = b;
  long pa = (long)m->width * m->height, pb = (long)n->width * n->height;
  if (pa != pb)
    return pa > pb ? NSOrderedAscending : NSOrderedDescending;
  if (m->width != n->width)
    return m->width > n->width ? NSOrderedAscending : NSOrderedDescending;
  if (m->refresh != n->refresh)
    return m->refresh > n->refresh ? NSOrderedAscending : NSOrderedDescending;
  return NSOrderedSame;
}

- (NSArray *) sizes
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [[modes sortedArrayUsingFunction: bySize context: NULL]
                      objectEnumerator];
  DCMode *m;
  while ((m = [e nextObject]) != nil)
    {
      NSEnumerator *f = [r objectEnumerator];
      DCMode *n;
      BOOL dup = NO;
      while ((n = [f nextObject]) != nil)
        if ([n sameSizeAs: m])
          dup = YES;
      if (!dup)
        [r addObject: m];
    }
  return r;
}

- (NSArray *) modesWithSize: (DCMode *)s
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [[modes sortedArrayUsingFunction: bySize context: NULL]
                      objectEnumerator];
  DCMode *m;
  while ((m = [e nextObject]) != nil)
    if ([m sameSizeAs: s])
      [r addObject: m];
  return r;
}

- (DCMode *) preferredMode
{
  NSEnumerator *e = [modes objectEnumerator];
  DCMode *m;
  while ((m = [e nextObject]) != nil)
    if (m->preferred)
      return m;
  return [[self sizes] count] ? [[self sizes] objectAtIndex: 0] : nil;
}

- (BOOL) isInternal
{
  return [name hasPrefix: @"eDP"] || [name hasPrefix: @"LVDS"]
    || [name hasPrefix: @"DSI"];
}

- (NSString *) wlTransform
{
  if (!flipX)
    return rotation ? [NSString stringWithFormat: @"%d", rotation] : @"normal";
  return rotation ? [NSString stringWithFormat: @"flipped-%d", rotation]
                  : @"flipped";
}

- (void) setWlTransform: (NSString *)t
{
  flipX = [t hasPrefix: @"flipped"];
  flipY = NO;
  if ([t hasPrefix: @"flipped-"])
    t = [t substringFromIndex: 8];
  rotation = [t intValue];
  if (rotation != 90 && rotation != 180 && rotation != 270)
    rotation = 0;
}

- (NSDictionary *) settingsDictionary
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject: name forKey: @"name"];
  if (desc) [d setObject: desc forKey: @"description"];
  [d setObject: [NSNumber numberWithBool: enabled] forKey: @"enabled"];
  if (mode)
    {
      [d setObject: [NSNumber numberWithInt: mode->width] forKey: @"width"];
      [d setObject: [NSNumber numberWithInt: mode->height] forKey: @"height"];
      [d setObject: [NSNumber numberWithDouble: mode->refresh] forKey: @"refresh"];
    }
  [d setObject: [NSNumber numberWithInt: x] forKey: @"x"];
  [d setObject: [NSNumber numberWithInt: y] forKey: @"y"];
  [d setObject: [NSNumber numberWithInt: rotation] forKey: @"rotation"];
  [d setObject: [NSNumber numberWithBool: flipX] forKey: @"flipX"];
  [d setObject: [NSNumber numberWithBool: flipY] forKey: @"flipY"];
  [d setObject: [NSNumber numberWithDouble: scale] forKey: @"scale"];
  [d setObject: [NSNumber numberWithBool: adaptiveSync] forKey: @"adaptiveSync"];
  [d setObject: [NSNumber numberWithBool: primary] forKey: @"primary"];
  if (mirrorOf) [d setObject: mirrorOf forKey: @"mirrorOf"];
  return d;
}

- (void) applySettingsDictionary: (NSDictionary *)d
{
  id v;
  enabled = [[d objectForKey: @"enabled"] boolValue];
  if ((v = [d objectForKey: @"width"]) != nil)
    {
      DCMode *want = [DCMode width: [v intValue]
                            height: [[d objectForKey: @"height"] intValue]
                           refresh: [[d objectForKey: @"refresh"] doubleValue]];
      NSEnumerator *e = [modes objectEnumerator];
      DCMode *m, *best = nil;
      while ((m = [e nextObject]) != nil)
        if ([m sameSizeAs: want]
            && (best == nil || fabs(m->refresh - want->refresh)
                < fabs(best->refresh - want->refresh)))
          best = m;
      if (best)
        ASSIGN(mode, best);
    }
  x = [[d objectForKey: @"x"] intValue];
  y = [[d objectForKey: @"y"] intValue];
  rotation = [[d objectForKey: @"rotation"] intValue];
  flipX = [[d objectForKey: @"flipX"] boolValue];
  flipY = [[d objectForKey: @"flipY"] boolValue];
  if ((v = [d objectForKey: @"scale"]) != nil && [v doubleValue] > 0.1)
    scale = [v doubleValue];
  adaptiveSync = [[d objectForKey: @"adaptiveSync"] boolValue];
  primary = [[d objectForKey: @"primary"] boolValue];
  ASSIGN(mirrorOf, [d objectForKey: @"mirrorOf"]);
}

- (BOOL) differsFrom: (DCOutput *)o
{
  if (o == nil)
    return YES;
  if (enabled != o->enabled)
    return YES;
  if (!enabled)
    return NO;
  if (!((mode == nil && o->mode == nil) || [mode isEqualToMode: o->mode]))
    return YES;
  if (x != o->x || y != o->y || rotation != o->rotation || flipX != o->flipX
      || flipY != o->flipY || fabs(scale - o->scale) > 0.001
      || adaptiveSync != o->adaptiveSync || primary != o->primary)
    return YES;
  if ((mirrorOf || o->mirrorOf) && ![mirrorOf isEqual: o->mirrorOf])
    return YES;
  return NO;
}
@end

NSArray *DCDeepCopy(NSArray *outputs)
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    [r addObject: [[o copy] autorelease]];
  return r;
}

DCOutput *DCFindOutput(NSArray *outputs, NSString *name)
{
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    if ([o->name isEqualToString: name])
      return o;
  return nil;
}

void DCNormalizePositions(NSArray *outputs, BOOL useScale)
{
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  int minx = INT_MAX, miny = INT_MAX;
  while ((o = [e nextObject]) != nil)
    if (o->enabled && o->mirrorOf == nil)
      {
        if (o->x < minx) minx = o->x;
        if (o->y < miny) miny = o->y;
      }
  if (minx == INT_MAX || (minx == 0 && miny == 0))
    return;
  e = [outputs objectEnumerator];
  while ((o = [e nextObject]) != nil)
    if (o->enabled)
      {
        o->x -= minx;
        o->y -= miny;
      }
}

void DCPlaceRightmost(NSArray *outputs, DCOutput *n, BOOL useScale)
{
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  int right = 0, top = INT_MAX;
  while ((o = [e nextObject]) != nil)
    if (o != n && o->enabled && o->mirrorOf == nil)
      {
        int r = o->x + (int)[o logicalSizeWithScale: useScale].width;
        if (r > right) right = r;
        if (o->y < top) top = o->y;
      }
  n->x = right;
  n->y = top == INT_MAX ? 0 : top;
}
