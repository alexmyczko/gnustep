#import "MPSidebar.h"
#import "MPMapView.h"
#import "MPListView.h"
#import "MPPlace.h"
#import "MPServices.h"
#import "MPStore.h"
#import "MPUI.h"
#import "MPGlyphs.h"
#import "MPControls.h"
#include <math.h>

#define PADX 8.0
#define HEADER_SEARCH 38.0

/* ------------------------------------------------------------------ */

@interface MPFieldEditorTextField : NSTextField
@end
@implementation MPFieldEditorTextField
- (BOOL)becomeFirstResponder
{
  BOOL r = [super becomeFirstResponder];
  if (r && [[self delegate] respondsToSelector:@selector(fieldDidFocus:)])
    [[self delegate] performSelector:@selector(fieldDidFocus:) withObject:self];
  return r;
}
@end

@implementation MPSearchField
- (id)initWithFrame:(NSRect)f owner:(id)o placeholder:(NSString *)ph
{
  if ((self = [super initWithFrame:f]))
    {
      owner = o;
      glyph = nil;
      field = [[MPFieldEditorTextField alloc] initWithFrame:NSMakeRect(0, 0, f.size.width, f.size.height)];
      [field setBezeled:YES];
      [field setEditable:YES];
      [field setFont:MPUIFont(0, NO)];
      [[field cell] setPlaceholderString:ph];
      [[field cell] setScrollable:YES];
      [[field cell] setWraps:NO];
      [field setDelegate:o];
      [field setTarget:o];
      [field setAction:@selector(fieldAction:)];
      [field setAutoresizingMask:NSViewWidthSizable];
      [self addSubview:field];
      [field release];
    }
  return self;
}
- (void)dealloc { [glyph release]; [dotColor release]; [super dealloc]; }
- (BOOL)isFlipped { return YES; }
- (NSTextField *)field { return field; }
- (void)setGlyph:(NSString *)g color:(NSColor *)c
{
  [glyph autorelease]; glyph = [g copy];
  [dotColor autorelease]; dotColor = [c retain];
  /* directions fields show a small start/stop/end marker left of the field */
  CGFloat lead = dotColor ? 22 : 0;
  [field setFrame:NSMakeRect(lead, 0, [self bounds].size.width - lead, [self bounds].size.height)];
  [self setNeedsDisplay:YES];
}
- (void)drawRect:(NSRect)r
{
  if (dotColor && glyph)
    [MPGlyphs drawBadge:glyph inRect:NSMakeRect(2, NSMidY([self bounds]) - 8, 16, 16) color:dotColor];
}
@end

/* ------------------------------------------------------------------ */

/* ------------------------------------------------------------------ */

@interface MPDirHeaderView : NSView
@end
@implementation MPDirHeaderView
- (BOOL)isFlipped { return YES; }
@end

static NSColor *catColor(int i) { return MPHex(MPCategories[i].color); }

@interface MPSidebar (Private)
- (void)clearNonRouteMarkers;
- (id)initWithFrame:(NSRect)f map:(MPMapView *)m app:(id)a;
- (void)dealloc;
- (void)drawRect:(NSRect)r;
- (NSView *)hitTest:(NSPoint)p;
- (MPCoord)refCoord;
- (NSString *)distanceTo:(MPPlace *)p;
- (MPPlace *)myLocationPlace;
- (void)openURLString:(NSString *)s;
- (void)copyString:(NSString *)s;
- (void)layoutHeader;
- (void)resizeSubviewsWithOldSize:(NSSize)s;
- (void)pushPage:(MPPageType)t object:(id)o;
- (void)back;
- (void)goHome;
- (void)enterPage;
- (void)setMarkersFor:(NSArray *)places;
- (void)clearStoredMarkers;
- (void)storeChanged:(NSNotification *)n;
- (void)renderKeepingOffset;
- (void)render;
- (NSArray *)buildItems;
- (NSDictionary *)chip:(NSString *)t sub:(NSString *)s glyph:(NSString *)g color:(NSColor *)c filled:(BOOL)f;
- (NSArray *)homeItems;
- (NSArray *)recentItems:(BOOL)limited;
- (void)recentClicked:(MPItem *)it;
- (void)editOSMHere:(MPItem *)it;
- (void)fitPlaces:(NSArray *)places;
- (void)focusSearch;
- (void)fieldDidFocus:(NSTextField *)f;
- (void)fieldCleared:(NSTextField *)f;
- (void)controlTextDidBeginEditing:(NSNotification *)n;
- (void)controlTextDidChange:(NSNotification *)n;
- (void)typeTimerFired:(NSTimer *)t;
- (NSArray *)localMatches:(NSString *)q;
- (void)showLocalSuggestions:(NSString *)q;
- (void)gotSuggestions:(NSArray *)res;
- (NSArray *)suggestionItems;
- (void)chooseSuggestion:(id)o;
- (BOOL)control:(NSControl *)c textView:(NSTextView *)tv doCommandBySelector:(SEL)sel;
- (void)runSearch:(NSString *)q;
- (void)gotSearchResults:(NSArray *)res;
- (void)searchCategory:(int)ci;
- (void)gotCategoryResults:(NSArray *)res;
- (void)searchThisArea:(id)sender;
- (void)gotAreaResults:(NSArray *)res;
- (void)showResults:(NSArray *)places title:(NSString *)t fit:(BOOL)fit;
- (NSArray *)resultItems;
- (void)showPlace:(MPPlace *)p fly:(BOOL)fly;
- (void)fetchWiki:(MPPlace *)p;
- (void)placeUpdated:(MPPlace *)p;
- (void)placeWikiUpdated:(MPPlace *)p;
- (NSArray *)placeItems;
- (void)closePlace:(MPItem *)it;
- (void)callPhone:(MPItem *)it;
- (void)copyCoords:(MPItem *)it;
- (void)editPlace:(MPItem *)it;
- (void)popupMenu:(NSMenu *)m;
- (NSMenuItem *)menu:(NSMenu *)m add:(NSString *)t sel:(SEL)s obj:(id)o;
- (void)placeAction:(MPItem *)it;
- (void)shareMenu:(MPPlace *)p;
- (void)copyAddressFromMenu:(id)s;
- (void)copyCoordsFromMenu:(id)s;
- (void)copyGeoFromMenu:(id)s;
- (void)emailFromMenu:(id)s;
- (void)removePinFromMenu:(id)s;
- (void)annotationClicked:(MPAnnotation *)a;
- (void)poiClicked:(MPPlace *)p;
- (void)routeClicked:(int)i;
- (void)emptyMapClicked:(MPCoord)c;
- (void)identifyAt:(MPCoord)c;
- (void)identified:(NSArray *)res;
- (void)reverseGeocodeAndShow:(MPCoord)c pin:(BOOL)pin;
- (void)reversed:(MPPlace *)r;
- (void)mapRegionChanged;
- (void)openDirectionsTo:(MPPlace *)dest from:(MPPlace *)src;
- (void)rebuildDirHeader;
- (void)swapWaypoints:(id)s;
- (void)addStop:(id)s;
- (void)removeStop:(id)s;
- (void)setDirectionsMode:(MPTravelMode)m;
- (BOOL)waypointsComplete;
- (void)computeRoute;
- (void)gotRoutes:(id)res;
- (void)fetchElevation;
- (void)gotElevation:(MPRoute *)r;
- (void)updateDirectionsMap:(BOOL)fit;
- (NSArray *)directionItems;
- (void)routeCardClicked:(MPItem *)it;
- (void)stepClicked:(MPItem *)it;
- (void)toggleAvoid:(MPItem *)it;
- (void)copyDirections:(MPItem *)it;
- (void)openDirectionsOSM:(MPItem *)it;
@end

@implementation MPSidebar

- (id)initWithFrame:(NSRect)f map:(MPMapView *)m app:(id)a
{
  if ((self = [super initWithFrame:f]))
    {
      map = m; app = a;
      stack = [NSMutableArray new];
      dirFields = [NSMutableArray new];
      waypoints = [NSMutableArray new];
      search = [[MPSearchField alloc] initWithFrame:NSMakeRect(PADX, 8, f.size.width - 2 * PADX - 1, 22)
                                              owner:self placeholder:@"Search Maps"];
      [search setAutoresizingMask:NSViewWidthSizable];
      [self addSubview:search];
      [search release];
      dirHeader = [[MPDirHeaderView alloc] initWithFrame:NSMakeRect(0, 0, f.size.width - 1, 100)];
      [dirHeader setHidden:YES];
      [self addSubview:dirHeader];
      [dirHeader release];
      listScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, HEADER_SEARCH, f.size.width - 1,
                                                                  f.size.height - HEADER_SEARCH)];
      [listScroll setHasVerticalScroller:YES];
      [listScroll setHasHorizontalScroller:NO];
      [listScroll setBorderType:NSBezelBorder];
      [listScroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
      list = [[MPListView alloc] initWithFrame:[[listScroll contentView] bounds]];
      [listScroll setDocumentView:list];
      [list release];
      [self addSubview:listScroll];
      [listScroll release];
      suggestionSel = -1;
      selStep = -1;
      mode = [[NSUserDefaults standardUserDefaults] integerForKey:@"MPDefaultMode"];
      [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storeChanged:)
                                                   name:MPStoreChangedNotification object:nil];
      [self pushPage:MPPageHome object:nil];
    }
  return self;
}

- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
  [stack release]; [dirFields release]; [waypoints release]; [suggestions release];
  [routes release]; [routeStatus release];
  [super dealloc];
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (void)setSearchHereButton:(MPPillButton *)b { searchHere = b; }

- (void)drawRect:(NSRect)r
{
  NSRect b = [self bounds];
  [[NSColor windowBackgroundColor] set];
  NSRectFill(r);
  [[NSColor controlDarkShadowColor] set];
  NSRectFill(NSMakeRect(NSMaxX(b) - 1, 0, 1, b.size.height));
}

