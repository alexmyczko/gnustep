#import "MPPlace.h"
#import "MPUI.h"
#import "MPGlyphs.h"

typedef struct { const char *k, *v, *label, *glyph; unsigned int color; } Cat;

#define FOOD 0xDB8838
#define DRINK 0xDB8838
#define SHOP 0xD2A02A
#define HOTEL 0x8F63BF
#define HEALTH 0xD4473C
#define TRANS 0x3F72D4
#define PARK 0x3FA46A
#define CULT 0xC94A6B
#define EDU 0x947A5C
#define SERV 0x7F868E
#define FIT 0x3794A8

static const Cat cats[] = {
  {"amenity", "restaurant", "Restaurant", "cutlery", FOOD},
  {"amenity", "fast_food", "Fast Food", "cutlery", FOOD},
  {"amenity", "food_court", "Food Court", "cutlery", FOOD},
  {"amenity", "cafe", "Café", "cup", FOOD},
  {"amenity", "ice_cream", "Ice Cream", "cup", CULT},
  {"amenity", "bar", "Bar", "wineglass", DRINK},
  {"amenity", "pub", "Pub", "wineglass", DRINK},
  {"amenity", "biergarten", "Beer Garden", "wineglass", DRINK},
  {"amenity", "nightclub", "Nightclub", "music", CULT},
  {"shop", "bakery", "Bakery", "cup", FOOD},
  {"shop", "supermarket", "Supermarket", "cart", SHOP},
  {"shop", "convenience", "Convenience Store", "basket", SHOP},
  {"shop", "greengrocer", "Greengrocer", "basket", SHOP},
  {"shop", "butcher", "Butcher", "basket", SHOP},
  {"shop", "clothes", "Clothing Store", "tshirt", SHOP},
  {"shop", "shoes", "Shoe Store", "bag", SHOP},
  {"shop", "gift", "Gift Shop", "gift", SHOP},
  {"shop", "books", "Bookstore", "book", SHOP},
  {"shop", "mall", "Shopping Centre", "bag", SHOP},
  {"shop", "department_store", "Department Store", "bag", SHOP},
  {"shop", "hairdresser", "Hairdresser", "scissors", CULT},
  {"shop", "car_repair", "Car Repair", "wrench", SERV},
  {"shop", "bicycle", "Bike Shop", "bike", SHOP},
  {"shop", "electronics", "Electronics", "bag", SHOP},
  {"shop", "chemist", "Drugstore", "pill", SHOP},
  {"shop", "kiosk", "Kiosk", "basket", SHOP},
  {"shop", "*", "Shop", "bag", SHOP},
  {"tourism", "hotel", "Hotel", "bed", HOTEL},
  {"tourism", "hostel", "Hostel", "bed", HOTEL},
  {"tourism", "motel", "Motel", "bed", HOTEL},
  {"tourism", "guest_house", "Guest House", "bed", HOTEL},
  {"tourism", "apartment", "Holiday Apartment", "bed", HOTEL},
  {"tourism", "camp_site", "Campsite", "tree", PARK},
  {"tourism", "museum", "Museum", "museum", CULT},
  {"tourism", "gallery", "Gallery", "museum", CULT},
  {"tourism", "attraction", "Attraction", "star-solid", CULT},
  {"tourism", "viewpoint", "Viewpoint", "binoculars", PARK},
  {"tourism", "zoo", "Zoo", "paw", PARK},
  {"tourism", "theme_park", "Theme Park", "ticket", CULT},
  {"tourism", "artwork", "Artwork", "camera", CULT},
  {"tourism", "information", "Tourist Information", "info", TRANS},
  {"historic", "*", "Historic Site", "museum", EDU},
  {"amenity", "hospital", "Hospital", "cross", HEALTH},
  {"amenity", "clinic", "Clinic", "medkit", HEALTH},
  {"amenity", "doctors", "Doctor", "medkit", HEALTH},
  {"amenity", "dentist", "Dentist", "medkit", HEALTH},
  {"amenity", "pharmacy", "Pharmacy", "pill", HEALTH},
  {"amenity", "veterinary", "Veterinarian", "paw", HEALTH},
  {"healthcare", "*", "Health Care", "medkit", HEALTH},
  {"amenity", "parking", "Parking", "parking", TRANS},
  {"amenity", "bicycle_parking", "Bike Parking", "bike-parking", TRANS},
  {"amenity", "fuel", "Petrol Station", "fuel", TRANS},
  {"amenity", "charging_station", "EV Charger", "charger", 0x3AA266},
  {"amenity", "car_rental", "Car Rental", "car", TRANS},
  {"amenity", "bicycle_rental", "Bike Rental", "bike", TRANS},
  {"amenity", "bus_station", "Bus Station", "bus", TRANS},
  {"amenity", "ferry_terminal", "Ferry Terminal", "ship", TRANS},
  {"amenity", "taxi", "Taxi Stand", "car", TRANS},
  {"highway", "bus_stop", "Bus Stop", "bus", TRANS},
  {"railway", "station", "Train Station", "train", TRANS},
  {"railway", "halt", "Train Stop", "train", TRANS},
  {"railway", "tram_stop", "Tram Stop", "tram", TRANS},
  {"railway", "subway_entrance", "Subway Entrance", "train", TRANS},
  {"public_transport", "station", "Station", "train", TRANS},
  {"aeroway", "aerodrome", "Airport", "airplane", TRANS},
  {"aeroway", "terminal", "Airport Terminal", "airplane", TRANS},
  {"leisure", "park", "Park", "tree", PARK},
  {"leisure", "garden", "Garden", "tree", PARK},
  {"leisure", "playground", "Playground", "tree", PARK},
  {"leisure", "nature_reserve", "Nature Reserve", "tree", PARK},
  {"leisure", "fitness_centre", "Gym", "dumbbell", FIT},
  {"leisure", "sports_centre", "Sports Centre", "dumbbell", FIT},
  {"leisure", "stadium", "Stadium", "ticket", FIT},
  {"leisure", "swimming_pool", "Swimming Pool", "drop", FIT},
  {"leisure", "pitch", "Sports Pitch", "dumbbell", FIT},
  {"natural", "peak", "Mountain Peak", "mountain", EDU},
  {"natural", "water", "Water", "drop", TRANS},
  {"natural", "beach", "Beach", "sun", 0xE2A63A},
  {"natural", "wood", "Wood", "tree", PARK},
  {"landuse", "forest", "Forest", "tree", PARK},
  {"amenity", "cinema", "Cinema", "ticket", CULT},
  {"amenity", "theatre", "Theatre", "ticket", CULT},
  {"amenity", "arts_centre", "Arts Centre", "museum", CULT},
  {"amenity", "school", "School", "graduationcap", EDU},
  {"amenity", "university", "University", "graduationcap", EDU},
  {"amenity", "college", "College", "graduationcap", EDU},
  {"amenity", "kindergarten", "Kindergarten", "graduationcap", EDU},
  {"amenity", "library", "Library", "book", EDU},
  {"amenity", "place_of_worship", "Place of Worship", "church", SERV},
  {"amenity", "post_office", "Post Office", "envelope", SERV},
  {"amenity", "police", "Police", "shield", TRANS},
  {"amenity", "fire_station", "Fire Station", "shield", HEALTH},
  {"amenity", "townhall", "Town Hall", "building", SERV},
  {"amenity", "bank", "Bank", "banknote", SERV},
  {"amenity", "atm", "ATM", "banknote", SERV},
  {"amenity", "toilets", "Toilets", "toilet", SERV},
  {"amenity", "drinking_water", "Drinking Water", "drop", TRANS},
  {"office", "*", "Office", "briefcase", SERV},
  {"craft", "*", "Craft", "wrench", SERV},
  {"building", "*", "Building", "building", SERV},
  {"place", "city", "City", "building", SERV},
  {"place", "town", "Town", "building", SERV},
  {"place", "village", "Village", "house", SERV},
  {"place", "hamlet", "Hamlet", "house", SERV},
  {"place", "suburb", "Neighbourhood", "building", SERV},
  {"place", "neighbourhood", "Neighbourhood", "building", SERV},
  {"place", "quarter", "Neighbourhood", "building", SERV},
  {"place", "country", "Country", "globe", SERV},
  {"place", "state", "Region", "map", SERV},
  {"place", "island", "Island", "map", PARK},
  {"place", "*", "Place", "poi", SERV},
  {"boundary", "*", "Area", "map", SERV},
  {"highway", "*", "Road", "directions", SERV},
  {"amenity", "*", "Amenity", "poi", SERV},
  {"tourism", "*", "Tourism", "camera", CULT},
  {"leisure", "*", "Leisure", "tree", PARK},
  {NULL, NULL, NULL, NULL, 0}
};

