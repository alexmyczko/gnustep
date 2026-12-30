/* MPServices — geocoding, POI search, details, Wikipedia, IP location.
   All callbacks: [target performSelector:action withObject:result] on the main
   thread; result is nil on failure. */
#import <Foundation/Foundation.h>
#import "MPGeo.h"
@class MPPlace, MPRequest;

typedef struct { const char *ident, *label, *glyph; unsigned int color; const char *query; } MPCategoryDef;
extern const MPCategoryDef MPCategories[];
extern const int MPCategoryCount;

@interface MPServices : NSObject
{
  MPRequest *lastAutocomplete, *lastSearch, *lastNearby;
}
+ (MPServices *)shared;
/* type-ahead (Photon); result NSArray of MPPlace */
- (void)autocomplete:(NSString *)q near:(MPCoord)c zoom:(double)z target:(id)t action:(SEL)a;
/* full search; result NSArray of MPPlace */
- (void)search:(NSString *)q near:(MPCoord)c zoom:(double)z target:(id)t action:(SEL)a;
/* reverse geocode; result MPPlace */
- (void)reverse:(MPCoord)c target:(id)t action:(SEL)a;
/* fill in tags/address of a place from Nominatim; result: the same MPPlace */
- (void)details:(MPPlace *)p target:(id)t action:(SEL)a;
/* Overpass POI search in a bbox; result NSArray of MPPlace sorted by distance */
- (void)nearby:(int)categoryIndex min:(MPCoord)mn max:(MPCoord)mx center:(MPCoord)c
        target:(id)t action:(SEL)a;
- (void)nearbyQuery:(NSString *)filter min:(MPCoord)mn max:(MPCoord)mx center:(MPCoord)c
             target:(id)t action:(SEL)a;
/* Wikipedia summary for a place with wikipedia/wikidata tag; result: the same MPPlace */
- (void)wikipedia:(MPPlace *)p target:(id)t action:(SEL)a;
/* approximate location from IP; result NSDictionary {lat, lon, city} */
- (void)locate:(id)t action:(SEL)a;
- (void)cancelSearches;
+ (int)categoryIndexForQuery:(NSString *)q;
@end

