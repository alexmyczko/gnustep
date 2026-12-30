/* MPGeo — Web-Mercator math, distances, formatting, polylines */
#import <Foundation/Foundation.h>

typedef struct { double lat, lon; } MPCoord;

static inline MPCoord MPCoordMake(double lat, double lon)
{ MPCoord c; c.lat = lat; c.lon = lon; return c; }

/* Normalised Web-Mercator: x,y in 0..1 (y grows southwards) */
double MPLonToX(double lon);
double MPLatToY(double lat);
double MPXToLon(double x);
double MPYToLat(double y);

double MPDistance(MPCoord a, MPCoord b);          /* metres */
double MPBearing(MPCoord a, MPCoord b);           /* degrees */
NSString *MPCompassName(double bearing);          /* "north", ... */

BOOL MPUseMetric(void);
NSString *MPFormatDistance(double metres);
NSString *MPFormatDuration(double seconds);
NSString *MPFormatClock(NSDate *d);
NSString *MPFormatCoord(MPCoord c);               /* 52.51627° N, 13.37770° E */

/* polyline (Google / Valhalla precision 6) -> NSData of MPCoord */
NSData *MPDecodePolyline(NSString *s, int precision);

/* bounding box of an MPCoord array */
void MPCoordBounds(const MPCoord *pts, NSUInteger n, MPCoord *min, MPCoord *max);

NSString *MPURLEncode(NSString *s);