static NSString *humanize(NSString *v)
{
  NSString *s = [v stringByReplacingOccurrencesOfString:@"_" withString:@" "];
  if (![s length]) return s;
  return [[[s substringToIndex:1] uppercaseString] stringByAppendingString:[s substringFromIndex:1]];
}

@implementation MPPlace

+ (BOOL)categoryForKey:(NSString *)k value:(NSString *)v label:(NSString **)l
                 glyph:(NSString **)g color:(NSColor **)c
{
  const Cat *p;
  const char *ks = [k UTF8String], *vs = [v UTF8String];
  if (!ks || !vs) return NO;
  for (p = cats; p->k; p++)
    if (!strcmp(p->k, ks) && (!strcmp(p->v, vs) || !strcmp(p->v, "*")))
      {
        if (l) *l = !strcmp(p->v, "*") && strcmp(vs, "yes") ? humanize(v)
          : [NSString stringWithUTF8String:p->label];
        if (g) *g = [NSString stringWithUTF8String:p->glyph];
        if (c) *c = MPHex(p->color);
        return YES;
      }
  return NO;
}

- (id)init
{
  if ((self = [super init]))
    {
      tags = [NSMutableDictionary new];
      glyph = [@"poi" retain];
      color = [MPHex(0x7F868E) retain];
      kind = MPPlacePOI;
    }
  return self;
}