/* ---------------- helpers ---------------- */

- (NSMutableDictionary *)page { return [stack lastObject]; }
- (MPPageType)pageType { return [[[self page] objectForKey:@"type"] intValue]; }
- (MPPlace *)currentPlace { return [self pageType] == MPPagePlace ? [[self page] objectForKey:@"obj"] : nil; }
- (NSArray *)currentRoutes { return [self pageType] == MPPageDirections ? routes : nil; }
- (int)selectedRouteIndex { return selRoute; }

- (MPCoord)refCoord
{
  if ([map hasUserLocation]) return [map userLocation];
  return [map usableCenterCoord];
}

- (NSString *)distanceTo:(MPPlace *)p
{
  return MPFormatDistance(MPDistance([self refCoord], p->coord));
}

- (MPPlace *)myLocationPlace
{
  if (![map hasUserLocation]) return nil;
  MPPlace *p = [MPPlace placeWithName:@"My Location" coord:[map userLocation]];
  p->kind = MPPlacePin;
  [p->glyph release]; p->glyph = [@"location" retain];
  [p->color release]; p->color = [MPAccent() retain];
  p->address = [@"Current location (approximate)" retain];
  return p;
}

- (void)openURLString:(NSString *)s
{
  if (!s) return;
  if (![s hasPrefix:@"http"] && ![s hasPrefix:@"mailto:"] && ![s hasPrefix:@"tel:"])
    s = [@"https://" stringByAppendingString:s];
  NSURL *u = [NSURL URLWithString:s];
  if (!u) u = [NSURL URLWithString:[s stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding]];
  if (![[NSWorkspace sharedWorkspace] openURL:u])
    {
      NSTask *t = [[NSTask new] autorelease];
      [t setLaunchPath:@"/usr/bin/xdg-open"];
      [t setArguments:[NSArray arrayWithObject:s]];
      NS_DURING [t launch]; NS_HANDLER NS_ENDHANDLER
    }
}

- (void)copyString:(NSString *)s
{
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
  [pb setString:s forType:NSStringPboardType];
}

- (void)layoutHeader
{
  NSRect b = [self bounds];
  CGFloat W = b.size.width - 1;
  CGFloat top;
  BOOL dir = [self pageType] == MPPageDirections;
  [search setHidden:dir];
  [dirHeader setHidden:!dir];
  if (dir)
    {
      CGFloat h = [dirHeader frame].size.height;
      [dirHeader setFrame:NSMakeRect(0, 0, W, h)];
      top = h;
    }
  else
    {
      [search setFrame:NSMakeRect(PADX, 8, W - 2 * PADX, 22)];
      top = HEADER_SEARCH;
    }
  [listScroll setFrame:NSMakeRect(0, top, W, b.size.height - top)];
  [list fitToClip];
  [self setNeedsDisplay:YES];
}

- (void)resizeSubviewsWithOldSize:(NSSize)s
{
  [super resizeSubviewsWithOldSize:s];
  [self layoutHeader];
}

/* ---------------- page stack ---------------- */

- (void)pushPage:(MPPageType)t object:(id)o
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject:[NSNumber numberWithInt:t] forKey:@"type"];
  if (o) [d setObject:o forKey:@"obj"];
  /* don't stack identical place pages */
  if (t == MPPagePlace && [self pageType] == MPPagePlace) [stack removeLastObject];
  if (t == MPPageHome) [stack removeAllObjects];
  [stack addObject:d];
  hoursExpanded = NO;
  [self enterPage];
}

- (void)back
{
  if ([self pageType] == MPPageDirections)
    {
      [[MPRouter shared] cancel];
      [routes release]; routes = nil;
      [map setRoutes:nil selected:0];
    }
  if ([stack count] > 1) [stack removeLastObject];
  [self enterPage];
}

- (void)goHome
{
  [[MPRouter shared] cancel];
  [routes release]; routes = nil;
  [map setRoutes:nil selected:0];
  [[search field] setStringValue:@""];
  suggesting = NO;
  [stack removeAllObjects];
  [self pushPage:MPPageHome object:nil];
}

- (void)enterPage
{
  MPPageType t = [self pageType];
  suggesting = NO;
  [searchHere setHidden:YES];
  [self layoutHeader];
  /* map content per page */
  if (t != MPPageDirections) { [map setRoutes:nil selected:0]; }
  if (t == MPPageHome || t == MPPageRecents)
    [self clearStoredMarkers];
  else if (t == MPPageResults)
    {
      NSArray *res = [[self page] objectForKey:@"obj"];
      [self setMarkersFor:res];
      [map selectAnnotation:nil];
    }
  else if (t == MPPagePlace)
    {
      MPPlace *p = [[self page] objectForKey:@"obj"];
      MPAnnotation *a = [map annotationForPlace:p];
      if (!a)
        {
          [self clearNonRouteMarkers];
          a = [MPAnnotation annotationWithPlace:p style:(p->kind == MPPlacePin ? MPAnnPin : MPAnnPOI)];
          [map addAnnotation:a];
        }
      [map selectAnnotation:a];
    }
  else if (t == MPPageDirections)
    [self updateDirectionsMap:NO];
  [self render];
}

- (void)clearNonRouteMarkers
{
  [map setAnnotations:[NSArray array]];
}

- (void)setMarkersFor:(NSArray *)places
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [places objectEnumerator];
  MPPlace *p;
  while ((p = [e nextObject]))
    [a addObject:[MPAnnotation annotationWithPlace:p style:(p->kind == MPPlacePin ? MPAnnPin : MPAnnPOI)]];
  [map setAnnotations:a];
}

- (void)clearStoredMarkers
{
  [map setAnnotations:[NSArray array]];
}

- (void)refresh { [self render]; }

- (void)storeChanged:(NSNotification *)n
{
  MPPageType t = [self pageType];
  if (t == MPPageHome || t == MPPageRecents)
    [self clearStoredMarkers];
  if (!suggesting) [self renderKeepingOffset];
}

- (void)renderKeepingOffset
{
  NSArray *items = [self buildItems];
  [list setItems:items keepOffset:YES];
  [self setNeedsDisplay:YES];
}

- (void)render
{
  NSArray *items = [self buildItems];
  [list setItems:items];
  [self setNeedsDisplay:YES];
}

- (NSArray *)buildItems
{
  if (suggesting) return [self suggestionItems];
  switch ([self pageType])
    {
    case MPPageHome: return [self homeItems];
    case MPPageResults: return [self resultItems];
    case MPPagePlace: return [self placeItems];
    case MPPageDirections: return [self directionItems];
    case MPPageRecents: return [self recentItems:NO];
    }
  return [NSArray array];
}

/* ---------------- home ---------------- */

- (NSDictionary *)chip:(NSString *)t sub:(NSString *)s glyph:(NSString *)g color:(NSColor *)c filled:(BOOL)f
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  [d setObject:t forKey:@"title"];
  if (s) [d setObject:s forKey:@"subtitle"];
  [d setObject:g forKey:@"glyph"];
  if (c) [d setObject:c forKey:@"color"];
  if (f) [d setObject:@"1" forKey:@"filled"];
  return d;
}

- (NSArray *)homeItems
{
  NSMutableArray *it = [NSMutableArray array];
  /* find nearby */
  [it addObject:[[MPItem section:@"Find Nearby" link:(moreCategories ? @"Less" : @"More")]
                  target:self action:@selector(toggleCategories:) object:nil]];
  NSMutableArray *cc = [NSMutableArray array];
  int i, n = moreCategories ? MPCategoryCount : 8;
  for (i = 0; i < n; i++)
    [cc addObject:[self chip:[NSString stringWithUTF8String:MPCategories[i].label] sub:nil
                       glyph:[NSString stringWithUTF8String:MPCategories[i].glyph] color:catColor(i) filled:NO]];
  MPItem *cat = [[MPItem type:MPItemChips] target:self action:@selector(categoryChip:) object:nil];
  cat->chips = [cc retain];
  [it addObject:cat];

  /* recents */
  if ([[[MPStore shared] recents] count])
    {
      [it addObject:[[MPItem section:@"Recents" link:@"More"] target:self action:@selector(showAllRecents:) object:nil]];
      [it addObjectsFromArray:[self recentItems:YES]];
    }
  [it addObject:[MPItem spacer:10]];
  MPItem *edit = [[MPItem button:@"Improve OpenStreetMap"] target:self action:@selector(editOSMHere:) object:nil];
  edit->glyph = [@"pencil" retain];
  [it addObject:edit];
  [it addObject:[MPItem note:@"Maps uses OpenStreetMap data (© OpenStreetMap contributors, ODbL). "
                             @"Search: Photon & Nominatim. Routing: Valhalla (FOSSGIS). Summaries: Wikipedia."]];
  return it;
}

- (NSArray *)recentItems:(BOOL)limited
{
  NSMutableArray *a = [NSMutableArray array];
  if (!limited)
    {
      MPItem *t = [[MPItem title:@"Recents" subtitle:nil] target:self action:@selector(backAction:) object:nil];
      t->closeButton = YES; t->accessory = [@"caret-left" retain];
      [a addObject:t];
    }
  NSEnumerator *e = [[[MPStore shared] recents] objectEnumerator];
  MPPlace *p;
  int n = 0;
  while ((p = [e nextObject]) && (!limited || n < 5))
    {
      MPItem *r;
      if (p->kind == MPPlaceSearch)
        r = [MPItem row:p->query subtitle:nil glyph:@"search" color:nil];
      else
        {
          r = [MPItem row:[p title] subtitle:[p subtitle] glyph:p->glyph color:p->color];
          r->detail = [[self distanceTo:p] retain];
        }
      [a addObject:[r target:self action:@selector(recentClicked:) object:p]];
      n++;
    }
  if (!limited && [a count] > 1)
    {
      MPItem *c = [[MPItem button:@"Clear Recents"] target:self action:@selector(clearRecents:) object:nil];
      c->destructive = YES;
      [a addObject:[MPItem spacer:8]];
      [a addObject:c];
    }
  return a;
}

