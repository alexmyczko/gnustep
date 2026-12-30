#import "MPServices.h"
#import "MPNet.h"
#import "MPPlace.h"

const MPCategoryDef MPCategories[] = {
  {"restaurants", "Restaurants", "cutlery", 0xDB8838, "[\"amenity\"~\"^(restaurant|fast_food|food_court)$\"]"},
  {"coffee", "Coffee", "cup", 0x947A5C, "[\"amenity\"=\"cafe\"]"},
  {"bars", "Bars", "wineglass", 0xDB8838, "[\"amenity\"~\"^(bar|pub|biergarten)$\"]"},
  {"groceries", "Groceries", "cart", 0xD2A02A, "[\"shop\"~\"^(supermarket|convenience|greengrocer|bakery)$\"]"},
  {"fuel", "Fuel", "fuel", 0x3F72D4, "[\"amenity\"=\"fuel\"]"},
  {"charging", "EV Chargers", "charger", 0x3AA266, "[\"amenity\"=\"charging_station\"]"},
  {"parking", "Parking", "parking", 0x3F72D4, "[\"amenity\"=\"parking\"][\"access\"!=\"private\"]"},
  {"hotels", "Hotels", "bed", 0x8F63BF, "[\"tourism\"~\"^(hotel|hostel|guest_house|motel)$\"]"},
  {"attractions", "Attractions", "star-solid", 0xC94A6B, "[\"tourism\"~\"^(attraction|museum|viewpoint|gallery|zoo|theme_park)$\"]"},
  {"parks", "Parks", "tree", 0x3FA46A, "[\"leisure\"~\"^(park|garden|nature_reserve)$\"]"},
  {"hospitals", "Hospitals", "cross", 0xD4473C, "[\"amenity\"~\"^(hospital|clinic)$\"]"},
  {"pharmacies", "Pharmacies", "pill", 0xD4473C, "[\"amenity\"=\"pharmacy\"]"},
  {"atms", "ATMs & Banks", "banknote", 0x7F868E, "[\"amenity\"~\"^(atm|bank)$\"]"},
  {"transit", "Transit", "train", 0x3F72D4, "[\"railway\"~\"^(station|halt|tram_stop)$\"]"},
  {"shopping", "Shopping", "bag", 0xD2A02A, "[\"shop\"~\"^(mall|department_store|clothes|shoes|gift|books|electronics)$\"]"},
  {"fitness", "Fitness", "dumbbell", 0x3794A8, "[\"leisure\"~\"^(fitness_centre|sports_centre|swimming_pool)$\"]"},
};
const int MPCategoryCount = sizeof MPCategories / sizeof MPCategories[0];

static NSString *photonLang(void)
{
  NSString *l = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLanguage"];
  if (!l) l = @"en";
  if ([[NSArray arrayWithObjects:@"en", @"de", @"fr", @"it", nil] containsObject:l]) return l;
  return @"default";
}

@implementation MPServices

+ (MPServices *)shared
{
  static MPServices *s;
  if (!s) s = [MPServices new];
  return s;
}

static NSMutableDictionary *ctx(id t, SEL a, id extra)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  if (t) [d setObject:t forKey:@"t"];
  [d setObject:NSStringFromSelector(a) forKey:@"a"];
  if (extra) [d setObject:extra forKey:@"x"];
  return d;
}

static void reply(NSDictionary *c, id result)
{
  id t = [c objectForKey:@"t"];
  SEL a = NSSelectorFromString([c objectForKey:@"a"]);
  if (t && a) [t performSelector:a withObject:result];
}

- (void)cancelSearches
{
  [lastAutocomplete cancel]; [lastSearch cancel]; [lastNearby cancel];
}