- (void)dealloc
{
  [name release]; [address release]; [category release]; [glyph release]; [color release];
  [osmType release]; [tags release]; [addressParts release]; [query release];
  [wikiExtract release]; [wikiImage release]; [wikiURL release]; [userNote release];
  [super dealloc];
}

- (void)setName:(NSString *)n { [name autorelease]; name = [n copy]; }
- (void)setAddress:(NSString *)a { [address autorelease]; address = [a copy]; }

- (void)applyCategoryFromKey:(NSString *)k value:(NSString *)v
{
  NSString *l = nil, *g = nil; NSColor *c = nil;
  if ([MPPlace categoryForKey:k value:v label:&l glyph:&g color:&c])
    {
      [category release]; category = [l retain];
      [glyph release]; glyph = [g retain];
      [color release]; color = [c retain];
      if ([k isEqualToString:@"place"] || [k isEqualToString:@"boundary"])
        kind = MPPlaceArea;
      else if ([k isEqualToString:@"building"] || [k isEqualToString:@"highway"])
        kind = MPPlaceAddress;
    }
}

static NSArray *categoryKeys(void)
{
  static NSArray *a;
  if (!a) a = [[NSArray alloc] initWithObjects:@"amenity", @"shop", @"tourism", @"leisure",
                               @"historic", @"healthcare", @"railway", @"aeroway", @"public_transport",
                               @"natural", @"office", @"craft", @"place", @"highway", @"building",
                               @"landuse", @"boundary", nil];
  return a;
}

- (void)categoriseFromTags
{
  NSEnumerator *e = [categoryKeys() objectEnumerator];
  NSString *k;
  while ((k = [e nextObject]))
    {
      NSString *v = [tags objectForKey:k];
      if (v && [MPPlace categoryForKey:k value:v label:NULL glyph:NULL color:NULL])
        { [self applyCategoryFromKey:k value:v]; return; }
    }
}

+ (MPPlace *)placeWithName:(NSString *)n coord:(MPCoord)c
{
  MPPlace *p = [[MPPlace new] autorelease];
  [p setName:n]; p->coord = c;
  return p;
}

+ (MPPlace *)pinAt:(MPCoord)c
{
  MPPlace *p = [self placeWithName:@"Dropped Pin" coord:c];
  p->kind = MPPlacePin;
  [p->glyph release]; p->glyph = [@"pin" retain];
  [p->color release]; p->color = [MPHex(0xD4473C) retain];
  [p setAddress:MPFormatCoord(c)];
  return p;
}

static id S(id x) { return x ? x : @""; }

static NSString *joinNonEmpty(NSArray *parts, NSString *sep)
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [parts objectEnumerator];
  id s;
  while ((s = [e nextObject]))
    if ([s isKindOfClass:[NSString class]] && [s length] && ![a containsObject:s]) [a addObject:s];
  return [a componentsJoinedByString:sep];
}

