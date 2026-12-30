#import "MPRoute.h"
#import "MPNet.h"
#import "MPPlace.h"

NSString *MPModeName(MPTravelMode m)
{
  return m == MPModeWalk ? @"Walk" : m == MPModeCycle ? @"Cycle" : @"Drive";
}
NSString *MPModeGlyph(MPTravelMode m)
{
  return m == MPModeWalk ? @"walk" : m == MPModeCycle ? @"bike" : @"car";
}

@implementation MPRouteStep
- (void)dealloc { [instruction release]; [glyph release]; [verbalAfter release]; [super dealloc]; }
@end

@implementation MPRoute
- (id)init
{
  if ((self = [super init]))
    { steps = [NSMutableArray new]; legEnds = [NSMutableArray new]; ascent = descent = -1; }
  return self;
}
- (void)dealloc
{
  [shape release]; [steps release]; [legEnds release]; [summary release]; [elevations release];
  [super dealloc];
}
- (const MPCoord *)points { return (const MPCoord *)[shape bytes]; }
- (NSUInteger)pointCount { return [shape length] / sizeof(MPCoord); }
- (NSString *)textDirections
{
  NSMutableString *s = [NSMutableString string];
  [s appendFormat:@"%@ · %@ · %@\n\n", MPModeName(mode), MPFormatDuration(duration), MPFormatDistance(distance)];
  NSEnumerator *e = [steps objectEnumerator];
  MPRouteStep *st;
  int i = 1;
  while ((st = [e nextObject]))
    {
      if (st->distance > 0)
        [s appendFormat:@"%d. %@ (%@)\n", i++, st->instruction, MPFormatDistance(st->distance)];
      else
        [s appendFormat:@"%d. %@\n", i++, st->instruction];
    }
  return s;
}
@end

static NSString *glyphForType(int t)
{
  switch (t)
    {
    case 1: case 2: case 3: return @"depart";
    case 4: case 5: case 6: return @"arrive";
    case 9: case 18: case 20: case 23: case 27: return @"turn-slight-right";
    case 10: return @"turn-right";
    case 11: return @"turn-sharp-right";
    case 12: case 13: return @"uturn";
    case 14: return @"turn-sharp-left";
    case 15: return @"turn-left";
    case 16: case 19: case 21: case 24: return @"turn-slight-left";
    case 25: case 37: case 38: return @"merge";
    case 26: return @"roundabout";
    case 28: case 29: return @"ship";
    case 30: case 31: case 32: case 33: case 34: case 35: case 36: return @"train";
    default: return @"straight";
    }
}

@implementation MPRouter

+ (MPRouter *)shared
{
  static MPRouter *r;
  if (!r) r = [MPRouter new];
  return r;
}

- (void)cancel { [currentReq cancel]; [currentReq release]; currentReq = nil; }

static NSString *valhallaLanguage(void)
{
  NSString *l = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLanguage"];
  NSDictionary *m = [NSDictionary dictionaryWithObjectsAndKeys:
    @"de-DE", @"de", @"fr-FR", @"fr", @"it-IT", @"it", @"es-ES", @"es", @"pl-PL", @"pl",
    @"nl-NL", @"nl", @"pt-PT", @"pt", @"cs-CZ", @"cs", @"ru-RU", @"ru", @"sv-SE", @"sv", nil];
  NSString *v = l ? [m objectForKey:l] : nil;
  return v ? v : (MPUseMetric() ? @"en-GB" : @"en-US");
}

