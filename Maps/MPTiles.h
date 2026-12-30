/* MPTiles — map styles (raster tile sources) and the tile cache */
#import <AppKit/AppKit.h>

@interface MPMapStyle : NSObject
{
@public
  NSString *ident, *name, *subtitle;
  NSString *urlTemplate, *overlayTemplate;
  NSArray *subdomains;
  int maxZoom;
  NSString *attribution, *attributionURL;
  NSColor *background;
  BOOL dark, retina;
  BOOL vector, vectorLabels;
  int palette;
}
+ (NSArray *)allStyles;
+ (MPMapStyle *)styleWithIdent:(NSString *)ident;
- (NSString *)ident;
- (NSString *)name;
- (NSString *)urlForZ:(int)z x:(int)x y:(int)y overlay:(BOOL)ov;
@end

extern NSString *MPTilesChangedNotification;

@interface MPTileCache : NSObject
{
  NSMutableDictionary *tiles;     /* key -> entry */
  NSMutableDictionary *pending;   /* key -> MPRequest */
  NSMutableDictionary *failed;    /* key -> NSDate */
  unsigned long frame, useCounter;
  NSString *cacheRoot;
  BOOL notifyScheduled;
}
+ (MPTileCache *)shared;
- (NSString *)cacheRoot;
/* Returns the tile image or nil. When load is YES, missing tiles are fetched. */
- (NSImage *)tileForStyle:(MPMapStyle *)s overlay:(BOOL)ov z:(int)z x:(int)x y:(int)y
                     load:(BOOL)load loadedAt:(double *)t;
- (void)beginFrame;
- (void)endFrame;           /* cancels fetches no longer wanted */
- (BOOL)isLoading;
- (unsigned long long)diskUsage;
- (void)clearDiskCache;
@end