+ (int)categoryIndexForQuery:(NSString *)q
{
  NSString *l = [[q lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  static const char *syn[][2] = {
    {"restaurant", "restaurants"}, {"restaurants", "restaurants"}, {"food", "restaurants"},
    {"coffee", "coffee"}, {"cafe", "coffee"}, {"café", "coffee"}, {"cafes", "coffee"},
    {"bar", "bars"}, {"bars", "bars"}, {"pub", "bars"}, {"pubs", "bars"},
    {"groceries", "groceries"}, {"supermarket", "groceries"}, {"supermarkets", "groceries"},
    {"fuel", "fuel"}, {"gas", "fuel"}, {"gas station", "fuel"}, {"petrol", "fuel"},
    {"ev charger", "charging"}, {"ev chargers", "charging"}, {"charging", "charging"},
    {"parking", "parking"}, {"hotel", "hotels"}, {"hotels", "hotels"},
    {"attractions", "attractions"}, {"museums", "attractions"}, {"park", "parks"}, {"parks", "parks"},
    {"hospital", "hospitals"}, {"hospitals", "hospitals"}, {"pharmacy", "pharmacies"},
    {"pharmacies", "pharmacies"}, {"atm", "atms"}, {"atms", "atms"}, {"bank", "atms"},
    {"transit", "transit"}, {"train station", "transit"}, {"shopping", "shopping"},
    {"gym", "fitness"}, {"fitness", "fitness"}, {NULL, NULL}
  };
  int i, j;
  for (i = 0; syn[i][0]; i++)
    if ([l isEqualToString:[NSString stringWithUTF8String:syn[i][0]]])
      for (j = 0; j < MPCategoryCount; j++)
        if (!strcmp(MPCategories[j].ident, syn[i][1])) return j;
  return -1;
}

/* -------- Photon -------- */

- (NSString *)photonURL:(NSString *)q near:(MPCoord)c zoom:(double)z limit:(int)n
{
  NSMutableString *u = [NSMutableString stringWithFormat:@"https://photon.komoot.io/api/?q=%@&limit=%d",
                                        MPURLEncode(q), n];
  NSString *l = photonLang();
  if (![l isEqual:@"default"]) [u appendFormat:@"&lang=%@", l];
  if (z > 3)
    [u appendFormat:@"&lat=%.5f&lon=%.5f&zoom=%d&location_bias_scale=0.3", c.lat, c.lon, (int)MIN(z, 16)];
  return u;
}

- (void)photonDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  NSDictionary *j = [r JSON];
  if (![j isKindOfClass:[NSDictionary class]]) { reply(c, nil); return; }
  NSMutableArray *res = [NSMutableArray array];
  NSEnumerator *e = [[j objectForKey:@"features"] objectEnumerator];
  NSDictionary *f;
  while ((f = [e nextObject]))
    {
      MPPlace *p = [MPPlace fromPhotonFeature:f];
      if (!p) continue;
      /* drop near-duplicates (same name within 50 m) */
      BOOL dup = NO;
      NSEnumerator *e2 = [res objectEnumerator]; MPPlace *q;
      while ((q = [e2 nextObject]))
        if ([[q title] isEqual:[p title]] && MPDistance(q->coord, p->coord) < 50) { dup = YES; break; }
      if (!dup) [res addObject:p];
    }
  reply(c, res);
}

static BOOL parseCoordQuery(NSString *q, MPCoord *c)
{
  NSString *s = [q stringByReplacingOccurrencesOfString:@";" withString:@","];
  NSArray *a = [s componentsSeparatedByString:@","];
  if ([a count] != 2)
    a = [[s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
          componentsSeparatedByString:@" "];
  if ([a count] != 2) return NO;
  NSScanner *s1 = [NSScanner scannerWithString:[a objectAtIndex:0]];
  NSScanner *s2 = [NSScanner scannerWithString:[a objectAtIndex:1]];
  double lat, lon;
  if (![s1 scanDouble:&lat] || ![s2 scanDouble:&lon] || ![s1 isAtEnd] || ![s2 isAtEnd]) return NO;
  if (fabs(lat) > 90 || fabs(lon) > 180) return NO;
  *c = MPCoordMake(lat, lon);
  return YES;
}

- (void)autocomplete:(NSString *)q near:(MPCoord)c zoom:(double)z target:(id)t action:(SEL)a
{
  [lastAutocomplete cancel];
  [lastAutocomplete release]; lastAutocomplete = nil;
  MPCoord pc;
  if (parseCoordQuery(q, &pc))
    {
      [t performSelector:a withObject:[NSArray arrayWithObject:[MPPlace pinAt:pc]]];
      return;
    }
  lastAutocomplete = [[[MPNet shared] get:[self photonURL:q near:c zoom:z limit:8] target:self
                                   action:@selector(photonDone:) userInfo:ctx(t, a, nil)] retain];
}

- (void)search:(NSString *)q near:(MPCoord)c zoom:(double)z target:(id)t action:(SEL)a
{
  [lastSearch cancel];
  [lastSearch release]; lastSearch = nil;
  MPCoord pc;
  if (parseCoordQuery(q, &pc))
    {
      [t performSelector:a withObject:[NSArray arrayWithObject:[MPPlace pinAt:pc]]];
      return;
    }
  lastSearch = [[[MPNet shared] get:[self photonURL:q near:c zoom:z limit:25] target:self
                             action:@selector(photonDone:) userInfo:ctx(t, a, nil)] retain];
}

/* -------- Nominatim -------- */

- (void)reverseDone:(MPRequest *)r
{
  NSDictionary *j = [r JSON];
  MPPlace *p = nil;
  if ([j isKindOfClass:[NSDictionary class]] && ![j objectForKey:@"error"])
    p = [MPPlace fromNominatim:j];
  reply([r userInfo], p);
}

- (void)reverse:(MPCoord)c target:(id)t action:(SEL)a
{
  NSString *u = [NSString stringWithFormat:
    @"https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=%.6f&lon=%.6f&zoom=18&addressdetails=1&extratags=1&namedetails=0",
    c.lat, c.lon];
  [[MPNet shared] get:u target:self action:@selector(reverseDone:) userInfo:ctx(t, a, nil)];
}

- (void)detailsDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  MPPlace *p = [c objectForKey:@"x"];
  NSArray *j = [r JSON];
  if ([j isKindOfClass:[NSArray class]] && [j count])
    {
      NSDictionary *d = [j objectAtIndex:0];
      MPPlace *n = [MPPlace fromNominatim:d];
      [p mergeTags:n->tags];
      if ([n->address length] && (![p->address length] || p->kind == MPPlacePOI))
        { [p->address release]; p->address = [n->address retain]; }
      if (n->addressParts) { [p->addressParts release]; p->addressParts = [n->addressParts retain]; }
      if (!p->category && n->category)
        { p->category = [n->category retain]; [p->glyph release]; p->glyph = [n->glyph retain];
          [p->color release]; p->color = [n->color retain]; }
    }
  p->detailsLoaded = YES;
  reply(c, p);
}

- (void)details:(MPPlace *)p target:(id)t action:(SEL)a
{
  NSString *k = [p osmKey];
  if (!k) { p->detailsLoaded = YES; [t performSelector:a withObject:p]; return; }
  NSString *u = [NSString stringWithFormat:
    @"https://nominatim.openstreetmap.org/lookup?osm_ids=%@&format=jsonv2&extratags=1&addressdetails=1", k];
  [[MPNet shared] get:u target:self action:@selector(detailsDone:) userInfo:ctx(t, a, p)];
}

/* -------- Overpass -------- */

- (void)nearbyDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  NSDictionary *j = [r JSON];
  if (![j isKindOfClass:[NSDictionary class]]) { reply(c, nil); return; }
  NSArray *center = [c objectForKey:@"x"];
  MPCoord ce = MPCoordMake([[center objectAtIndex:0] doubleValue], [[center objectAtIndex:1] doubleValue]);
  NSMutableArray *res = [NSMutableArray array];
  NSEnumerator *e = [[j objectForKey:@"elements"] objectEnumerator];
  NSDictionary *el;
  while ((el = [e nextObject]))
    {
      MPPlace *p = [MPPlace fromOverpass:el];
      if (p) [res addObject:p];
    }
  /* sort by distance */
  NSUInteger n = [res count], i, k;
  for (i = 1; i < n; i++)
    for (k = i; k > 0; k--)
      {
        MPPlace *a = [res objectAtIndex:k - 1], *b = [res objectAtIndex:k];
        if (MPDistance(a->coord, ce) > MPDistance(b->coord, ce))
          [res exchangeObjectAtIndex:k - 1 withObjectAtIndex:k];
        else break;
      }
  if ([res count] > 60) [res removeObjectsInRange:NSMakeRange(60, [res count] - 60)];
  reply(c, res);
}