+ (MPPlace *)fromPhotonFeature:(NSDictionary *)f
{
  NSDictionary *pr = [f objectForKey:@"properties"];
  NSArray *co = [[f objectForKey:@"geometry"] objectForKey:@"coordinates"];
  if ([co count] < 2) return nil;
  MPPlace *p = [[MPPlace new] autorelease];
  p->coord = MPCoordMake([[co objectAtIndex:1] doubleValue], [[co objectAtIndex:0] doubleValue]);
  NSString *street = [pr objectForKey:@"street"], *hn = [pr objectForKey:@"housenumber"];
  NSString *line1 = street ? (hn ? [NSString stringWithFormat:@"%@ %@", street, hn] : street) : nil;
  NSString *city = [pr objectForKey:@"city"];
  if (!city) city = [pr objectForKey:@"town"];
  if (!city) city = [pr objectForKey:@"village"];
  NSString *n = [pr objectForKey:@"name"];
  [p setName:n ? n : line1];
  [p setAddress:joinNonEmpty([NSArray arrayWithObjects:S(n ? line1 : nil), S(city),
                                      S([pr objectForKey:@"state"]),
                                      S([pr objectForKey:@"country"]), nil], @", ")];
  NSMutableDictionary *ap = [NSMutableDictionary dictionary];
  if (street) [ap setObject:street forKey:@"road"];
  if (hn) [ap setObject:hn forKey:@"house_number"];
  if (city) [ap setObject:city forKey:@"city"];
  if ([pr objectForKey:@"postcode"]) [ap setObject:[pr objectForKey:@"postcode"] forKey:@"postcode"];
  if ([pr objectForKey:@"country"]) [ap setObject:[pr objectForKey:@"country"] forKey:@"country"];
  p->addressParts = [ap retain];
  NSString *ot = [pr objectForKey:@"osm_type"];
  p->osmType = [ot copy];
  p->osmId = [[pr objectForKey:@"osm_id"] longLongValue];
  NSString *k = [pr objectForKey:@"osm_key"], *v = [pr objectForKey:@"osm_value"];
  if (k && v) { [p->tags setObject:v forKey:k]; [p applyCategoryFromKey:k value:v]; }
  if (!n && street) p->kind = MPPlaceAddress;
  if ([[pr objectForKey:@"type"] isEqualToString:@"house"] && !n) p->kind = MPPlaceAddress;
  NSArray *ext = [pr objectForKey:@"extent"];
  if ([ext count] == 4)
    {
      p->hasExtent = YES;
      p->extentMin = MPCoordMake([[ext objectAtIndex:3] doubleValue], [[ext objectAtIndex:0] doubleValue]);
      p->extentMax = MPCoordMake([[ext objectAtIndex:1] doubleValue], [[ext objectAtIndex:2] doubleValue]);
    }
  if (![p->name length]) [p setName:[p->address length] ? p->address : MPFormatCoord(p->coord)];
  return p;
}

+ (MPPlace *)fromNominatim:(NSDictionary *)d
{
  MPPlace *p = [[MPPlace new] autorelease];
  p->coord = MPCoordMake([[d objectForKey:@"lat"] doubleValue], [[d objectForKey:@"lon"] doubleValue]);
  NSDictionary *a = [d objectForKey:@"address"];
  p->addressParts = [a retain];
  NSString *road = [a objectForKey:@"road"];
  if (!road) road = [a objectForKey:@"pedestrian"];
  if (!road) road = [a objectForKey:@"square"];
  if (!road) road = [a objectForKey:@"footway"];
  NSString *hn = [a objectForKey:@"house_number"];
  NSString *line1 = road ? (hn ? [NSString stringWithFormat:@"%@ %@", road, hn] : road) : nil;
  NSString *city = [a objectForKey:@"city"];
  if (!city) city = [a objectForKey:@"town"];
  if (!city) city = [a objectForKey:@"village"];
  if (!city) city = [a objectForKey:@"municipality"];
  NSString *n = [d objectForKey:@"name"];
  if (![n length]) n = nil;
  [p setName:n ? n : (line1 ? line1 : [[[d objectForKey:@"display_name"] componentsSeparatedByString:@","] objectAtIndex:0])];
  NSString *pc = [a objectForKey:@"postcode"];
  NSString *cityLine = city ? (pc ? [NSString stringWithFormat:@"%@ %@", pc, city] : city) : nil;
  [p setAddress:joinNonEmpty([NSArray arrayWithObjects:S(n ? line1 : nil), S(cityLine),
                                      S([a objectForKey:@"country"]), nil], @", ")];
  NSString *ot = [d objectForKey:@"osm_type"];
  if ([ot length]) p->osmType = [[[ot substringToIndex:1] uppercaseString] retain];
  p->osmId = [[d objectForKey:@"osm_id"] longLongValue];
  NSString *k = [d objectForKey:@"category"], *v = [d objectForKey:@"type"];
  if (!k) k = [d objectForKey:@"class"];
  if (k && v) { [p->tags setObject:v forKey:k]; [p applyCategoryFromKey:k value:v]; }
  NSDictionary *x = [d objectForKey:@"extratags"];
  if ([x isKindOfClass:[NSDictionary class]]) [p->tags addEntriesFromDictionary:x];
  if (!n && line1) p->kind = MPPlaceAddress;
  NSArray *bb = [d objectForKey:@"boundingbox"];
  if ([bb count] == 4 && p->kind == MPPlaceArea)
    {
      p->hasExtent = YES;
      p->extentMin = MPCoordMake([[bb objectAtIndex:0] doubleValue], [[bb objectAtIndex:2] doubleValue]);
      p->extentMax = MPCoordMake([[bb objectAtIndex:1] doubleValue], [[bb objectAtIndex:3] doubleValue]);
    }
  return p;
}

