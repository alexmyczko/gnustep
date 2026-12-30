/* MPMapView — slippy raster map with annotations, routes and animations */
#import <AppKit/AppKit.h>
#import "MPGeo.h"
@class MPMapStyle, MPPlace, MPRoute, MPMapView;

typedef enum { MPAnnPOI, MPAnnPin, MPAnnStart, MPAnnEnd, MPAnnStop } MPAnnStyle;

@interface MPAnnotation : NSObject
{
@public
  MPPlace *place;
  MPAnnStyle style;
  BOOL selected;
  int number;
  NSRect hitRect;       /* last drawn, view coords */
}
+ (MPAnnotation *)annotationWithPlace:(MPPlace *)p style:(MPAnnStyle)s;
- (MPPlace *)place;
@end

@protocol MPMapViewDelegate
- (void)mapView:(MPMapView *)v didClickAnnotation:(MPAnnotation *)a;
- (void)mapView:(MPMapView *)v didClickRoute:(int)index;
- (void)mapView:(MPMapView *)v didClickEmptyAt:(MPCoord)c;
- (void)mapView:(MPMapView *)v contextAction:(NSString *)action at:(MPCoord)c;
- (void)mapViewRegionDidChange:(MPMapView *)v;
- (void)mapView:(MPMapView *)v didClickPOI:(MPPlace *)p;
@end

@interface MPMapView : NSView
{
  double cx, cy, zoom;            /* centre (normalised mercator) and zoom */
  double zoomTarget, anchorX, anchorY; BOOL zooming;
  double velX, velY; BOOL coasting;
  /* fly animation */
  BOOL flying; double flyT0, flyDur, fx0, fy0, fz0, fx1, fy1, fz1, flyBump;
  NSTimer *timer;
  MPMapStyle *style;
  NSMutableArray *annotations;
  NSArray *routes; int selectedRoute;
  NSRange highlightRange; MPCoord highlightCoord; BOOL hasHighlight;
  MPCoord userLoc; double userAccuracy; BOOL hasUserLoc;
  id delegate;
  CGFloat leftInset;
  NSPoint downPoint, lastDrag; double lastDragTime; BOOL dragging, downOnAnnotation;
  MPAnnotation *downAnnotation;
  MPCoord contextCoord;
  BOOL regionDirty; double lastInteraction;
  BOOL showScale;
  NSRect attributionRect;
  BOOL fading;
}
- (void)setDelegate:(id)d;
- (void)setStyle:(MPMapStyle *)s;
- (MPMapStyle *)style;
- (void)setLeftInset:(CGFloat)v;
- (CGFloat)leftInset;
- (NSRect)usableRect;

- (double)zoom;
- (MPCoord)centerCoord;
- (MPCoord)usableCenterCoord;
- (void)visibleMin:(MPCoord *)mn max:(MPCoord *)mx;
- (NSPoint)pointForCoord:(MPCoord)c;
- (MPCoord)coordForPoint:(NSPoint)p;
- (double)metresPerPixel;
- (NSPoint)pointForWorldX:(double)wx y:(double)wy;

- (void)setCenter:(MPCoord)c zoom:(double)z animated:(BOOL)anim;
- (void)flyTo:(MPCoord)c zoom:(double)z;     /* centres in the usable rect */
- (void)fitMin:(MPCoord)mn max:(MPCoord)mx animated:(BOOL)anim maxZoom:(double)mz;
- (void)zoomBy:(double)dz;

- (NSArray *)annotations;
- (void)setAnnotations:(NSArray *)a;
- (void)addAnnotation:(MPAnnotation *)a;
- (void)removeAnnotation:(MPAnnotation *)a;
- (void)selectAnnotation:(MPAnnotation *)a;
- (MPAnnotation *)annotationForPlace:(MPPlace *)p;

- (void)setRoutes:(NSArray *)r selected:(int)i;
- (void)setHighlightStepRange:(NSRange)r at:(MPCoord)c;
- (void)clearHighlight;
- (void)setUserLocation:(MPCoord)c accuracy:(double)metres;
- (BOOL)hasUserLocation;
- (MPCoord)userLocation;
- (void)setShowScale:(BOOL)b;
- (NSImage *)snapshot;
@end
