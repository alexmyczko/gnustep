/* MPVector — OpenMapTiles vector tiles (OpenFreeMap): decoding, cairo
   rasterisation on worker threads, and label/POI placement on the main thread. */
#import <AppKit/AppKit.h>
#import "MPGeo.h"
@class MPMapStyle, MPPlace;

typedef enum { MPPaletteLight = 0, MPPaletteDark = 1, MPPaletteNone = 2 } MPPalette;

@interface MPVector : NSObject
{
  NSMutableDictionary *data;        /* "z/x/y" -> MPVTile */
  NSMutableDictionary *dataPending; /* "z/x/y" -> MPRequest or NSNull (decoding) */
  NSMutableDictionary *dataFailed;
  NSMutableDictionary *images;      /* "p/z/x/y" -> entry */
  NSMutableSet *renderPending;
  NSMutableArray *renderQueue;      /* jobs (LIFO) */
  NSCondition *renderCond;
  NSMutableArray *decodeQueue;
  NSCondition *decodeCond;
  NSString *tileURL;                /* from TileJSON */
  BOOL fetchingTileJSON;
  unsigned long frame, useCounter;
  NSMutableArray *poiHits;          /* drawn POIs (rect + feature info) */
  NSMutableDictionary *labelCache;
  BOOL notifyScheduled;
  NSString *cacheRoot;
  NSArray *suppressed;
}
+ (MPVector *)shared;
/* rasterised base map tile (no labels), or nil while loading */
- (NSImage *)imageForPalette:(MPPalette)p z:(int)z x:(int)x y:(int)y load:(BOOL)load loadedAt:(double *)t;
- (void)beginFrame;
- (void)endFrame;
/* labels and POIs, drawn by MPMapView after the base map.
   The view must implement -pointForWorldX:y: and -zoom. */
- (void)drawLabelsInView:(NSView *)v palette:(MPPalette)p labelsOnImagery:(BOOL)imagery;
/* the POI under a view point (from the last drawn frame) */
- (MPPlace *)poiAtPoint:(NSPoint)p;
/* view points of map annotations: base-map POIs there are not drawn */
- (void)setSuppressedPoints:(NSArray *)pts;
@end

NSColor *MPVectorBackground(MPPalette p);