+ (MPPlace *)fromOverpass:(NSDictionary *)el
{
  NSDictionary *t = [el objectForKey:@"tags"];
  double lat = [[el objectForKey:@"lat"] doubleValue], lon = [[el objectForKey:@"lon"] doubleValue];
  NSDictionary *c = [el objectForKey:@"center"];
  if (c) { lat = [[c objectForKey:@"lat"] doubleValue]; lon = [[c objectForKey:@"lon"] doubleValue]; }
  MPPlace *p = [[MPPlace new] autorelease];
  p->coord = MPCoordMake(lat, lon);
  [p->tags addEntriesFromDictionary:t];
  NSString *ty = [el objectForKey:@"type"];
  p->osmType = [[[ty substringToIndex:1] uppercaseString] retain];
  p->osmId = [[el objectForKey:@"id"] longLongValue];
  [p categoriseFromTags];
  NSString *n = [t objectForKey:@"name"];
  [p setName:n ? n : (p->category ? p->category : @"Unnamed")];
  NSString *street = [t objectForKey:@"addr:street"], *hn = [t objectForKey:@"addr:housenumber"];
  NSString *line1 = street ? (hn ? [NSString stringWithFormat:@"%@ %@", street, hn] : street) : nil;
  [p setAddress:joinNonEmpty([NSArray arrayWithObjects:S(line1),
                                      S([t objectForKey:@"addr:city"]), nil], @", ")];
  p->detailsLoaded = YES;
  return p;
}

- (void)mergeTags:(NSDictionary *)t
{
  if (![t isKindOfClass:[NSDictionary class]]) return;
  [tags addEntriesFromDictionary:t];
  if ([glyph isEqualToString:@"poi"]) [self categoriseFromTags];
}

- (NSString *)tag:(NSString *)k
{
  id v = [tags objectForKey:k];
  return [v isKindOfClass:[NSString class]] ? v : nil;
}

- (NSString *)name { return name; }
- (NSString *)title { return [name length] ? name : ([address length] ? address : @"Unknown Place"); }

- (NSString *)subtitle
{
  if (kind == MPPlacePin) return address;
  if (category && [address length] && kind == MPPlacePOI)
    return [NSString stringWithFormat:@"%@ · %@", category, address];
  if ([address length]) return address;
  return category ? category : @"";
}

- (NSString *)glyph { return glyph; }
- (NSColor *)color { return color; }
- (MPCoord)coord { return coord; }

- (NSString *)osmKey
{
  if (!osmType || !osmId) return nil;
  return [NSString stringWithFormat:@"%@%lld", osmType, osmId];
}

- (BOOL)isSameAs:(MPPlace *)o
{
  if (!o) return NO;
  if ([self osmKey] && [[self osmKey] isEqual:[o osmKey]]) return YES;
  return fabs(coord.lat - o->coord.lat) < 1e-6 && fabs(coord.lon - o->coord.lon) < 1e-6
    && [[self title] isEqual:[o title]];
}