static MPRoute *parseTrip(NSDictionary *trip, MPTravelMode mode)
{
  MPRoute *r = [[MPRoute new] autorelease];
  r->mode = mode;
  NSDictionary *sum = [trip objectForKey:@"summary"];
  double unit = [[trip objectForKey:@"units"] isEqual:@"miles"] ? 1609.344 : 1000.0;
  r->distance = [[sum objectForKey:@"length"] doubleValue] * unit;
  r->duration = [[sum objectForKey:@"time"] doubleValue];
  r->hasToll = [[sum objectForKey:@"has_toll"] boolValue];
  r->hasHighway = [[sum objectForKey:@"has_highway"] boolValue];
  r->hasFerry = [[sum objectForKey:@"has_ferry"] boolValue];
  NSMutableData *all = [NSMutableData data];
  NSMutableDictionary *nameLen = [NSMutableDictionary dictionary];
  NSEnumerator *le = [[trip objectForKey:@"legs"] objectEnumerator];
  NSDictionary *leg;
  while ((leg = [le nextObject]))
    {
      NSUInteger base = [all length] / sizeof(MPCoord);
      NSData *pts = MPDecodePolyline([leg objectForKey:@"shape"], 6);
      const MPCoord *p = [pts bytes];
      NSUInteger np = [pts length] / sizeof(MPCoord);
      [all appendData:pts];
      NSEnumerator *me = [[leg objectForKey:@"maneuvers"] objectEnumerator];
      NSDictionary *m;
      while ((m = [me nextObject]))
        {
          MPRouteStep *s = [[MPRouteStep new] autorelease];
          s->type = [[m objectForKey:@"type"] intValue];
          s->instruction = [[m objectForKey:@"instruction"] copy];
          s->verbalAfter = [[m objectForKey:@"verbal_post_transition_instruction"] copy];
          s->glyph = [glyphForType(s->type) retain];
          s->distance = [[m objectForKey:@"length"] doubleValue] * unit;
          s->duration = [[m objectForKey:@"time"] doubleValue];
          NSUInteger bi = [[m objectForKey:@"begin_shape_index"] unsignedIntValue];
          NSUInteger ei = [[m objectForKey:@"end_shape_index"] unsignedIntValue];
          if (bi < np) s->coord = p[bi];
          s->shapeBegin = base + bi; s->shapeEnd = base + ei;
          /* skip intermediate "arrive" of multi-leg trips except the last */
          [r->steps addObject:s];
          NSArray *names = [m objectForKey:@"street_names"];
          if ([names count] && s->distance > 0)
            {
              NSString *n = [names objectAtIndex:0];
              double v = [[nameLen objectForKey:n] doubleValue] + s->distance;
              [nameLen setObject:[NSNumber numberWithDouble:v] forKey:n];
            }
        }
      [r->legEnds addObject:[NSNumber numberWithUnsignedInteger:[all length] / sizeof(MPCoord)]];
    }
  r->shape = [all copy];
  /* "via": the two streets with the longest share */
  NSArray *sorted = [nameLen keysSortedByValueUsingSelector:@selector(compare:)];
  if ([sorted count] >= 2)
    r->summary = [[NSString stringWithFormat:@"via %@ and %@", [sorted lastObject],
                            [sorted objectAtIndex:[sorted count] - 2]] retain];
  else if ([sorted count])
    r->summary = [[NSString stringWithFormat:@"via %@", [sorted lastObject]] retain];
  else
    r->summary = @"";
  return r;
}

- (void)routeDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  id t = [c objectForKey:@"t"];
  SEL a = NSSelectorFromString([c objectForKey:@"a"]);
  MPTravelMode mode = [[c objectForKey:@"mode"] intValue];
  if (r == currentReq) { [currentReq release]; currentReq = nil; }
  NSDictionary *j = nil;
  if ([r data])
    j = [NSJSONSerialization JSONObjectWithData:[r data] options:0 error:NULL];
  if (![j isKindOfClass:[NSDictionary class]] || ![j objectForKey:@"trip"])
    {
      NSString *err = [j isKindOfClass:[NSDictionary class]] ? [j objectForKey:@"error"] : nil;
      if (!err) err = [r error] ? [r error] : @"The routing service did not answer.";
      if ([err rangeOfString:@"No path"].location != NSNotFound
          || [err rangeOfString:@"No suitable edges"].location != NSNotFound)
        err = @"No route found between these places.";
      [t performSelector:a withObject:err];
      return;
    }
  NSMutableArray *routes = [NSMutableArray array];
  [routes addObject:parseTrip([j objectForKey:@"trip"], mode)];
  NSEnumerator *e = [[j objectForKey:@"alternates"] objectEnumerator];
  NSDictionary *alt;
  while ((alt = [e nextObject]))
    if ([alt objectForKey:@"trip"]) [routes addObject:parseTrip([alt objectForKey:@"trip"], mode)];
  [t performSelector:a withObject:routes];
}