- (void)nearbyQuery:(NSString *)filter min:(MPCoord)mn max:(MPCoord)mx center:(MPCoord)c
             target:(id)t action:(SEL)a
{
  [lastNearby cancel];
  [lastNearby release];
  /* keep the area reasonable */
  double maxSpan = 0.25;
  if (mx.lat - mn.lat > maxSpan || mx.lon - mn.lon > maxSpan * 1.6)
    {
      mn = MPCoordMake(c.lat - maxSpan / 2, c.lon - maxSpan * 0.8);
      mx = MPCoordMake(c.lat + maxSpan / 2, c.lon + maxSpan * 0.8);
    }
  NSString *bbox = [NSString stringWithFormat:@"%.5f,%.5f,%.5f,%.5f", mn.lat, mn.lon, mx.lat, mx.lon];
  NSString *q = [NSString stringWithFormat:
    @"[out:json][timeout:20];(nwr%@[\"name\"](%@););out center tags 300;", filter, bbox];
  NSArray *center = [NSArray arrayWithObjects:[NSNumber numberWithDouble:c.lat],
                             [NSNumber numberWithDouble:c.lon], nil];
  lastNearby = [[[MPNet shared] post:@"https://overpass-api.de/api/interpreter"
                                body:[@"data=" stringByAppendingString:MPURLEncode(q)]
                         contentType:@"application/x-www-form-urlencoded"
                              target:self action:@selector(nearbyDone:)
                            userInfo:ctx(t, a, center)] retain];
}

