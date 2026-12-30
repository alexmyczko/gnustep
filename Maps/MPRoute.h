/* MPRoute — routing through Valhalla (FOSSGIS server, OSM data) */
#import <Foundation/Foundation.h>
#import "MPGeo.h"

typedef enum { MPModeDrive = 0, MPModeWalk = 1, MPModeCycle = 2 } MPTravelMode;

@interface MPRouteStep : NSObject
{
@public
  NSString *instruction, *glyph, *verbalAfter;
  double distance, duration;
  MPCoord coord;
  NSUInteger shapeBegin, shapeEnd;
  int type;
}
@end

@interface MPRoute : NSObject
{
@public
  MPTravelMode mode;
  NSData *shape;           /* MPCoord array */
  NSMutableArray *steps;
  NSMutableArray *legEnds; /* NSNumber shape index where each leg ends */
  double distance, duration;
  NSString *summary;       /* "via B 1" */
  BOOL hasToll, hasHighway, hasFerry;
  double ascent, descent;  /* metres, -1 when unknown */
  NSData *elevations;      /* double array, may be nil */
}
- (const MPCoord *)points;
- (NSUInteger)pointCount;
- (NSString *)textDirections;
@end

@interface MPRouter : NSObject
{
  id currentReq;
}
+ (MPRouter *)shared;
/* waypoints: NSArray of MPPlace; result NSArray of MPRoute (best first) or NSString error */
- (void)route:(NSArray *)waypoints mode:(MPTravelMode)m target:(id)t action:(SEL)a;
- (void)cancel;
/* elevation profile for walk/cycle routes; result: the MPRoute */
- (void)elevationFor:(MPRoute *)r target:(id)t action:(SEL)a;
@end

NSString *MPModeName(MPTravelMode m);
NSString *MPModeGlyph(MPTravelMode m);