- (void)backAction:(MPItem *)it { [self back]; }
- (void)showAllRecents:(MPItem *)it { [self pushPage:MPPageRecents object:nil]; }
- (void)toggleCategories:(MPItem *)it { moreCategories = !moreCategories; [self renderKeepingOffset]; }
- (void)clearRecents:(MPItem *)it { [[MPStore shared] clearRecents]; [self back]; }

- (void)categoryChip:(MPItem *)it { [self searchCategory:it->clicked]; }

- (void)recentClicked:(MPItem *)it
{
  MPPlace *p = it->object;
  if (p->kind == MPPlaceSearch)
    {
      [[search field] setStringValue:p->query];
      [self runSearch:p->query];
    }
  else
    [self showPlace:[MPPlace fromPlist:[p plist]]];
}

- (void)editOSMHere:(MPItem *)it
{
  MPCoord c = [map usableCenterCoord];
  [self openURLString:[NSString stringWithFormat:@"https://www.openstreetmap.org/edit#map=%d/%.5f/%.5f",
                                (int)MAX(16, [map zoom]), c.lat, c.lon]];
}

/* ---------------- fitting ---------------- */

- (void)fitPlaces:(NSArray *)places
{
  if (![places count]) return;
  NSUInteger n = [places count], i;
  MPCoord *c = malloc(n * sizeof *c);
  for (i = 0; i < n; i++) c[i] = ((MPPlace *)[places objectAtIndex:i])->coord;
  MPCoord mn, mx;
  MPCoordBounds(c, n, &mn, &mx);
  free(c);
  [map fitMin:mn max:mx animated:YES maxZoom:16];
}

/* ---------------- search ---------------- */

- (void)focusSearch
{
  if ([self pageType] == MPPageDirections) { [self back]; }
  [[self window] makeFirstResponder:[search field]];
}

- (void)fieldDidFocus:(NSTextField *)f
{
  activeField = f;
  [search setNeedsDisplay:YES];
}

- (void)fieldCleared:(NSTextField *)f
{
  [self controlTextDidChange:[NSNotification notificationWithName:NSControlTextDidChangeNotification object:f]];
}

- (void)controlTextDidBeginEditing:(NSNotification *)n
{
  activeField = [n object];
}