- (void)nearby:(int)ci min:(MPCoord)mn max:(MPCoord)mx center:(MPCoord)c target:(id)t action:(SEL)a
{
  if (ci < 0 || ci >= MPCategoryCount) { [t performSelector:a withObject:nil]; return; }
  [self nearbyQuery:[NSString stringWithUTF8String:MPCategories[ci].query] min:mn max:mx center:c
             target:t action:a];
}

/* -------- Wikipedia -------- */

- (void)wikiImageDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  MPPlace *p = [c objectForKey:@"x"];
  if ([r ok])
    {
      NSImage *img = [[[NSImage alloc] initWithData:[r data]] autorelease];
      if (img) { [p->wikiImage release]; p->wikiImage = [img retain]; }
    }
  reply(c, p);
}

- (void)wikiSummaryDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  MPPlace *p = [c objectForKey:@"x"];
  NSDictionary *j = [r JSON];
  if (![j isKindOfClass:[NSDictionary class]] || [[j objectForKey:@"type"] isEqual:@"disambiguation"])
    { reply(c, p); return; }
  NSString *ex = [j objectForKey:@"extract"];
  if ([ex length]) { [p->wikiExtract release]; p->wikiExtract = [ex copy]; }
  NSString *url = [[[j objectForKey:@"content_urls"] objectForKey:@"desktop"] objectForKey:@"page"];
  if (url) { [p->wikiURL release]; p->wikiURL = [url copy]; }
  NSString *img = [[j objectForKey:@"thumbnail"] objectForKey:@"source"];
  if (img)
    [[MPNet shared] get:img target:self action:@selector(wikiImageDone:) userInfo:c];
  else
    reply(c, p);
}