- (void)route:(NSArray *)wps mode:(MPTravelMode)m target:(id)t action:(SEL)a
{
  [self cancel];
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSMutableArray *locs = [NSMutableArray array];
  NSEnumerator *e = [wps objectEnumerator];
  MPPlace *p;
  while ((p = [e nextObject]))
    [locs addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                    [NSNumber numberWithDouble:p->coord.lat], @"lat",
                                    [NSNumber numberWithDouble:p->coord.lon], @"lon", nil]];
  NSString *costing = m == MPModeWalk ? @"pedestrian" : m == MPModeCycle ? @"bicycle" : @"auto";
  NSMutableDictionary *co = [NSMutableDictionary dictionary];
  if (m == MPModeDrive)
    {
      if ([ud boolForKey:@"MPAvoidTolls"]) [co setObject:[NSNumber numberWithDouble:0] forKey:@"use_tolls"];
      if ([ud boolForKey:@"MPAvoidHighways"]) [co setObject:[NSNumber numberWithDouble:0] forKey:@"use_highways"];
    }
  if ([ud boolForKey:@"MPAvoidFerries"]) [co setObject:[NSNumber numberWithDouble:0] forKey:@"use_ferry"];
  if (m == MPModeCycle)
    [co setObject:[NSNumber numberWithDouble:[ud boolForKey:@"MPAvoidHills"] ? 0.1 : 0.5] forKey:@"use_hills"];
  if (m == MPModeWalk && [ud boolForKey:@"MPAvoidHills"])
    [co setObject:[NSNumber numberWithDouble:0.1] forKey:@"use_hills"];
  NSMutableDictionary *req = [NSMutableDictionary dictionary];
  [req setObject:locs forKey:@"locations"];
  [req setObject:costing forKey:@"costing"];
  [req setObject:[NSDictionary dictionaryWithObject:co forKey:costing] forKey:@"costing_options"];
  [req setObject:[NSDictionary dictionaryWithObjectsAndKeys:
                                 MPUseMetric() ? @"kilometers" : @"miles", @"units",
                                 valhallaLanguage(), @"language", nil]
          forKey:@"directions_options"];
  if ([locs count] == 2) [req setObject:[NSNumber numberWithInt:2] forKey:@"alternates"];
  NSData *body = [NSJSONSerialization dataWithJSONObject:req options:0 error:NULL];
  NSMutableDictionary *c = [NSMutableDictionary dictionary];
  [c setObject:t forKey:@"t"];
  [c setObject:NSStringFromSelector(a) forKey:@"a"];
  [c setObject:[NSNumber numberWithInt:m] forKey:@"mode"];
  currentReq = [[[MPNet shared] post:@"https://valhalla1.openstreetmap.de/route"
                                body:[[[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] autorelease]
                         contentType:@"application/json" target:self action:@selector(routeDone:)
                            userInfo:c] retain];
  /* Valhalla returns HTTP 400 with a JSON error; MPNet keeps no data for non-2xx,
     so routeDone falls back to the curl/HTTP error text in that case. */
}

- (void)heightDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  MPRoute *rt = [c objectForKey:@"route"];
  NSArray *h = [[r JSON] objectForKey:@"height"];
  if ([h count] > 1)
    {
      NSMutableData *d = [NSMutableData data];
      double up = 0, down = 0, prev = 0;
      NSUInteger i;
      BOOL havePrev = NO;
      for (i = 0; i < [h count]; i++)
        {
          id v = [h objectAtIndex:i];
          if (v == [NSNull null]) continue;
          double z = [v doubleValue];
          [d appendBytes:&z length:sizeof z];
          if (havePrev) { if (z > prev) up += z - prev; else down += prev - z; }
          prev = z; havePrev = YES;
        }
      rt->ascent = up; rt->descent = down;
      [rt->elevations release]; rt->elevations = [d copy];
    }
  id t = [c objectForKey:@"t"];
  [t performSelector:NSSelectorFromString([c objectForKey:@"a"]) withObject:rt];
}

- (void)elevationFor:(MPRoute *)rt target:(id)t action:(SEL)a
{
  /* resample the shape to at most ~300 points */
  NSUInteger n = [rt pointCount], step = MAX(1, n / 300), i;
  const MPCoord *p = [rt points];
  NSMutableArray *sh = [NSMutableArray array];
  for (i = 0; i < n; i += step)
    [sh addObject:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithDouble:p[i].lat], @"lat",
                                [NSNumber numberWithDouble:p[i].lon], @"lon", nil]];
  if (n && (n - 1) % step)
    [sh addObject:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithDouble:p[n - 1].lat], @"lat",
                                [NSNumber numberWithDouble:p[n - 1].lon], @"lon", nil]];
  NSDictionary *req = [NSDictionary dictionaryWithObjectsAndKeys:sh, @"shape", nil];
  NSData *body = [NSJSONSerialization dataWithJSONObject:req options:0 error:NULL];
  NSMutableDictionary *c = [NSMutableDictionary dictionary];
  [c setObject:t forKey:@"t"]; [c setObject:NSStringFromSelector(a) forKey:@"a"];
  [c setObject:rt forKey:@"route"];
  [[MPNet shared] post:@"https://valhalla1.openstreetmap.de/height"
                  body:[[[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] autorelease]
           contentType:@"application/json" target:self action:@selector(heightDone:) userInfo:c];
}
@end