- (NSString *)osmURL
{
  NSString *t = [osmType isEqual:@"N"] ? @"node" : [osmType isEqual:@"W"] ? @"way"
    : [osmType isEqual:@"R"] ? @"relation" : nil;
  if (t && osmId) return [NSString stringWithFormat:@"https://www.openstreetmap.org/%@/%lld", t, osmId];
  return [NSString stringWithFormat:@"https://www.openstreetmap.org/?mlat=%.6f&mlon=%.6f#map=17/%.6f/%.6f",
                   coord.lat, coord.lon, coord.lat, coord.lon];
}

- (NSString *)shareURL
{
  return [NSString stringWithFormat:@"https://www.openstreetmap.org/?mlat=%.6f&mlon=%.6f#map=17/%.6f/%.6f",
                   coord.lat, coord.lon, coord.lat, coord.lon];
}

- (NSDictionary *)plist
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  if (name) [d setObject:name forKey:@"name"];
  if (address) [d setObject:address forKey:@"address"];
  if (category) [d setObject:category forKey:@"category"];
  if (glyph) [d setObject:glyph forKey:@"glyph"];
  if (query) [d setObject:query forKey:@"query"];
  if (userNote) [d setObject:userNote forKey:@"note"];
  CGFloat r = 0, g = 0, b = 0, a = 1;
  [[color colorUsingColorSpaceName:NSCalibratedRGBColorSpace] getRed:&r green:&g blue:&b alpha:&a];
  [d setObject:[NSString stringWithFormat:@"%02X%02X%02X", (int)(r * 255), (int)(g * 255), (int)(b * 255)]
        forKey:@"color"];
  [d setObject:[NSString stringWithFormat:@"%.7f", coord.lat] forKey:@"lat"];
  [d setObject:[NSString stringWithFormat:@"%.7f", coord.lon] forKey:@"lon"];
  if (osmType) [d setObject:osmType forKey:@"osmType"];
  if (osmId) [d setObject:[NSString stringWithFormat:@"%lld", osmId] forKey:@"osmId"];
  [d setObject:[NSString stringWithFormat:@"%d", kind] forKey:@"kind"];
  if ([tags count]) [d setObject:tags forKey:@"tags"];
  if (hasExtent)
    [d setObject:[NSString stringWithFormat:@"%f %f %f %f", extentMin.lat, extentMin.lon,
                           extentMax.lat, extentMax.lon] forKey:@"extent"];
  return d;
}

+ (MPPlace *)fromPlist:(NSDictionary *)d
{
  MPPlace *p = [[MPPlace new] autorelease];
  [p setName:[d objectForKey:@"name"]];
  [p setAddress:[d objectForKey:@"address"]];
  p->category = [[d objectForKey:@"category"] retain];
  /* glyph names were renamed; keep the default glyph for names we no longer know */
  if ([d objectForKey:@"glyph"] && [MPGlyphs hasGlyph:[d objectForKey:@"glyph"]])
    { [p->glyph release]; p->glyph = [[d objectForKey:@"glyph"] retain]; }
  p->query = [[d objectForKey:@"query"] retain];
  p->userNote = [[d objectForKey:@"note"] retain];
  NSString *c = [d objectForKey:@"color"];
  if (c)
    {
      /* migrate colours saved by older versions to the current palette */
      static const unsigned legacy[][2] = {
        {0xFF8D28, FOOD}, {0xF5B700, SHOP}, {0xAF52DE, HOTEL}, {0xFF3B30, HEALTH}, {0x0A84FF, TRANS},
        {0x007AFF, TRANS}, {0x34C759, PARK}, {0x30C759, PARK}, {0xFF2D55, CULT}, {0xA2845E, EDU},
        {0x8E8E93, SERV}, {0x30B0C7, FIT}, {0xFFB800, 0xE2A63A}, {0x5E5CE6, 0x6461BE}, {0, 0} };
      unsigned v = 0, k;
      [[NSScanner scannerWithString:c] scanHexInt:&v];
      for (k = 0; legacy[k][0]; k++) if (legacy[k][0] == v) { v = legacy[k][1]; break; }
      [p->color release]; p->color = [MPHex(v) retain];
    }
  p->coord = MPCoordMake([[d objectForKey:@"lat"] doubleValue], [[d objectForKey:@"lon"] doubleValue]);
  p->osmType = [[d objectForKey:@"osmType"] retain];
  p->osmId = [[d objectForKey:@"osmId"] longLongValue];
  p->kind = [[d objectForKey:@"kind"] intValue];
  if ([d objectForKey:@"tags"]) [p->tags addEntriesFromDictionary:[d objectForKey:@"tags"]];
  NSString *ext = [d objectForKey:@"extent"];
  if (ext)
    {
      NSArray *a = [ext componentsSeparatedByString:@" "];
      if ([a count] == 4)
        {
          p->hasExtent = YES;
          p->extentMin = MPCoordMake([[a objectAtIndex:0] doubleValue], [[a objectAtIndex:1] doubleValue]);
          p->extentMax = MPCoordMake([[a objectAtIndex:2] doubleValue], [[a objectAtIndex:3] doubleValue]);
        }
    }
  return p;
}
@end