- (void)controlTextDidChange:(NSNotification *)n
{
  NSTextField *f = [n object];
  activeField = f;
  [typeTimer invalidate]; typeTimer = nil;
  NSString *q = [[f stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  [[f superview] setNeedsDisplay:YES];
  if (![q length])
    {
      [suggestions release]; suggestions = nil;
      if (f == [search field] || [self pageType] == MPPageDirections)
        {
          if (f != [search field] && [self pageType] == MPPageDirections)
            {
              suggesting = YES;
              [self showLocalSuggestions:@""];
              return;
            }
          suggesting = NO;
          [self render];
        }
      return;
    }
  suggesting = YES;
  suggestionSel = -1;
  [self showLocalSuggestions:q];
  typeTimer = [NSTimer scheduledTimerWithTimeInterval:0.22 target:self selector:@selector(typeTimerFired:)
                                             userInfo:q repeats:NO];
}

- (void)typeTimerFired:(NSTimer *)t
{
  typeTimer = nil;
  [[MPServices shared] autocomplete:[t userInfo] near:[map usableCenterCoord] zoom:[map zoom]
                             target:self action:@selector(gotSuggestions:)];
}

/* matching recents + categories, shown instantly while Photon answers */
- (NSArray *)localMatches:(NSString *)q
{
  NSMutableArray *a = [NSMutableArray array];
  NSString *lq = [q lowercaseString];
  BOOL dir = [self pageType] == MPPageDirections;
  if (dir && [map hasUserLocation] && (![lq length] || [@"my location" hasPrefix:lq]))
    [a addObject:[self myLocationPlace]];
  if (!dir && [lq length])
    {
      int i;
      for (i = 0; i < MPCategoryCount; i++)
        {
          NSString *l = [[NSString stringWithUTF8String:MPCategories[i].label] lowercaseString];
          if ([l hasPrefix:lq]) [a addObject:[NSNumber numberWithInt:i]];
        }
    }
  NSEnumerator *e = [[[MPStore shared] recents] objectEnumerator];
  MPPlace *p;
  int n = 0;
  while ((p = [e nextObject]) && n < 4)
    {
      if (p->kind == MPPlaceSearch && dir) continue;
      NSString *t = [[p title] lowercaseString];
      if (![lq length] || [t hasPrefix:lq] || [t rangeOfString:[@" " stringByAppendingString:lq]].location != NSNotFound)
        { [a addObject:p]; n++; }
    }
  return a;
}

- (void)showLocalSuggestions:(NSString *)q
{
  NSMutableArray *a = [NSMutableArray array];
  if ([q length] && [self pageType] != MPPageDirections) [a addObject:q];   /* "Search for q" row */
  [a addObjectsFromArray:[self localMatches:q]];
  [suggestions release]; suggestions = [a retain];
  [list setItems:[self suggestionItems]];
  [self setNeedsDisplay:YES];
}

- (void)gotSuggestions:(NSArray *)res
{
  if (!suggesting || !activeField) return;
  NSString *q = [[activeField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  if (![q length]) return;
  NSMutableArray *a = [NSMutableArray array];
  if ([self pageType] != MPPageDirections) [a addObject:q];
  [a addObjectsFromArray:[self localMatches:q]];
  NSEnumerator *e = [res objectEnumerator];
  MPPlace *p;
  while ((p = [e nextObject])) [a addObject:p];
  [suggestions release]; suggestions = [a retain];
  if (suggestionSel >= (int)[a count]) suggestionSel = -1;
  [list setItems:[self suggestionItems]];
  [self setNeedsDisplay:YES];
}

- (NSArray *)suggestionItems
{
  NSMutableArray *it = [NSMutableArray array];
  NSUInteger i;
  for (i = 0; i < [suggestions count]; i++)
    {
      id o = [suggestions objectAtIndex:i];
      MPItem *r;
      if ([o isKindOfClass:[NSString class]])
        {
          r = [MPItem row:[NSString stringWithFormat:@"Search for “%@”", o] subtitle:nil glyph:@"search" color:nil];
          r->textColor = [MPAccent() retain];
        }
      else if ([o isKindOfClass:[NSNumber class]])
        {
          int ci = [o intValue];
          r = [MPItem row:[NSString stringWithUTF8String:MPCategories[ci].label] subtitle:@"Find nearby"
                    glyph:[NSString stringWithUTF8String:MPCategories[ci].glyph] color:catColor(ci)];
        }
      else
        {
          MPPlace *p = o;
          if (p->kind == MPPlaceSearch)
            r = [MPItem row:p->query subtitle:@"Recent search" glyph:@"search" color:nil];
          else
            {
              r = [MPItem row:[p title] subtitle:[p subtitle] glyph:p->glyph color:p->color];
              if (p->kind != MPPlacePin || ![[p title] isEqual:@"My Location"])
                r->detail = [[self distanceTo:p] retain];
            }
        }
      r->selected = ((int)i == suggestionSel);
      r->tag = (int)i;
      [it addObject:[r target:self action:@selector(suggestionClicked:) object:o]];
    }
  if (![it count] && [self pageType] == MPPageDirections)
    [it addObject:[MPItem note:@"Type a place or address."]];
  return it;
}

- (void)suggestionClicked:(MPItem *)it { [self chooseSuggestion:it->object]; }

- (void)chooseSuggestion:(id)o
{
  [typeTimer invalidate]; typeTimer = nil;
  [[MPServices shared] cancelSearches];
  NSTextField *f = activeField;
  if ([self pageType] == MPPageDirections && f != [search field])
    {
      NSUInteger idx = NSNotFound, i;
      for (i = 0; i < [dirFields count]; i++)
        if ([[dirFields objectAtIndex:i] field] == f) idx = i;
      if (idx == NSNotFound || ![o isKindOfClass:[MPPlace class]]) return;
      MPPlace *p = o;
      if (p->kind == MPPlaceSearch) { [f setStringValue:p->query]; return; }
      [waypoints replaceObjectAtIndex:idx withObject:p];
      [f setStringValue:[p title]];
      suggesting = NO;
      [[self window] makeFirstResponder:map];
      [self rebuildDirHeader];
      [self computeRoute];
      return;
    }
  suggesting = NO;
  if ([o isKindOfClass:[NSString class]]) { [self runSearch:o]; return; }
  if ([o isKindOfClass:[NSNumber class]]) { [self searchCategory:[o intValue]]; return; }
  MPPlace *p = o;
  if (p->kind == MPPlaceSearch) { [[search field] setStringValue:p->query]; [self runSearch:p->query]; return; }
  [[search field] setStringValue:[p title]];
  [[self window] makeFirstResponder:map];
  [self showPlace:p];
}

- (void)fieldAction:(NSTextField *)c
{
  /* Return pressed (GNUstep ends editing instead of sending insertNewline:) */
  if (handledReturn) { handledReturn = NO; return; }
  [self control:c textView:nil doCommandBySelector:@selector(insertNewline:)];
}

- (BOOL)control:(NSControl *)c textView:(NSTextView *)tv doCommandBySelector:(SEL)sel
{
  if (sel == @selector(insertNewline:) && tv) handledReturn = YES;
  if (sel == @selector(moveDown:) || sel == @selector(moveUp:))
    {
      if (!suggesting || ![suggestions count]) return NO;
      int n = (int)[suggestions count];
      suggestionSel += (sel == @selector(moveDown:)) ? 1 : -1;
      if (suggestionSel < -1) suggestionSel = n - 1;
      if (suggestionSel >= n) suggestionSel = -1;
      NSArray *items = [self suggestionItems];
      [list setItems:items keepOffset:YES];
      if (suggestionSel >= 0) [list scrollItemVisible:[items objectAtIndex:suggestionSel]];
      return YES;
    }
  if (sel == @selector(insertNewline:))
    {
      if (suggesting && suggestionSel >= 0 && suggestionSel < (int)[suggestions count])
        { [self chooseSuggestion:[suggestions objectAtIndex:suggestionSel]]; return YES; }
      NSString *q = [[(NSTextField *)c stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      if ((NSTextField *)c == [search field])
        {
          if ([q length]) [self runSearch:q];
        }
      else if ([suggestions count])
        {
          /* first real place */
          NSEnumerator *e = [suggestions objectEnumerator];
          id o;
          while ((o = [e nextObject]))
            if ([o isKindOfClass:[MPPlace class]]) { [self chooseSuggestion:o]; break; }
        }
      return YES;
    }
  if (sel == @selector(cancelOperation:) || sel == @selector(complete:))
    {
      if ((NSTextField *)c == [search field])
        {
          [(NSTextField *)c setStringValue:@""];
          suggesting = NO;
          [[self window] makeFirstResponder:map];
          [self render];
        }
      else
        {
          suggesting = NO;
          [[self window] makeFirstResponder:map];
          [self render];
        }
      return YES;
    }
  return NO;
}

- (void)runSearch:(NSString *)q
{
  [typeTimer invalidate]; typeTimer = nil;
  suggesting = NO;
  [[self window] makeFirstResponder:map];
  int ci = [MPServices categoryIndexForQuery:q];
  [[search field] setStringValue:q];
  [[MPStore shared] addRecentSearch:q];
  if (ci >= 0) { [self searchCategory:ci]; return; }
  [list setItems:[NSArray arrayWithObject:[MPItem note:@"Searching…"]]];
  [[MPServices shared] search:q near:[map usableCenterCoord] zoom:[map zoom]
                       target:self action:@selector(gotSearchResults:)];
  [[NSUserDefaults standardUserDefaults] setObject:q forKey:@"MPLastQuery"];
}

- (void)gotSearchResults:(NSArray *)res
{
  NSString *q = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLastQuery"];
  if (!res)
    {
      [list setItems:[NSArray arrayWithObject:[MPItem note:@"Search is unavailable right now. Check your network connection."]]];
      return;
    }
  if ([res count] == 1) { [self showPlace:[res objectAtIndex:0]]; return; }
  [self showResults:res title:q fit:YES];
}

- (void)searchCategory:(int)ci
{
  MPCoord mn, mx;
  [map visibleMin:&mn max:&mx];
  NSString *label = [NSString stringWithUTF8String:MPCategories[ci].label];
  [[search field] setStringValue:label];
  [[self window] makeFirstResponder:map];
  suggesting = NO;
  [list setItems:[NSArray arrayWithObject:[MPItem note:[NSString stringWithFormat:@"Finding %@ nearby…", [label lowercaseString]]]]];
  [[NSUserDefaults standardUserDefaults] setObject:label forKey:@"MPLastQuery"];
  [[NSUserDefaults standardUserDefaults] setInteger:ci forKey:@"MPLastCategory"];
  [[MPServices shared] nearby:ci min:mn max:mx center:[map usableCenterCoord]
                       target:self action:@selector(gotCategoryResults:)];
}

- (void)gotCategoryResults:(NSArray *)res
{
  NSString *label = [[NSUserDefaults standardUserDefaults] stringForKey:@"MPLastQuery"];
  if (!res)
    {
      [list setItems:[NSArray arrayWithObject:[MPItem note:@"The places service (Overpass) is busy. Please try again in a moment."]]];
      return;
    }
  if (![res count])
    {
      [list setItems:[NSArray arrayWithObjects:[MPItem note:[NSString stringWithFormat:@"No %@ found in this area. Zoom out or move the map and try again.", [label lowercaseString]]], nil]];
      return;
    }
  [self showResults:res title:label fit:NO];
  [self fitPlaces:[res subarrayWithRange:NSMakeRange(0, MIN([res count], 25))]];
  [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"MPLastWasCategory"];
}

- (void)searchThisArea:(id)sender
{
  [searchHere setHidden:YES];
  NSDictionary *pg = [self page];
  if ([self pageType] != MPPageResults) return;
  int ci = [[pg objectForKey:@"category"] intValue] - 1;
  MPCoord mn, mx;
  [map visibleMin:&mn max:&mx];
  if (ci >= 0)
    {
      [list setItems:[NSArray arrayWithObject:[MPItem note:@"Searching this area…"]]];
      [[MPServices shared] nearby:ci min:mn max:mx center:[map usableCenterCoord]
                           target:self action:@selector(gotAreaResults:)];
    }
  else
    [[MPServices shared] search:[pg objectForKey:@"title"] near:[map usableCenterCoord] zoom:[map zoom]
                         target:self action:@selector(gotAreaResults:)];
}

- (void)gotAreaResults:(NSArray *)res
{
  if (![res count]) { [list setItems:[NSArray arrayWithObject:[MPItem note:@"Nothing found in this area."]]]; return; }
  NSMutableDictionary *pg = [self page];
  [pg setObject:res forKey:@"obj"];
  [self setMarkersFor:res];
  [self render];
}

- (void)showResults:(NSArray *)places title:(NSString *)t fit:(BOOL)fit
{
  if ([self pageType] == MPPageResults || [self pageType] == MPPagePlace)
    while ([stack count] > 1 && [self pageType] != MPPageHome) [stack removeLastObject];
  [self pushPage:MPPageResults object:places];
  NSMutableDictionary *pg = [self page];
  [pg setObject:t forKey:@"title"];
  int ci = -1, i;
  for (i = 0; i < MPCategoryCount; i++)
    if ([t isEqualToString:[NSString stringWithUTF8String:MPCategories[i].label]]) ci = i;
  [pg setObject:[NSNumber numberWithInt:ci + 1] forKey:@"category"];
  [self render];
  if (fit && [places count])
    {
      /* fit the cluster around the best match, not every far-away namesake */
      MPPlace *first = [places objectAtIndex:0];
      NSMutableArray *near = [NSMutableArray array];
      NSEnumerator *e = [places objectEnumerator];
      MPPlace *p;
      while ((p = [e nextObject]) && [near count] < 12)
        if (MPDistance(p->coord, first->coord) < 25000) [near addObject:p];
      [self fitPlaces:near];
    }
}

- (NSArray *)resultItems
{
  NSDictionary *pg = [self page];
  NSArray *res = [pg objectForKey:@"obj"];
  NSMutableArray *a = [NSMutableArray array];
  MPItem *t = [[MPItem title:[pg objectForKey:@"title"]
                    subtitle:[NSString stringWithFormat:@"%lu result%s", (unsigned long)[res count], [res count] == 1 ? "" : "s"]]
                target:self action:@selector(closeResults:) object:nil];
  t->closeButton = YES;
  [a addObject:t];
  NSEnumerator *e = [res objectEnumerator];
  MPPlace *p;
  while ((p = [e nextObject]))
    {
      NSString *sub = [p subtitle];
      NSString *oh = [p tag:@"opening_hours"];
      if (oh)
        {
          MPOpeningHours *h = [MPOpeningHours parse:oh];
          if ([h parsed])
            {
              BOOL open; NSString *st = [h statusLine:&open];
              NSString *cat = p->category ? p->category : @"";
              sub = [NSString stringWithFormat:@"%@%@%@", cat, [cat length] ? @" · " : @"",
                              [[st componentsSeparatedByString:@" · "] objectAtIndex:0]];
            }
        }
      MPItem *r = [MPItem row:[p title] subtitle:sub glyph:p->glyph color:p->color];
      r->detail = [[self distanceTo:p] retain];
      [a addObject:[r target:self action:@selector(resultClicked:) object:p]];
    }
  return a;
}

- (void)closeResults:(MPItem *)it { [self goHome]; }
- (void)resultClicked:(MPItem *)it { [self showPlace:it->object]; }

/* ---------------- place card ---------------- */

- (void)showPlace:(MPPlace *)p { [self showPlace:p fly:YES]; }

- (void)showPlace:(MPPlace *)p fly:(BOOL)fly
{
  if (p->kind != MPPlacePin || ![[p title] isEqual:@"My Location"]) [[MPStore shared] addRecent:p];
  [self pushPage:MPPagePlace object:p];
  if (fly)
    {
      if (p->hasExtent && p->kind == MPPlaceArea)
        [map fitMin:p->extentMin max:p->extentMax animated:YES maxZoom:17];
      else
        {
          double z = MAX([map zoom], p->kind == MPPlaceArea ? 13 : 16.5);
          if (p->kind == MPPlaceArea && [map zoom] > 14) z = [map zoom];
          [map flyTo:p->coord zoom:z];
        }
    }
  if (!p->detailsLoaded && [p osmKey])
    [[MPServices shared] details:p target:self action:@selector(placeUpdated:)];
  else if (p->detailsLoaded)
    [self fetchWiki:p];
}

- (void)fetchWiki:(MPPlace *)p
{
  if (!p->wikiExtract && ([p tag:@"wikipedia"] || [p tag:@"wikidata"]))
    [[MPServices shared] wikipedia:p target:self action:@selector(placeWikiUpdated:)];
}

- (void)placeUpdated:(MPPlace *)p
{
  if ([self currentPlace] == p && !suggesting) [self renderKeepingOffset];
  [map setNeedsDisplay:YES];
  [self fetchWiki:p];
}

- (void)placeWikiUpdated:(MPPlace *)p
{
  if ([self currentPlace] == p && !suggesting) [self renderKeepingOffset];
}

static NSString *yesNo(NSString *v)
{
  if ([v isEqual:@"yes"]) return @"Yes";
  if ([v isEqual:@"no"]) return @"No";
  if ([v isEqual:@"limited"]) return @"Limited";
  return [[v stringByReplacingOccurrencesOfString:@"_" withString:@" "] capitalizedString];
}

- (NSArray *)placeItems
{
  MPPlace *p = [[self page] objectForKey:@"obj"];
  NSMutableArray *a = [NSMutableArray array];
  NSString *sub;
  NSString *dist = [self distanceTo:p];
  if (p->kind == MPPlacePin) sub = [NSString stringWithFormat:@"%@ · %@", [p title], dist];
  if (p->category && p->kind != MPPlacePin) sub = [NSString stringWithFormat:@"%@ · %@", p->category, dist];
  else if (p->kind != MPPlacePin) sub = dist;
  if (p->kind == MPPlacePin) sub = [NSString stringWithFormat:@"%@", dist];
  MPItem *t = [[MPItem title:[p title] subtitle:sub] target:self action:@selector(closePlace:) object:p];
  t->closeButton = YES;
  NSString *oh = [p tag:@"opening_hours"];
  MPOpeningHours *hours = oh ? [MPOpeningHours parse:oh] : nil;
  if ([hours parsed])
    {
      BOOL open; NSString *st = [hours statusLine:&open];
      t->detail = [st retain];
      t->textColor = [(open ? MPHex(0x2F8B50) : MPHex(0xBE3A30)) retain];
    }
  [a addObject:t];

  /* action buttons */
  NSMutableArray *acts = [NSMutableArray array];
  NSMutableArray *keys = [NSMutableArray array];
  NSDictionary *d = [self chip:@"Directions" sub:nil glyph:MPModeGlyph(mode) color:nil filled:YES];
  [acts addObject:d]; [keys addObject:@"directions"];
  NSString *phone = [p tag:@"phone"] ? [p tag:@"phone"] : [p tag:@"contact:phone"];
  NSString *web = [p tag:@"website"] ? [p tag:@"website"] : [p tag:@"contact:website"];
  if (!web) web = [p tag:@"url"];
  if (phone) { [acts addObject:[self chip:@"Call" sub:nil glyph:@"phone" color:nil filled:NO]]; [keys addObject:@"call"]; }
  if (web) { [acts addObject:[self chip:@"Website" sub:nil glyph:@"globe" color:nil filled:NO]]; [keys addObject:@"web"]; }
  if ([acts count] < 5) { [acts addObject:[self chip:@"Share" sub:nil glyph:@"share" color:nil filled:NO]]; [keys addObject:@"share"]; }
  [acts addObject:[self chip:@"More" sub:nil glyph:@"ellipsis" color:nil filled:NO]]; [keys addObject:@"more"];
  while ([acts count] > 5) { [acts removeObjectAtIndex:[acts count] - 2]; [keys removeObjectAtIndex:[keys count] - 2]; }
  MPItem *ai = [[MPItem type:MPItemActions] target:self action:@selector(placeAction:) object:keys];
  ai->chips = [acts retain];
  [a addObject:ai];

  /* wikipedia */
  if (p->wikiImage)
    {
      MPItem *im = [MPItem type:MPItemImage];
      im->image = [p->wikiImage retain];
      [a addObject:[MPItem spacer:6]];
      [a addObject:im];
    }
  if (p->wikiExtract)
    {
      [a addObject:[MPItem section:@"About" link:nil]];
      MPItem *tx = [[MPItem text:p->wikiExtract] target:self action:@selector(openWiki:) object:p];
      tx->footer = [@"Read more on Wikipedia" retain];
      [a addObject:tx];
    }
  else if ([p tag:@"description"])
    {
      [a addObject:[MPItem section:@"About" link:nil]];
      [a addObject:[MPItem text:[p tag:@"description"]]];
    }

  /* details */
  [a addObject:[MPItem section:@"Details" link:nil]];
  if (oh)
    {
      MPItem *h = [[MPItem type:MPItemHours] target:self action:@selector(toggleHours:) object:nil];
      if ([hours parsed])
        {
          BOOL open; NSString *st = [hours statusLine:&open];
          h->subtitle = [st retain];
          h->textColor = [(open ? MPHex(0x2F8B50) : MPHex(0xBE3A30)) retain];
          NSMutableArray *lines = [NSMutableArray array];
          int i;
          for (i = 0; i < 7; i++) [lines addObject:[hours textForDay:i]];
          h->lines = [lines retain];
          h->expanded = hoursExpanded;
          [a addObject:h];
        }
      else
        [a addObject:[MPItem detail:@"Hours" value:oh link:NO]];
    }
  if ([p->address length] && p->kind != MPPlacePin)
    {
      NSMutableString *addr = [NSMutableString string];
      NSDictionary *ap = p->addressParts;
      NSString *road = [ap objectForKey:@"road"];
      if (!road) road = [p tag:@"addr:street"];
      NSString *hn = [ap objectForKey:@"house_number"];
      if (!hn) hn = [p tag:@"addr:housenumber"];
      NSString *pc = [ap objectForKey:@"postcode"], *city = [ap objectForKey:@"city"];
      if (!city) city = [ap objectForKey:@"town"];
      if (!city) city = [ap objectForKey:@"village"];
      if (road) [addr appendFormat:@"%@%@%@\n", road, hn ? @" " : @"", hn ? hn : @""];
      if (pc || city) [addr appendFormat:@"%@%@%@\n", pc ? pc : @"", pc && city ? @" " : @"", city ? city : @""];
      if ([ap objectForKey:@"country"]) [addr appendString:[ap objectForKey:@"country"]];
      NSString *s = [addr length] ? [addr stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]] : p->address;
      MPItem *ad = [[MPItem detail:@"Address" value:s link:YES] target:self action:@selector(copyAddress:) object:s];
      ad->glyph = [@"copy" retain];
      ad->textColor = [MPLabel() retain];
      [a addObject:ad];
    }
  if (phone) [a addObject:[[MPItem detail:@"Phone" value:phone link:YES] target:self action:@selector(callPhone:) object:phone]];
  if (web)
    {
      NSString *shown = [[web stringByReplacingOccurrencesOfString:@"https://" withString:@""]
                          stringByReplacingOccurrencesOfString:@"http://" withString:@""];
      if ([shown hasSuffix:@"/"]) shown = [shown substringToIndex:[shown length] - 1];
      [a addObject:[[MPItem detail:@"Website" value:shown link:YES] target:self action:@selector(openLink:) object:web]];
    }
  NSString *email = [p tag:@"email"] ? [p tag:@"email"] : [p tag:@"contact:email"];
  if (email)
    [a addObject:[[MPItem detail:@"Email" value:email link:YES] target:self action:@selector(openLink:)
                                                                  object:[@"mailto:" stringByAppendingString:email]]];
  struct { const char *tag, *label; } extra[] = {
    {"cuisine", "Cuisine"}, {"operator", "Operator"}, {"brand", "Brand"}, {"wheelchair", "Wheelchair Access"},
    {"internet_access", "Wi-Fi"}, {"outdoor_seating", "Outdoor Seating"}, {"takeaway", "Takeaway"},
    {"delivery", "Delivery"}, {"diet:vegetarian", "Vegetarian"}, {"diet:vegan", "Vegan"},
    {"payment:cards", "Cards Accepted"}, {"fee", "Fee"}, {"capacity", "Capacity"}, {"stars", "Stars"},
    {"ele", "Elevation (m)"}, {"population", "Population"}, {"fuel:diesel", "Diesel"}, {"socket:type2", "Type 2 Sockets"},
    {"network", "Network"}, {"start_date", "Built"}, {"architect", "Architect"}, {"denomination", "Denomination"},
    {NULL, NULL}
  };
  int i;
  for (i = 0; extra[i].tag; i++)
    {
      NSString *v = [p tag:[NSString stringWithUTF8String:extra[i].tag]];
      if (!v) continue;
      if (!strcmp(extra[i].tag, "cuisine"))
        v = [[[v stringByReplacingOccurrencesOfString:@";" withString:@", "]
               stringByReplacingOccurrencesOfString:@"_" withString:@" "] capitalizedString];
      else if (strcmp(extra[i].tag, "population") && strcmp(extra[i].tag, "ele") && strcmp(extra[i].tag, "capacity")
               && strcmp(extra[i].tag, "start_date") && strcmp(extra[i].tag, "operator") && strcmp(extra[i].tag, "brand")
               && strcmp(extra[i].tag, "network") && strcmp(extra[i].tag, "architect"))
        v = yesNo(v);
      [a addObject:[MPItem detail:[NSString stringWithUTF8String:extra[i].label] value:v link:NO]];
    }
  MPItem *co = [[MPItem detail:@"Coordinates" value:MPFormatCoord(p->coord) link:YES]
                 target:self action:@selector(copyCoords:) object:p];
  co->glyph = [@"copy" retain];
  co->textColor = [MPLabel() retain];
  [a addObject:co];
  if ([p osmKey])
    [a addObject:[[MPItem detail:@"OpenStreetMap" value:[[p osmURL] stringByReplacingOccurrencesOfString:@"https://www." withString:@""] link:YES]
                   target:self action:@selector(openLink:) object:[p osmURL]]];
  [a addObject:[MPItem spacer:10]];
  MPItem *edit = [[MPItem button:@"Report an Issue / Edit on OSM"] target:self action:@selector(editPlace:) object:p];
  edit->glyph = [@"pencil" retain];
  [a addObject:edit];
  return a;
}

- (void)closePlace:(MPItem *)it
{
  [self back];
  if ([self pageType] == MPPageHome) [[search field] setStringValue:@""];
}

- (void)toggleHours:(MPItem *)it { hoursExpanded = !hoursExpanded; [self renderKeepingOffset]; }
- (void)openWiki:(MPItem *)it { [self openURLString:((MPPlace *)it->object)->wikiURL]; }
- (void)openLink:(MPItem *)it { [self openURLString:it->object]; }
- (void)callPhone:(MPItem *)it
{
  NSString *ph = [[[it->object componentsSeparatedByString:@";"] objectAtIndex:0]
                   stringByReplacingOccurrencesOfString:@" " withString:@""];
  [self copyString:ph];
  [self openURLString:[@"tel:" stringByAppendingString:ph]];
}
- (void)copyAddress:(MPItem *)it { [self copyString:it->object]; }
- (void)copyCoords:(MPItem *)it
{
  MPPlace *p = it->object;
  [self copyString:[NSString stringWithFormat:@"%.6f, %.6f", p->coord.lat, p->coord.lon]];
}
- (void)editPlace:(MPItem *)it
{
  MPPlace *p = it->object;
  NSString *t = [p->osmType isEqual:@"N"] ? @"node" : [p->osmType isEqual:@"W"] ? @"way" : [p->osmType isEqual:@"R"] ? @"relation" : nil;
  if (t && p->osmId)
    [self openURLString:[NSString stringWithFormat:@"https://www.openstreetmap.org/edit?%@=%lld", t, p->osmId]];
  else
    [self openURLString:[NSString stringWithFormat:@"https://www.openstreetmap.org/note/new#map=18/%.6f/%.6f", p->coord.lat, p->coord.lon]];
}

- (void)popupMenu:(NSMenu *)m
{
  NSEvent *e = [NSApp currentEvent];
  [NSMenu popUpContextMenu:m withEvent:e forView:list];
}

- (NSMenuItem *)menu:(NSMenu *)m add:(NSString *)t sel:(SEL)s obj:(id)o
{
  NSMenuItem *i = [m addItemWithTitle:t action:s keyEquivalent:@""];
  [i setTarget:self]; [i setRepresentedObject:o];
  return i;
}

- (void)placeAction:(MPItem *)it
{
  MPPlace *p = [self currentPlace];
  NSString *k = [it->object objectAtIndex:it->clicked];
  if ([k isEqual:@"directions"]) [self openDirectionsTo:p from:nil];
  else if ([k isEqual:@"call"])
    {
      NSString *ph = [p tag:@"phone"] ? [p tag:@"phone"] : [p tag:@"contact:phone"];
      MPItem *x = [MPItem type:MPItemDetail]; x->object = [ph retain];
      [self callPhone:x];
    }
  else if ([k isEqual:@"web"])
    {
      NSString *w = [p tag:@"website"] ? [p tag:@"website"] : [p tag:@"contact:website"];
      [self openURLString:w ? w : [p tag:@"url"]];
    }
  else if ([k isEqual:@"share"]) [self shareMenu:p];
  else if ([k isEqual:@"more"])
    {
      NSMenu *m = [[[NSMenu alloc] initWithTitle:@"More"] autorelease];
      [self menu:m add:@"Share…" sel:@selector(shareFromMenu:) obj:p];
      [m addItem:[NSMenuItem separatorItem]];
      [self menu:m add:@"Directions From Here" sel:@selector(directionsFromMenu:) obj:p];
      [m addItem:[NSMenuItem separatorItem]];
      [self menu:m add:@"Open in OpenStreetMap" sel:@selector(osmFromMenu:) obj:p];
      [self menu:m add:@"Edit on OpenStreetMap" sel:@selector(editFromMenu:) obj:p];
      if (p->kind == MPPlacePin)
        { [m addItem:[NSMenuItem separatorItem]]; [self menu:m add:@"Remove Pin" sel:@selector(removePinFromMenu:) obj:p]; }
      [self popupMenu:m];
    }
}

- (void)shareMenu:(MPPlace *)p
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle:@"Share"] autorelease];
  [self menu:m add:@"Copy Link" sel:@selector(copyLinkFromMenu:) obj:p];
  [self menu:m add:@"Copy Address" sel:@selector(copyAddressFromMenu:) obj:p];
  [self menu:m add:@"Copy Coordinates" sel:@selector(copyCoordsFromMenu:) obj:p];
  [self menu:m add:@"Copy geo: URI" sel:@selector(copyGeoFromMenu:) obj:p];
  [m addItem:[NSMenuItem separatorItem]];
  [self menu:m add:@"Email…" sel:@selector(emailFromMenu:) obj:p];
  [self menu:m add:@"Open in Browser" sel:@selector(osmFromMenu:) obj:p];
  [self popupMenu:m];
}

- (void)shareFromMenu:(id)s { [self shareMenu:[s representedObject]]; }
- (void)copyLinkFromMenu:(id)s { [self copyString:[[s representedObject] shareURL]]; }
- (void)copyAddressFromMenu:(id)s
{
  MPPlace *p = [s representedObject];
  [self copyString:[NSString stringWithFormat:@"%@\n%@", [p title], p->address ? p->address : MPFormatCoord(p->coord)]];
}
- (void)copyCoordsFromMenu:(id)s
{
  MPPlace *p = [s representedObject];
  [self copyString:[NSString stringWithFormat:@"%.6f, %.6f", p->coord.lat, p->coord.lon]];
}
- (void)copyGeoFromMenu:(id)s
{
  MPPlace *p = [s representedObject];
  [self copyString:[NSString stringWithFormat:@"geo:%.6f,%.6f", p->coord.lat, p->coord.lon]];
}
- (void)emailFromMenu:(id)s
{
  MPPlace *p = [s representedObject];
  [self openURLString:[NSString stringWithFormat:@"mailto:?subject=%@&body=%@", MPURLEncode([p title]),
                                MPURLEncode([NSString stringWithFormat:@"%@\n%@\n%@", [p title],
                                                      p->address ? p->address : @"", [p shareURL]])]];
}
- (void)osmFromMenu:(id)s { [self openURLString:[[s representedObject] osmURL]]; }
- (void)editFromMenu:(id)s { MPItem *x = [MPItem type:MPItemButton]; x->object = [[s representedObject] retain]; [self editPlace:x]; }
- (void)directionsFromMenu:(id)s { [self openDirectionsTo:nil from:[s representedObject]]; }
- (void)removePinFromMenu:(id)s
{
  MPAnnotation *a = [map annotationForPlace:[s representedObject]];
  if (a) [map removeAnnotation:a];
  [self back];
}

/* ---------------- map interaction ---------------- */

- (void)annotationClicked:(MPAnnotation *)a
{
  MPPlace *p = a->place;
  if ([self pageType] == MPPageDirections) return;
  if ([self currentPlace] == p) return;
  [self showPlace:p fly:NO];
}

- (void)poiClicked:(MPPlace *)p
{
  MPPageType t = [self pageType];
  if (t == MPPageDirections) return;
  if (t == MPPageHome || t == MPPageRecents) [self clearNonRouteMarkers];
  if (t == MPPagePlace && [self currentPlace]->kind != MPPlacePin) [self back];
  [self showPlace:p fly:NO];
}

- (void)routeClicked:(int)i
{
  if ([self pageType] != MPPageDirections || i >= (int)[routes count]) return;
  selRoute = i; selStep = -1;
  [map setRoutes:routes selected:selRoute];
  [self fetchElevation];
  [self renderKeepingOffset];
}

- (void)emptyMapClicked:(MPCoord)c
{
  MPPageType t = [self pageType];
  if (suggesting)
    {
      suggesting = NO;
      [[self window] makeFirstResponder:map];
      [self render];
      return;
    }
  if (t == MPPagePlace)
    {
      MPPlace *p = [self currentPlace];
      [self back];
      if (p->kind == MPPlacePin)
        {
          MPAnnotation *a = [map annotationForPlace:p];
          if (a && [self pageType] != MPPageResults) [map removeAnnotation:a];
        }
      return;
    }
  if (t == MPPageDirections) return;
  if ([map zoom] >= 15) [self identifyAt:c];
}

- (void)identifyAt:(MPCoord)c
{
  double r = 22 * [map metresPerPixel];
  double dlat = r / 111320.0, dlon = r / (111320.0 * cos(c.lat * M_PI / 180));
  MPCoord mn = MPCoordMake(c.lat - dlat, c.lon - dlon), mx = MPCoordMake(c.lat + dlat, c.lon + dlon);
  [[MPServices shared] nearbyQuery:@"[~\"^(amenity|shop|tourism|leisure|historic|railway|aeroway|office|craft|healthcare|public_transport)$\"~\".\"]"
                               min:mn max:mx center:c target:self action:@selector(identified:)];
}

- (void)identified:(NSArray *)res
{
  if (![res count]) return;
  MPPageType t = [self pageType];
  if (t != MPPageHome && t != MPPageResults && t != MPPageRecents) return;
  MPPlace *p = [res objectAtIndex:0];
  if (t == MPPageHome || t == MPPageRecents) [self clearNonRouteMarkers];
  [self showPlace:p fly:NO];
}

- (void)reverseGeocodeAndShow:(MPCoord)c pin:(BOOL)pin
{
  MPPlace *p = [MPPlace pinAt:c];
  if (!pin) { [p->name release]; p->name = [@"Locating…" retain]; }
  [self showPlace:p fly:NO];
  [[MPServices shared] reverse:c target:self action:@selector(reversed:)];
  [[NSUserDefaults standardUserDefaults] setObject:[NSArray arrayWithObjects:[NSNumber numberWithDouble:c.lat],
                                                            [NSNumber numberWithDouble:c.lon], nil]
                                            forKey:@"MPReverseCoord"];
  pinPending = p;
}

- (void)reversed:(MPPlace *)r
{
  MPPlace *p = pinPending;
  if (!p || [self currentPlace] != p) return;
  if (r)
    {
      if ([p->name isEqual:@"Locating…"] && [r->name length])
        {
          /* "What's here?": show the reverse-geocoded place itself */
          r->coord = p->coord;
          MPAnnotation *a = [map annotationForPlace:p];
          if (a) [map removeAnnotation:a];
          [stack removeLastObject];
          pinPending = nil;
          [self showPlace:r fly:NO];
          return;
        }
      [p->address release];
      p->address = [[NSString stringWithFormat:@"%@%@%@", r->address ? r->address : @"",
                              [r->address length] ? @"\n" : @"", MPFormatCoord(p->coord)] retain];
      if ([r->name length] && r->kind == MPPlaceAddress)
        { [p->name release]; p->name = [[NSString stringWithFormat:@"Dropped Pin"] retain]; }
      [p->addressParts release]; p->addressParts = [r->addressParts retain];
      if (!p->address) p->address = [MPFormatCoord(p->coord) retain];
    }
  p->detailsLoaded = YES;
  if ([self currentPlace] == p) [self renderKeepingOffset];
}

- (void)mapRegionChanged
{
  if ([self pageType] == MPPageResults && [[[self page] objectForKey:@"category"] intValue] > 0 && !suggesting)
    {
      /* offer to search again when the results are mostly out of view */
      NSArray *res = [[self page] objectForKey:@"obj"];
      MPCoord mn, mx;
      [map visibleMin:&mn max:&mx];
      int in = 0;
      NSEnumerator *e = [res objectEnumerator];
      MPPlace *p;
      while ((p = [e nextObject]))
        if (p->coord.lat > mn.lat && p->coord.lat < mx.lat && p->coord.lon > mn.lon && p->coord.lon < mx.lon) in++;
      [searchHere setHidden:(in >= (int)MIN([res count], 3))];
    }
  else
    [searchHere setHidden:YES];
}

/* ---------------- directions ---------------- */

- (void)openDirectionsTo:(MPPlace *)dest from:(MPPlace *)src
{
  [waypoints removeAllObjects];
  MPPlace *me = [self myLocationPlace];
  [waypoints addObject:src ? (id)src : (me && dest ? (id)me : (id)[NSNull null])];
  [waypoints addObject:dest ? (id)dest : (src && me ? (id)me : (id)[NSNull null])];
  [routes release]; routes = nil;
  [routeStatus release]; routeStatus = nil;
  selRoute = 0; showSteps = NO; selStep = -1;
  [self rebuildDirHeader];
  [self pushPage:MPPageDirections object:nil];
  [self computeRoute];
  NSUInteger i;
  for (i = 0; i < [waypoints count]; i++)
    if ([waypoints objectAtIndex:i] == [NSNull null])
      { [[self window] makeFirstResponder:[[dirFields objectAtIndex:i] field]]; break; }
}

- (NSButton *)button:(NSString *)title glyph:(NSString *)g frame:(NSRect)r action:(SEL)sel
{
  NSButton *bt = [[[NSButton alloc] initWithFrame:r] autorelease];
  [bt setButtonType:NSMomentaryPushInButton];
  [bt setTitle:title ? title : @""];
  [bt setFont:MPUIFont(0, NO)];
  if (g) { [bt setImage:MPGlyphImage(g, 14, nil)]; [bt setImagePosition:title ? NSImageLeft : NSImageOnly]; }
  [bt setTarget:self]; [bt setAction:sel];
  return bt;
}

- (void)rebuildDirHeader
{
  NSArray *old = [[[dirHeader subviews] copy] autorelease];
  NSEnumerator *e = [old objectEnumerator];
  NSView *v;
  /* keep the text of fields being edited */
  NSMutableArray *texts = [NSMutableArray array];
  NSEnumerator *fe = [dirFields objectEnumerator];
  MPSearchField *sf;
  while ((sf = [fe nextObject])) [texts addObject:[[sf field] stringValue]];
  while ((v = [e nextObject])) [v removeFromSuperview];
  [dirFields removeAllObjects];
  CGFloat W = [self bounds].size.width - 1;
  CGFloat y = 8;
  /* title row */
  NSTextField *tl = [[[NSTextField alloc] initWithFrame:NSMakeRect(PADX, y, W - 2 * PADX - 30, 20)] autorelease];
  [tl setStringValue:@"Directions"]; [tl setBezeled:NO]; [tl setDrawsBackground:NO];
  [tl setEditable:NO]; [tl setSelectable:NO]; [tl setFont:MPUIFont(15, YES)];
  [dirHeader addSubview:tl];
  NSButton *cb = [self button:nil glyph:@"xmark" frame:NSMakeRect(W - PADX - 22, y, 22, 22) action:@selector(closeDirections:)];
  [cb setToolTip:@"Close directions"];
  [dirHeader addSubview:cb];
  y += 30;
  NSUInteger i, n = [waypoints count];
  CGFloat fw = W - 2 * PADX - 28;
  for (i = 0; i < n; i++)
    {
      id w = [waypoints objectAtIndex:i];
      NSString *ph = i == 0 ? @"Choose start" : (i == n - 1 ? @"Choose destination" : @"Add stop");
      MPSearchField *f = [[[MPSearchField alloc] initWithFrame:NSMakeRect(PADX, y, fw, 22)
                                                        owner:self placeholder:ph] autorelease];
      NSString *g = i == 0 ? @"dot" : (i == n - 1 ? @"pin" : @"dot");
      NSColor *c = i == 0 ? MPHex(0x3F72D4) : (i == n - 1 ? MPHex(0xD4473C) : MPHex(0xDE8A2E));
      if (w != [NSNull null] && [[w title] isEqual:@"My Location"]) { g = @"location"; c = MPAccent(); }
      [f setGlyph:g color:c];
      if (w != [NSNull null]) [[f field] setStringValue:[w title]];
      else if (i < [texts count]) [[f field] setStringValue:[texts objectAtIndex:i]];
      [dirHeader addSubview:f];
      [dirFields addObject:f];
      if (n > 2)
        {
          NSButton *rb = [self button:nil glyph:@"minus" frame:NSMakeRect(W - PADX - 22, y, 22, 22) action:@selector(removeStop:)];
          [rb setTag:(NSInteger)i];
          [rb setToolTip:@"Remove this stop"];
          [dirHeader addSubview:rb];
        }
      y += 28;
    }
  if (n == 2)
    {
      NSButton *sw = [self button:nil glyph:@"swap" frame:NSMakeRect(W - PADX - 22, y - 28 * 2 + 14, 22, 22)
                           action:@selector(swapWaypoints:)];
      [sw setToolTip:@"Swap start and destination"];
      [dirHeader addSubview:sw];
    }
  if (n < 7)
    {
      [dirHeader addSubview:[self button:@"Add Stop" glyph:@"plus" frame:NSMakeRect(PADX, y, 96, 22) action:@selector(addStop:)]];
      y += 28;
    }
  /* transport modes: a row of toggle buttons */
  CGFloat bw = (W - 2 * PADX - 4) / 3;
  for (i = 0; i < 3; i++)
    {
      NSButton *mb = [self button:MPModeName((MPTravelMode)i) glyph:MPModeGlyph((MPTravelMode)i)
                            frame:NSMakeRect(PADX + i * (bw + 2), y, bw, 24) action:@selector(modeButton:)];
      [mb setButtonType:NSPushOnPushOffButton];
      [mb setState:(int)i == (int)mode ? NSOnState : NSOffState];
      [mb setTag:(NSInteger)i];
      [dirHeader addSubview:mb];
    }
  y += 32;
  NSRect hf = [dirHeader frame];
  hf.size = NSMakeSize(W, y);
  [dirHeader setFrame:hf];
  [self layoutHeader];
}

- (void)modeButton:(NSButton *)b { [self setDirectionsMode:(MPTravelMode)[b tag]]; }

- (void)closeDirections:(id)s { [self back]; }

- (void)swapWaypoints:(id)s
{
  NSUInteger n = [waypoints count];
  if (n < 2) return;
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [waypoints reverseObjectEnumerator];
  id o;
  while ((o = [e nextObject])) [r addObject:o];
  [waypoints setArray:r];
  [self rebuildDirHeader];
  [self computeRoute];
}

- (void)addStop:(id)s
{
  [waypoints insertObject:[NSNull null] atIndex:[waypoints count] - 1];
  [self rebuildDirHeader];
  [[self window] makeFirstResponder:[[dirFields objectAtIndex:[waypoints count] - 2] field]];
  [self render];
}

- (void)removeStop:(id)s
{
  NSUInteger i = [s tag];
  if ([waypoints count] <= 2 || i >= [waypoints count]) return;
  [waypoints removeObjectAtIndex:i];
  [self rebuildDirHeader];
  [self computeRoute];
}

- (void)setDirectionsMode:(MPTravelMode)m
{
  mode = m;
  [[NSUserDefaults standardUserDefaults] setInteger:m forKey:@"MPDefaultMode"];
  if ([self pageType] == MPPageDirections)
    {
      [self rebuildDirHeader];
      [self computeRoute];
    }
  else if ([self pageType] == MPPagePlace) [self renderKeepingOffset];
}

- (BOOL)waypointsComplete
{
  NSEnumerator *e = [waypoints objectEnumerator];
  id o;
  while ((o = [e nextObject])) if (o == [NSNull null]) return NO;
  return [waypoints count] >= 2;
}

- (void)computeRoute
{
  [routes release]; routes = nil;
  [routeStatus release]; routeStatus = nil;
  selStep = -1;
  [map setRoutes:nil selected:0];
  [self updateDirectionsMap:NO];
  if (![self waypointsComplete]) { routing = NO; [self render]; return; }
  routing = YES;
  [self render];
  [[MPRouter shared] route:waypoints mode:mode target:self action:@selector(gotRoutes:)];
}

- (void)gotRoutes:(id)res
{
  routing = NO;
  if ([self pageType] != MPPageDirections) return;
  if ([res isKindOfClass:[NSString class]])
    {
      [routeStatus release]; routeStatus = [res copy];
      [self render];
      return;
    }
  [routes release]; routes = [res retain];
  selRoute = 0;
  [map setRoutes:routes selected:0];
  [self updateDirectionsMap:YES];
  [self fetchElevation];
  [self render];
}

- (void)fetchElevation
{
  if (selRoute >= (int)[routes count]) return;
  MPRoute *r = [routes objectAtIndex:selRoute];
  if (r->mode != MPModeDrive && !r->elevations)
    [[MPRouter shared] elevationFor:r target:self action:@selector(gotElevation:)];
}

- (void)gotElevation:(MPRoute *)r
{
  if ([self pageType] == MPPageDirections && [routes containsObject:r]) [self renderKeepingOffset];
}

- (void)updateDirectionsMap:(BOOL)fit
{
  NSMutableArray *a = [NSMutableArray array];
  NSUInteger i, n = [waypoints count];
  for (i = 0; i < n; i++)
    {
      id w = [waypoints objectAtIndex:i];
      if (w == [NSNull null]) continue;
      MPAnnStyle st = i == 0 ? MPAnnStart : (i == n - 1 ? MPAnnEnd : MPAnnStop);
      MPAnnotation *an = [MPAnnotation annotationWithPlace:w style:st];
      an->number = (int)i;
      [a addObject:an];
    }
  [map setAnnotations:a];
  if (fit && [routes count])
    {
      MPRoute *r = [routes objectAtIndex:selRoute];
      MPCoord mn, mx;
      MPCoordBounds([r points], [r pointCount], &mn, &mx);
      NSEnumerator *e = [routes objectEnumerator];
      MPRoute *o;
      while ((o = [e nextObject]))
        {
          MPCoord a2, b2;
          MPCoordBounds([o points], [o pointCount], &a2, &b2);
          mn.lat = MIN(mn.lat, a2.lat); mn.lon = MIN(mn.lon, a2.lon);
          mx.lat = MAX(mx.lat, b2.lat); mx.lon = MAX(mx.lon, b2.lon);
        }
      [map fitMin:mn max:mx animated:YES maxZoom:17];
    }
  else if (fit && [a count] >= 1)
    {
      NSMutableArray *pl = [NSMutableArray array];
      NSEnumerator *e = [a objectEnumerator];
      MPAnnotation *an;
      while ((an = [e nextObject])) [pl addObject:an->place];
      [self fitPlaces:pl];
    }
}

- (NSArray *)directionItems
{
  NSMutableArray *a = [NSMutableArray array];
  if (routing) { [a addObject:[MPItem note:@"Finding routes…"]]; return a; }
  if (routeStatus) { [a addObject:[MPItem note:routeStatus]]; return a; }
  if (![self waypointsComplete])
    {
      [a addObject:[MPItem note:@"Choose a start and a destination. You can also right-click the map and pick “Directions From Here” or “Directions To Here”."]];
      return a;
    }
  if (![routes count]) return a;
  NSUInteger i;
  for (i = 0; i < [routes count]; i++)
    {
      MPRoute *r = [routes objectAtIndex:i];
      MPItem *it = [MPItem type:MPItemRoute];
      it->title = [MPFormatDuration(r->duration) retain];
      NSString *via = [r->summary length] ? [NSString stringWithFormat:@" · %@", r->summary] : @"";
      it->subtitle = [[NSString stringWithFormat:@"%@%@", MPFormatDistance(r->distance), via] retain];
      NSMutableArray *flags = [NSMutableArray array];
      [flags addObject:[NSString stringWithFormat:@"Arrive %@", MPFormatClock([NSDate dateWithTimeIntervalSinceNow:r->duration])]];
      if (i == 0 && [routes count] > 1) [flags addObject:@"Fastest"];
      if (r->hasToll) [flags addObject:@"Tolls"];
      if (r->hasFerry) [flags addObject:@"Ferry"];
      if (r->mode == MPModeDrive && r->hasHighway) [flags addObject:@"Highways"];
      if (r->ascent >= 0)
        [flags addObject:[NSString stringWithFormat:@"↑ %@  ↓ %@", MPFormatDistance(r->ascent), MPFormatDistance(r->descent)]];
      it->footer = [[flags componentsJoinedByString:@" · "] retain];
      it->textColor = [MPSecondary() retain];
      it->selected = ((int)i == selRoute);
      it->detail = [((int)i == selRoute && showSteps) ? @"Hide" : @"Steps" retain];
      it->tag = (int)i;
      [a addObject:[it target:self action:@selector(routeCardClicked:) object:nil]];
      if ((int)i == selRoute && showSteps)
        {
          if (r->elevations && [r->elevations length] > 2 * sizeof(double))
            {
              MPItem *el = [MPItem type:MPItemElevation];
              el->values = [r->elevations retain];
              el->title = [[NSString stringWithFormat:@"Elevation · climb %@, descent %@",
                                     MPFormatDistance(r->ascent), MPFormatDistance(r->descent)] retain];
              [a addObject:el];
            }
          NSUInteger k;
          for (k = 0; k < [r->steps count]; k++)
            {
              MPRouteStep *s = [r->steps objectAtIndex:k];
              MPItem *st = [MPItem type:MPItemStep];
              st->glyph = [s->glyph retain];
              st->title = [s->instruction retain];
              if (k > 0)
                {
                  MPRouteStep *prev = [r->steps objectAtIndex:k - 1];
                  if (prev->distance > 0) st->detail = [MPFormatDistance(prev->distance) retain];
                }
              st->selected = ((int)k == selStep);
              st->tag = (int)k;
              [a addObject:[st target:self action:@selector(stepClicked:) object:s]];
            }
        }
    }
  /* options */
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [a addObject:[MPItem section:@"Avoid" link:nil]];
  NSMutableArray *opts = [NSMutableArray array];
  if (mode == MPModeDrive)
    {
      [opts addObject:[NSArray arrayWithObjects:@"Tolls", @"MPAvoidTolls", @"banknote", nil]];
      [opts addObject:[NSArray arrayWithObjects:@"Highways", @"MPAvoidHighways", @"car", nil]];
    }
  else
    [opts addObject:[NSArray arrayWithObjects:@"Hills", @"MPAvoidHills", @"mountain", nil]];
  [opts addObject:[NSArray arrayWithObjects:@"Ferries", @"MPAvoidFerries", @"ship", nil]];
  NSEnumerator *oe = [opts objectEnumerator];
  NSArray *o;
  while ((o = [oe nextObject]))
    {
      MPItem *r = [MPItem row:[o objectAtIndex:0] subtitle:nil glyph:[o objectAtIndex:2] color:nil];
      if ([ud boolForKey:[o objectAtIndex:1]]) r->accessory = [@"checkmark" retain];
      [a addObject:[r target:self action:@selector(toggleAvoid:) object:[o objectAtIndex:1]]];
    }
  [a addObject:[MPItem spacer:8]];
  MPItem *cp = [[MPItem button:@"Copy Directions"] target:self action:@selector(copyDirections:) object:nil];
  cp->glyph = [@"copy" retain];
  [a addObject:cp];
  MPItem *ob = [[MPItem button:@"Open in OpenStreetMap"] target:self action:@selector(openDirectionsOSM:) object:nil];
  ob->glyph = [@"globe" retain];
  [a addObject:ob];
  return a;
}

- (void)routeCardClicked:(MPItem *)it
{
  int i = it->tag;
  if (it->clicked == 0)
    {
      if (i == selRoute) showSteps = !showSteps;
      else { selRoute = i; showSteps = YES; }
    }
  else
    selRoute = i;
  selStep = -1;
  [map setRoutes:routes selected:selRoute];
  [self fetchElevation];
  [self renderKeepingOffset];
}

- (void)stepClicked:(MPItem *)it
{
  MPRouteStep *s = it->object;
  selStep = it->tag;
  [map setHighlightStepRange:NSMakeRange(s->shapeBegin, s->shapeEnd - s->shapeBegin) at:s->coord];
  [map flyTo:s->coord zoom:MAX([map zoom], 16.5)];
  [self renderKeepingOffset];
}

- (void)toggleAvoid:(MPItem *)it
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [ud setBool:![ud boolForKey:it->object] forKey:it->object];
  [self computeRoute];
}

- (void)copyDirections:(MPItem *)it
{
  if (selRoute >= (int)[routes count]) return;
  MPRoute *r = [routes objectAtIndex:selRoute];
  NSMutableString *s = [NSMutableString string];
  NSUInteger i;
  for (i = 0; i < [waypoints count]; i++)
    [s appendFormat:@"%@%@", i ? @" → " : @"", [[waypoints objectAtIndex:i] title]];
  [s appendFormat:@"\n%@", [r textDirections]];
  [self copyString:s];
}

- (void)openDirectionsOSM:(MPItem *)it
{
  if (![self waypointsComplete]) return;
  MPPlace *a = [waypoints objectAtIndex:0], *b = [waypoints lastObject];
  NSString *eng = mode == MPModeWalk ? @"fossgis_valhalla_foot" : mode == MPModeCycle ? @"fossgis_valhalla_bicycle" : @"fossgis_valhalla_car";
  [self openURLString:[NSString stringWithFormat:@"https://www.openstreetmap.org/directions?engine=%@&route=%.6f%%2C%.6f%%3B%.6f%%2C%.6f",
                                eng, a->coord.lat, a->coord.lon, b->coord.lat, b->coord.lon]];
}
@end

/* ------------------------------------------------------------------ */

