/* MPPlace — a place (POI, address, city, dropped pin) plus OSM category mapping */
#import <AppKit/AppKit.h>
#import "MPGeo.h"

typedef enum { MPPlacePOI, MPPlaceAddress, MPPlaceArea, MPPlacePin, MPPlaceSearch } MPPlaceKind;

@interface MPPlace : NSObject
{
@public
  NSString *name, *address, *category, *glyph;
  NSColor *color;
  MPCoord coord;
  NSString *osmType;      /* "N", "W", "R" */
  long long osmId;
  NSMutableDictionary *tags;
  NSDictionary *addressParts;
  MPCoord extentMin, extentMax;
  BOOL hasExtent;
  MPPlaceKind kind;
  NSString *query;        /* for MPPlaceSearch recents */
  NSString *wikiExtract;
  NSImage *wikiImage;
  NSString *wikiURL;
  BOOL detailsLoaded;
  NSString *userNote;
}
+ (MPPlace *)placeWithName:(NSString *)n coord:(MPCoord)c;
+ (MPPlace *)pinAt:(MPCoord)c;
+ (MPPlace *)fromPhotonFeature:(NSDictionary *)f;
+ (MPPlace *)fromNominatim:(NSDictionary *)d;
+ (MPPlace *)fromOverpass:(NSDictionary *)el;
+ (MPPlace *)fromPlist:(NSDictionary *)d;
- (NSDictionary *)plist;

- (NSString *)name;
- (NSString *)title;               /* name or address fallback */
- (NSString *)subtitle;            /* category · address */
- (NSString *)glyph;
- (NSColor *)color;
- (MPCoord)coord;
- (NSString *)osmKey;              /* "N123" */
- (BOOL)isSameAs:(MPPlace *)o;
- (void)mergeTags:(NSDictionary *)t;
- (void)applyCategoryFromKey:(NSString *)k value:(NSString *)v;
- (NSString *)tag:(NSString *)k;
- (NSString *)osmURL;
- (NSString *)shareURL;

/* OSM key/value -> label, glyph, colour */
+ (BOOL)categoryForKey:(NSString *)k value:(NSString *)v label:(NSString **)l
                 glyph:(NSString **)g color:(NSColor **)c;
@end

/* opening_hours */
@interface MPOpeningHours : NSObject
{
@public
  NSMutableArray *days[7];   /* arrays of NSValue(NSRange: location=start min, length=duration) */
  BOOL alwaysOpen, parsed;
  NSString *raw;
}
+ (MPOpeningHours *)parse:(NSString *)s;
- (BOOL)parsed;
- (BOOL)isOpenAt:(NSDate *)d;
- (NSString *)statusLine:(BOOL *)open;   /* "Open · Closes 18:00" */
- (NSString *)textForDay:(int)d;         /* 0 = Monday */
@end