/* ---------------------------------------------------------------- */

@implementation MPOpeningHours

static int dayIndex(NSString *s)
{
  static NSArray *d;
  if (!d) d = [[NSArray alloc] initWithObjects:@"Mo", @"Tu", @"We", @"Th", @"Fr", @"Sa", @"Su", nil];
  NSUInteger i = [d indexOfObject:s];
  return i == NSNotFound ? -1 : (int)i;
}

static BOOL parseTime(NSString *s, int *m)
{
  NSArray *a = [s componentsSeparatedByString:@":"];
  if ([a count] != 2) return NO;
  int h = [[a objectAtIndex:0] intValue], mi = [[a objectAtIndex:1] intValue];
  if (h < 0 || h > 48 || mi < 0 || mi > 59) return NO;
  *m = h * 60 + mi;
  return YES;
}

- (void)dealloc
{
  int i;
  for (i = 0; i < 7; i++) [days[i] release];
  [raw release];
  [super dealloc];
}

+ (MPOpeningHours *)parse:(NSString *)s
{
  MPOpeningHours *h = [[MPOpeningHours new] autorelease];
  int i;
  for (i = 0; i < 7; i++) h->days[i] = [NSMutableArray new];
  h->raw = [s copy];
  NSString *t = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  if ([t isEqualToString:@"24/7"]) { h->alwaysOpen = YES; h->parsed = YES; return h; }
  NSArray *rules = [t componentsSeparatedByString:@";"];
  NSEnumerator *e = [rules objectEnumerator];
  NSString *rule;
  BOOL ok = NO;
  while ((rule = [e nextObject]))
    {
      rule = [rule stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      if (![rule length]) continue;
      if ([rule hasPrefix:@"PH"] || [rule hasPrefix:@"SH"]) continue;
      NSScanner *sc = [NSScanner scannerWithString:rule];
      BOOL mask[7] = {NO, NO, NO, NO, NO, NO, NO};
      BOOL anyDay = NO;
      /* day selector */
      NSString *first = nil;
      NSRange sp = [rule rangeOfString:@" "];
      first = sp.location == NSNotFound ? rule : [rule substringToIndex:sp.location];
      if ([first length] >= 2 && dayIndex([first substringToIndex:2]) >= 0)
        {
          NSArray *parts = [first componentsSeparatedByString:@","];
          NSEnumerator *pe = [parts objectEnumerator];
          NSString *part;
          while ((part = [pe nextObject]))
            {
              if ([part isEqualToString:@"PH"]) continue;
              NSArray *rg = [part componentsSeparatedByString:@"-"];
              int a = dayIndex([rg objectAtIndex:0]);
              int b = [rg count] > 1 ? dayIndex([rg objectAtIndex:1]) : a;
              if (a < 0 || b < 0) { mask[0] = NO; anyDay = NO; break; }
              int d = a;
              for (;;) { mask[d] = YES; anyDay = YES; if (d == b) break; d = (d + 1) % 7; }
            }
          if (!anyDay) continue;
          [sc setScanLocation:sp.location == NSNotFound ? [rule length] : sp.location];
        }
      else
        for (i = 0; i < 7; i++) mask[i] = YES;
      NSString *rest = [[rule substringFromIndex:[sc scanLocation]]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      NSMutableArray *iv = [NSMutableArray array];
      if ([rest isEqualToString:@"off"] || [rest isEqualToString:@"closed"])
        ;
      else
        {
          NSArray *spans = [rest componentsSeparatedByString:@","];
          NSEnumerator *se = [spans objectEnumerator];
          NSString *span;
          BOOL bad = NO;
          while ((span = [se nextObject]))
            {
              span = [span stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
              NSArray *ab = [span componentsSeparatedByString:@"-"];
              int a, b;
              if ([ab count] != 2 || !parseTime([ab objectAtIndex:0], &a)
                  || !parseTime([[ab objectAtIndex:1] stringByReplacingOccurrencesOfString:@"+" withString:@""], &b))
                { bad = YES; break; }
              if (b <= a) b += 1440;
              [iv addObject:[NSValue valueWithRange:NSMakeRange(a, b - a)]];
            }
          if (bad || ![iv count]) continue;
        }
      for (i = 0; i < 7; i++)
        if (mask[i]) [h->days[i] setArray:iv];
      ok = YES;
    }
  h->parsed = ok;
  return h;
}

- (BOOL)parsed { return parsed; }

static int weekdayMon0(NSCalendarDate *c) { return ([c dayOfWeek] + 6) % 7; }

- (BOOL)isOpenAt:(NSDate *)d
{
  if (alwaysOpen) return YES;
  NSCalendarDate *c = [d dateWithCalendarFormat:nil timeZone:nil];
  int wd = weekdayMon0(c), m = [c hourOfDay] * 60 + [c minuteOfHour];
  NSEnumerator *e = [days[wd] objectEnumerator];
  NSValue *v;
  while ((v = [e nextObject]))
    { NSRange r = [v rangeValue]; if (m >= (int)r.location && m < (int)NSMaxRange(r)) return YES; }
  e = [days[(wd + 6) % 7] objectEnumerator];
  while ((v = [e nextObject]))
    { NSRange r = [v rangeValue]; if (NSMaxRange(r) > 1440 && m + 1440 < (int)NSMaxRange(r)) return YES; }
  return NO;
}

static NSString *hm(int m)
{
  m %= 1440;
  if (!MPUseMetric())
    {
      int h = m / 60 % 12; if (h == 0) h = 12;
      return [NSString stringWithFormat:@"%d:%02d %s", h, m % 60, m / 60 < 12 ? "AM" : "PM"];
    }
  return [NSString stringWithFormat:@"%02d:%02d", m / 60, m % 60];
}

- (NSString *)statusLine:(BOOL *)open
{
  static NSString *dn[] = { @"Mon", @"Tue", @"Wed", @"Thu", @"Fri", @"Sat", @"Sun" };
  if (alwaysOpen) { *open = YES; return @"Open 24 hours"; }
  NSDate *now = [NSDate date];
  NSCalendarDate *c = [now dateWithCalendarFormat:nil timeZone:nil];
  int wd = weekdayMon0(c), m = [c hourOfDay] * 60 + [c minuteOfHour];
  *open = [self isOpenAt:now];
  if (*open)
    {
      NSEnumerator *e = [days[wd] objectEnumerator];
      NSValue *v;
      while ((v = [e nextObject]))
        {
          NSRange r = [v rangeValue];
          if (m >= (int)r.location && m < (int)NSMaxRange(r))
            return [NSString stringWithFormat:@"Open · Closes %@", hm((int)NSMaxRange(r))];
        }
      e = [days[(wd + 6) % 7] objectEnumerator];
      while ((v = [e nextObject]))
        {
          NSRange r = [v rangeValue];
          if (NSMaxRange(r) > 1440) return [NSString stringWithFormat:@"Open · Closes %@", hm((int)NSMaxRange(r))];
        }
      return @"Open";
    }
  int k;
  for (k = 0; k < 7; k++)
    {
      int d = (wd + k) % 7;
      NSEnumerator *e = [days[d] objectEnumerator];
      NSValue *v;
      while ((v = [e nextObject]))
        {
          NSRange r = [v rangeValue];
          if (k == 0 && (int)r.location <= m) continue;
          if (k == 0) return [NSString stringWithFormat:@"Closed · Opens %@", hm((int)r.location)];
          if (k == 1) return [NSString stringWithFormat:@"Closed · Opens tomorrow %@", hm((int)r.location)];
          return [NSString stringWithFormat:@"Closed · Opens %@ %@", dn[d], hm((int)r.location)];
        }
    }
  return @"Closed";
}

- (NSString *)textForDay:(int)d
{
  if (alwaysOpen) return @"Open 24 hours";
  if (![days[d] count]) return @"Closed";
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [days[d] objectEnumerator];
  NSValue *v;
  while ((v = [e nextObject]))
    {
      NSRange r = [v rangeValue];
      if (r.location == 0 && r.length >= 1440) return @"Open 24 hours";
      [a addObject:[NSString stringWithFormat:@"%@ – %@", hm((int)r.location), hm((int)NSMaxRange(r))]];
    }
  return [a componentsJoinedByString:@", "];
}
@end