- (void)fetchSummary:(NSString *)lang title:(NSString *)title ctx:(NSDictionary *)c
{
  NSString *u = [NSString stringWithFormat:@"https://%@.wikipedia.org/api/rest_v1/page/summary/%@", lang,
                          MPURLEncode([title stringByReplacingOccurrencesOfString:@" " withString:@"_"])];
  [[MPNet shared] get:u target:self action:@selector(wikiSummaryDone:) userInfo:c];
}

- (void)wikidataDone:(MPRequest *)r
{
  NSDictionary *c = [r userInfo];
  MPPlace *p = [c objectForKey:@"x"];
  NSDictionary *ents = [[r JSON] objectForKey:@"entities"];
  NSDictionary *ent = [[ents allValues] lastObject];
  NSDictionary *links = [ent objectForKey:@"sitelinks"];
  NSString *lang = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLanguage"];
  if (!lang) lang = @"en";
  NSArray *prefs = [NSArray arrayWithObjects:lang, @"en", nil];
  NSEnumerator *e = [prefs objectEnumerator];
  NSString *l;
  while ((l = [e nextObject]))
    {
      NSDictionary *sl = [links objectForKey:[l stringByAppendingString:@"wiki"]];
      if (sl) { [self fetchSummary:l title:[sl objectForKey:@"title"] ctx:c]; return; }
    }
  NSString *k;
  e = [links keyEnumerator];
  while ((k = [e nextObject]))
    if ([k hasSuffix:@"wiki"] && [k length] <= 7 && ![k hasPrefix:@"commons"])
      { [self fetchSummary:[k substringToIndex:[k length] - 4] title:[[links objectForKey:k] objectForKey:@"title"] ctx:c]; return; }
  reply(c, p);
}

- (void)wikipedia:(MPPlace *)p target:(id)t action:(SEL)a
{
  NSDictionary *c = ctx(t, a, p);
  NSString *w = [p tag:@"wikipedia"], *wd = [p tag:@"wikidata"];
  NSString *lang = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLanguage"];
  if (!lang) lang = @"en";
  if (wd && (!w || ![w hasPrefix:[lang stringByAppendingString:@":"]]))
    {
      NSString *u = [NSString stringWithFormat:
        @"https://www.wikidata.org/w/api.php?action=wbgetentities&format=json&props=sitelinks&ids=%@", wd];
      [[MPNet shared] get:u target:self action:@selector(wikidataDone:) userInfo:c];
      return;
    }
  NSRange colon = [w rangeOfString:@":"];
  if (w && colon.location != NSNotFound && colon.location <= 3)
    { [self fetchSummary:[w substringToIndex:colon.location] title:[w substringFromIndex:colon.location + 1] ctx:c]; return; }
  [t performSelector:a withObject:p];
}

/* -------- IP location -------- */

- (void)locateDone:(MPRequest *)r
{
  NSDictionary *j = [r JSON];
  NSDictionary *c = [r userInfo];
  if ([j isKindOfClass:[NSDictionary class]] && [j objectForKey:@"latitude"])
    {
      reply(c, [NSDictionary dictionaryWithObjectsAndKeys:[j objectForKey:@"latitude"], @"lat",
                             [j objectForKey:@"longitude"], @"lon",
                             [j objectForKey:@"city"] ? [j objectForKey:@"city"] : @"", @"city", nil]);
      return;
    }
  if (![[c objectForKey:@"x"] isEqual:@"2"])
    {
      NSMutableDictionary *c2 = [[c mutableCopy] autorelease];
      [c2 setObject:@"2" forKey:@"x"];
      [[MPNet shared] get:@"https://ipapi.co/json/" target:self action:@selector(locateDone:) userInfo:c2];
      return;
    }
  reply(c, nil);
}

- (void)locate:(id)t action:(SEL)a
{
  [[MPNet shared] get:@"https://ipwho.is/" target:self action:@selector(locateDone:) userInfo:ctx(t, a, @"1")];
}
@end

