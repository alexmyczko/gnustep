/* MPSidebar — the pane on the left of the window: search, results, place cards,
   directions and recents. */
#import <AppKit/AppKit.h>
#import "MPGeo.h"
#import "MPRoute.h"
@class MPMapView, MPListView, MPPlace, MPItem, MPAnnotation, MPPillButton;

@interface MPSearchField : NSView
{
@public
  NSTextField *field;
  id owner;
  NSString *glyph;
  NSColor *dotColor;
}
- (id)initWithFrame:(NSRect)f owner:(id)o placeholder:(NSString *)ph;
- (NSTextField *)field;
- (void)setGlyph:(NSString *)g color:(NSColor *)c;
@end

typedef enum { MPPageHome, MPPageResults, MPPagePlace, MPPageDirections, MPPageRecents } MPPageType;

@interface MPSidebar : NSView
{
  MPMapView *map;
  id app;
  MPSearchField *search;
  NSView *dirHeader;
  NSMutableArray *dirFields;        /* MPSearchField */
  NSMutableArray *waypoints;        /* MPPlace or NSNull */
  MPTravelMode mode;
  MPListView *list;
  NSScrollView *listScroll;
  NSMutableArray *stack;            /* NSMutableDictionary pages */

  BOOL suggesting;
  NSArray *suggestions;             /* MPPlace / NSString rows */
  int suggestionSel;
  NSTextField *activeField;
  NSTimer *typeTimer;

  NSArray *routes; int selRoute; BOOL showSteps; int selStep;
  NSString *routeStatus; BOOL routing;
  BOOL hoursExpanded, moreCategories;
  MPPillButton *searchHere;
  BOOL collapsed;
  MPPlace *pinPending;
  BOOL handledReturn;
}
- (id)initWithFrame:(NSRect)f map:(MPMapView *)m app:(id)a;
- (void)setSearchHereButton:(MPPillButton *)b;

- (void)focusSearch;
- (void)goHome;
- (void)back;
- (void)showPlace:(MPPlace *)p;
- (void)showPlace:(MPPlace *)p fly:(BOOL)fly;
- (void)showResults:(NSArray *)places title:(NSString *)t fit:(BOOL)fit;
- (void)searchCategory:(int)ci;
- (void)runSearch:(NSString *)q;
- (void)openDirectionsTo:(MPPlace *)dest from:(MPPlace *)src;
- (void)setDirectionsMode:(MPTravelMode)m;
- (void)reverseGeocodeAndShow:(MPCoord)c pin:(BOOL)pin;
- (void)identifyAt:(MPCoord)c;
- (void)searchThisArea:(id)sender;
- (void)mapRegionChanged;
- (void)storeChanged:(NSNotification *)n;
- (void)annotationClicked:(MPAnnotation *)a;
- (void)poiClicked:(MPPlace *)p;
- (void)routeClicked:(int)i;
- (void)emptyMapClicked:(MPCoord)c;
- (MPPlace *)currentPlace;
- (NSArray *)currentRoutes;
- (int)selectedRouteIndex;
- (MPPageType)pageType;
- (MPPlace *)myLocationPlace;
- (void)refresh;
- (void)layoutHeader;           /* re-place search/directions header and list */
@end


