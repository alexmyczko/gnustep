#import "MPAppController.h"
#import "MPMapView.h"
#import "MPSidebar.h"
#import "MPControls.h"
#import "MPTiles.h"
#import "MPServices.h"
#import "MPPlace.h"
#import "MPRoute.h"
#import "MPStore.h"
#import "MPUI.h"
#import "MPGlyphs.h"

#define SIDEBAR_W 300.0

@interface MPAppController (Private)
- (void)buildMenu;
- (void)layoutOverlays;
- (void)applyStyle:(MPMapStyle *)s;
- (void)updateRetina;
- (void)runStartupHooks;
- (void)toggleSidebar:(id)s;
- (void)mapViewRegionDidChange:(MPMapView *)v;
@end

/* window content: lays out sidebar and map itself on every resize, instead of
   relying on autoresizing masks plus a frame-change notification */
@interface MPContentView : NSView
{
@public
  id controller;
}
@end
@implementation MPContentView
- (BOOL)isFlipped { return YES; }
- (void)resizeSubviewsWithOldSize:(NSSize)old { [controller layoutOverlays]; }
@end

@implementation MPAppController

- (MPMapView *)map { return map; }
- (MPSidebar *)sidebar { return sidebar; }
- (NSWindow *)window { return window; }

- (void)applicationWillFinishLaunching:(NSNotification *)n
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [ud registerDefaults:[NSDictionary dictionaryWithObjectsAndKeys:
                                       @"auto", @"MPUnits", @"en", @"MPLanguage",
                                       @"explore", @"MPStyle", @"YES", @"MPLocateOnLaunch", nil]];
  [self buildMenu];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSRect fr = NSMakeRect(80, 60, 1320, 860);
  NSString *saved = [ud stringForKey:@"MPWindowFrame"];
  if (saved) fr = NSRectFromString(saved);
  /* never restore a frame smaller than the minimum size or off screen */
  NSRect vis = [[NSScreen mainScreen] visibleFrame];
  fr.size.width = MIN(MAX(fr.size.width, 720), MAX(720, vis.size.width));
  fr.size.height = MIN(MAX(fr.size.height, 480), MAX(480, vis.size.height));
  if (!NSIntersectsRect(fr, vis) || NSMaxX(fr) > NSMaxX(vis) || NSMaxY(fr) > NSMaxY(vis))
    fr.origin = NSMakePoint(NSMinX(vis) + MAX(0, (vis.size.width - fr.size.width) / 2),
                            NSMinY(vis) + MAX(0, (vis.size.height - fr.size.height) / 2));
  window = [[NSWindow alloc] initWithContentRect:fr
                                       styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                 | NSMiniaturizableWindowMask | NSResizableWindowMask
                                         backing:NSBackingStoreBuffered defer:NO];
  [window setTitle:@"Maps"];
  [window setMinSize:NSMakeSize(720, 480)];
  [window setDelegate:self];
  [window setAcceptsMouseMovedEvents:NO];

  /* docked layout: sidebar pane on the left, map on the right */
  NSRect b = [[window contentView] bounds];
  MPContentView *content = [[[MPContentView alloc] initWithFrame:b] autorelease];
  [content setAutoresizesSubviews:YES];
  [window setContentView:content];
  map = [[MPMapView alloc] initWithFrame:NSMakeRect(SIDEBAR_W, 0, MAX(1, b.size.width - SIDEBAR_W), b.size.height)];
  [map setAutoresizingMask:NSViewNotSizable];
  [map setDelegate:self];
  [content addSubview:map];
  [map release];

  [self updateRetina];
  [map setStyle:[MPMapStyle styleWithIdent:[ud stringForKey:@"MPStyle"]]];
  [map setShowScale:![ud boolForKey:@"MPHideScale"]];

  sidebar = [[MPSidebar alloc] initWithFrame:NSMakeRect(0, 0, SIDEBAR_W, b.size.height) map:map app:self];
  [sidebar setAutoresizingMask:NSViewNotSizable];
  [content addSubview:sidebar];
  content->controller = self;
  [sidebar release];
  [map setLeftInset:0];

  topGroup = [[MPButtonGroup alloc] initWithFrame:NSZeroRect target:self];
  [topGroup addGlyph:@"map" action:@selector(toggleStylePicker:) tip:@"Map style"];
  [topGroup addGlyph:@"location" action:@selector(locateMe:) tip:@"Show my location"];
  [map addSubview:topGroup]; [topGroup release];
  zoomGroup = [[MPButtonGroup alloc] initWithFrame:NSZeroRect target:self];
  [zoomGroup addGlyph:@"plus" action:@selector(zoomIn:) tip:@"Zoom in"];
  [zoomGroup addGlyph:@"minus" action:@selector(zoomOut:) tip:@"Zoom out"];
  [map addSubview:zoomGroup]; [zoomGroup release];


  searchHere = [[MPPillButton alloc] initWithTitle:@"Search This Area" glyph:@"search" target:sidebar
                                            action:@selector(searchThisArea:)];
  [searchHere setHidden:YES];
  [map addSubview:searchHere]; [searchHere release];
  [sidebar setSearchHereButton:searchHere];

  /* restore region */
  NSString *c = [ud stringForKey:@"MPLastRegion"];
  BOOL haveRegion = NO;
  if (c)
    {
      NSArray *a = [c componentsSeparatedByString:@","];
      if ([a count] == 3)
        {
          [map setCenter:MPCoordMake([[a objectAtIndex:0] doubleValue], [[a objectAtIndex:1] doubleValue])
                    zoom:[[a objectAtIndex:2] doubleValue] animated:NO];
          haveRegion = YES;
        }
    }
  if (!haveRegion) [map setCenter:MPCoordMake(48.0, 10.0) zoom:4 animated:NO];
  [self layoutOverlays];
  [window makeKeyAndOrderFront:nil];
  [window makeFirstResponder:map];
  if ([ud boolForKey:@"MPLocateOnLaunch"])
    {
      followAfterLocate = !haveRegion;
      [[MPServices shared] locate:self action:@selector(located:)];
    }
  [self performSelector:@selector(runStartupHooks) withObject:nil afterDelay:0.3];

#ifdef MP_SELFTEST
  {
    extern void MPRunSelfTest(MPAppController *);
    if ([ud boolForKey:@"MPSelfTest"]) MPRunSelfTest(self);
  }
#endif
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(id)s { return YES; }

- (void)saveState
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  MPCoord c = [map centerCoord];
  [ud setObject:[NSString stringWithFormat:@"%.6f,%.6f,%.2f", c.lat, c.lon, [map zoom]] forKey:@"MPLastRegion"];
  [ud setObject:NSStringFromRect([window frame]) forKey:@"MPWindowFrame"];
  [ud setObject:[[map style] ident] forKey:@"MPStyle"];
  [ud synchronize];
}

- (void)applicationWillTerminate:(NSNotification *)n { [self saveState]; }
- (void)windowWillClose:(NSNotification *)n { [self saveState]; }

/* ---------------- layout ---------------- */

- (void)layoutOverlays
{
  NSRect cb = [[window contentView] bounds];
  /* narrow windows (e.g. a small tile) give the sidebar at most ~half the width */
  CGFloat sw = sidebarHidden ? 0 : MIN(SIDEBAR_W, MAX(160, floor(cb.size.width * 0.5)));
  [sidebar setHidden:sidebarHidden];
  NSRect sbf = NSMakeRect(0, 0, MAX(sw, 1), cb.size.height);
  if (!NSEqualRects([sidebar frame], sbf)) [sidebar setFrame:sbf];
  [sidebar layoutHeader];
  NSRect mf = NSMakeRect(sw, 0, MAX(1, cb.size.width - sw), cb.size.height);
  if (!NSEqualRects([map frame], mf)) [map setFrame:mf];
  NSRect b = [map bounds];
  NSSize tg = [topGroup frame].size, zg = [zoomGroup frame].size;
  [topGroup setFrameOrigin:NSMakePoint(b.size.width - tg.width - 8, 8)];
  [zoomGroup setFrameOrigin:NSMakePoint(b.size.width - zg.width - 8, 8 + tg.height + 6)];
  NSRect sf = [searchHere frame];
  [searchHere setFrameOrigin:NSMakePoint(round(NSMidX(b) - sf.size.width / 2), 8)];
  [map setNeedsDisplay:YES];
}

/* ---------------- menu ---------------- */

static NSMenuItem *addItem(NSMenu *m, NSString *t, SEL s, NSString *k, id target)
{
  NSMenuItem *i = [m addItemWithTitle:t action:s keyEquivalent:k ? k : @""];
  if (target) [i setTarget:target];
  return i;
}

- (void)buildMenu
{
  NSMenu *main = [[NSMenu alloc] initWithTitle:@"Maps"];
  NSMenu *info = [[[NSMenu alloc] initWithTitle:@"Info"] autorelease];
  addItem(info, @"About Maps", @selector(about:), nil, self);
  addItem(info, @"Preferences…", @selector(showPrefs:), @",", self);
  [main setSubmenu:info forItem:addItem(main, @"Info", NULL, nil, nil)];

  NSMenu *file = [[[NSMenu alloc] initWithTitle:@"File"] autorelease];
  addItem(file, @"Export Map as PNG…", @selector(exportPNG:), @"e", self);
  addItem(file, @"Print…", @selector(printMap:), @"p", self);
  addItem(file, @"Copy Link to This View", @selector(copyViewLink:), @"C", self);
  addItem(file, @"Open in OpenStreetMap.org", @selector(openViewOSM:), nil, self);
  [main setSubmenu:file forItem:addItem(main, @"File", NULL, nil, nil)];

  NSMenu *edit = [[[NSMenu alloc] initWithTitle:@"Edit"] autorelease];
  addItem(edit, @"Cut", @selector(cut:), @"x", nil);
  addItem(edit, @"Copy", @selector(copy:), @"c", nil);
  addItem(edit, @"Paste", @selector(paste:), @"v", nil);
  addItem(edit, @"Select All", @selector(selectAll:), @"a", nil);
  [main setSubmenu:edit forItem:addItem(main, @"Edit", NULL, nil, nil)];

  viewMenu = [[[NSMenu alloc] initWithTitle:@"View"] autorelease];
  NSArray *styles = [MPMapStyle allStyles];
  NSUInteger i;
  for (i = 0; i < [styles count]; i++)
    {
      NSMenuItem *it = addItem(viewMenu, [[styles objectAtIndex:i] name], @selector(styleFromMenu:),
                               [NSString stringWithFormat:@"%lu", (unsigned long)i + 1], self);
      [it setTag:(NSInteger)i];
    }
  [viewMenu addItem:[NSMenuItem separatorItem]];
  addItem(viewMenu, @"Zoom In", @selector(zoomIn:), @"+", self);
  addItem(viewMenu, @"Zoom Out", @selector(zoomOut:), @"-", self);
  addItem(viewMenu, @"Show/Hide Scale", @selector(toggleScale:), nil, self);
  addItem(viewMenu, @"High-Resolution Tiles", @selector(toggleRetina:), nil, self);
  addItem(viewMenu, @"Show/Hide Sidebar", @selector(toggleSidebar:), @"S", self);
  [main setSubmenu:viewMenu forItem:addItem(main, @"View", NULL, nil, nil)];

  NSMenu *go = [[[NSMenu alloc] initWithTitle:@"Map"] autorelease];
  addItem(go, @"Search", @selector(focusSearch:), @"f", self);
  addItem(go, @"Directions", @selector(directions:), @"r", self);
  addItem(go, @"Driving", @selector(modeDrive:), nil, self);
  addItem(go, @"Walking", @selector(modeWalk:), nil, self);
  addItem(go, @"Cycling", @selector(modeCycle:), nil, self);
  [go addItem:[NSMenuItem separatorItem]];
  addItem(go, @"Show My Location", @selector(locateMe:), @"l", self);
  addItem(go, @"Drop Pin at Centre", @selector(dropPin:), @"d", self);
  addItem(go, @"Back", @selector(goBack:), @"[", self);
  addItem(go, @"Home", @selector(goHome:), @"H", self);
  [main setSubmenu:go forItem:addItem(main, @"Map", NULL, nil, nil)];

  NSMenu *win = [[[NSMenu alloc] initWithTitle:@"Window"] autorelease];
  addItem(win, @"Miniaturize", @selector(performMiniaturize:), @"m", nil);
  addItem(win, @"Close", @selector(performClose:), @"w", nil);
  [main setSubmenu:win forItem:addItem(main, @"Windows", NULL, nil, nil)];
  [NSApp setWindowsMenu:win];

  addItem(main, @"Hide", @selector(hide:), @"h", nil);
  addItem(main, @"Quit", @selector(terminate:), @"q", nil);
  [NSApp setMainMenu:main];
  [main release];
}

/* ---------------- actions ---------------- */

- (void)about:(id)s
{
  NSDictionary *opts = [NSDictionary dictionaryWithObjectsAndKeys:
    @"Maps", @"ApplicationName",
    @"1.0", @"ApplicationVersion",
    [MPGlyphs appIconOfSize:64], @"ApplicationIcon",
    @"Map data © OpenStreetMap contributors (ODbL).\n"
    @"Tiles: OpenFreeMap, OpenStreetMap, HOT, CyclOSM, ÖPNVKarte, OpenTopoMap.\n"
    @"Satellite: Sentinel-2 cloudless 2016 by EOX (CC BY 4.0).\n"
    @"Search: Photon (komoot), Nominatim. Places: Overpass API.\n"
    @"Routing: Valhalla on FOSSGIS servers. Summaries: Wikipedia.", @"Copyright", nil];
  [NSApp orderFrontStandardAboutPanelWithOptions:opts];
}

- (void)zoomIn:(id)s { [map zoomBy:1]; }
- (void)zoomOut:(id)s { [map zoomBy:-1]; }
- (void)focusSearch:(id)s { if (sidebarHidden) [self toggleSidebar:nil]; [sidebar focusSearch]; }
- (void)goBack:(id)s { [sidebar back]; }
- (void)goHome:(id)s { [sidebar goHome]; }

- (void)directions:(id)s
{
  if (sidebarHidden) [self toggleSidebar:nil];
  [sidebar openDirectionsTo:[sidebar currentPlace] from:nil];
}
- (void)modeDrive:(id)s { [sidebar setDirectionsMode:MPModeDrive]; }
- (void)modeWalk:(id)s { [sidebar setDirectionsMode:MPModeWalk]; }
- (void)modeCycle:(id)s { [sidebar setDirectionsMode:MPModeCycle]; }

- (void)toggleSidebar:(id)s
{
  sidebarHidden = !sidebarHidden;
  [self layoutOverlays];
}

- (void)toggleScale:(id)s
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [ud setBool:![ud boolForKey:@"MPHideScale"] forKey:@"MPHideScale"];
  [map setShowScale:![ud boolForKey:@"MPHideScale"]];
}

- (void)dropPin:(id)s
{
  [sidebar reverseGeocodeAndShow:[map usableCenterCoord] pin:YES];
}

- (void)toggleStylePicker:(id)s
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle:@"Map Style"] autorelease];
  NSArray *all = [MPMapStyle allStyles];
  NSUInteger i;
  for (i = 0; i < [all count]; i++)
    {
      MPMapStyle *st = [all objectAtIndex:i];
      NSMenuItem *it = [m addItemWithTitle:[st name] action:@selector(styleFromMenu:) keyEquivalent:@""];
      [it setTarget:self]; [it setTag:(NSInteger)i];
      [it setState:[[st ident] isEqual:[[map style] ident]] ? NSOnState : NSOffState];
    }
  [m addItem:[NSMenuItem separatorItem]];
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSMenuItem *sc = [m addItemWithTitle:@"Show Scale" action:@selector(toggleScale:) keyEquivalent:@""];
  [sc setTarget:self]; [sc setState:[ud boolForKey:@"MPHideScale"] ? NSOffState : NSOnState];
  NSMenuItem *hr = [m addItemWithTitle:@"High-Resolution Tiles" action:@selector(toggleRetina:) keyEquivalent:@""];
  [hr setTarget:self]; [hr setState:[ud boolForKey:@"MPRetinaTiles"] ? NSOnState : NSOffState];
  NSView *anchor = [topGroup buttonAt:0];
  NSEvent *e = [NSApp currentEvent];
  if (anchor && [e window] == window)
    [NSMenu popUpContextMenu:m withEvent:e forView:anchor];
  else
    [NSMenu popUpContextMenu:m withEvent:e forView:map];
}

- (void)toggleRetina:(id)s
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [ud setBool:![ud boolForKey:@"MPRetinaTiles"] forKey:@"MPRetinaTiles"];
  [self updateRetina];
  [map setStyle:[map style]];
}

- (void)updateRetina
{
  BOOL r = [[NSUserDefaults standardUserDefaults] boolForKey:@"MPRetinaTiles"];
  NSEnumerator *e = [[MPMapStyle allStyles] objectEnumerator];
  MPMapStyle *s;
  while ((s = [e nextObject]))
    s->retina = r && [s->urlTemplate rangeOfString:@"{r}"].location != NSNotFound;
}

- (void)applyStyle:(MPMapStyle *)s
{
  [map setStyle:s];
  [[NSUserDefaults standardUserDefaults] setObject:[s ident] forKey:@"MPStyle"];
}

- (void)styleFromMenu:(id)s
{
  NSArray *all = [MPMapStyle allStyles];
  NSInteger i = [s tag];
  if (i >= 0 && i < (NSInteger)[all count]) [self applyStyle:[all objectAtIndex:i]];
}

- (void)locateMe:(id)s
{
  if ([map hasUserLocation])
    {
      [map flyTo:[map userLocation] zoom:MAX([map zoom], 13)];
      [topGroup setActive:1];
    }
  followAfterLocate = YES;
  [[MPServices shared] locate:self action:@selector(located:)];
}

- (void)located:(NSDictionary *)d
{
  if (!d)
    {
      if (followAfterLocate && [[NSApp currentEvent] type] != NSApplicationDefined)
        NSLog(@"Maps: location unavailable");
      followAfterLocate = NO;
      return;
    }
  MPCoord c = MPCoordMake([[d objectForKey:@"lat"] doubleValue], [[d objectForKey:@"lon"] doubleValue]);
  BOOL had = [map hasUserLocation];
  [map setUserLocation:c accuracy:5000];
  if (followAfterLocate)
    {
      followAfterLocate = NO;
      if (!had || MPDistance(c, [map usableCenterCoord]) > 1000) [map flyTo:c zoom:MAX([map zoom], 12)];
      [topGroup setActive:1];
    }
  [sidebar refresh];
}

- (void)copyViewLink:(id)s
{
  MPCoord c = [map usableCenterCoord];
  NSString *u = [NSString stringWithFormat:@"https://www.openstreetmap.org/#map=%d/%.5f/%.5f",
                          (int)round([map zoom]), c.lat, c.lon];
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
  [pb setString:u forType:NSStringPboardType];
}

- (void)openViewOSM:(id)s
{
  MPCoord c = [map usableCenterCoord];
  [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:
    [NSString stringWithFormat:@"https://www.openstreetmap.org/#map=%d/%.5f/%.5f", (int)round([map zoom]), c.lat, c.lon]]];
}

- (NSImage *)cleanSnapshot
{
  NSArray *overlays = [NSArray arrayWithObjects:topGroup, zoomGroup, searchHere, nil];
  NSMutableArray *hidden = [NSMutableArray array];
  NSEnumerator *e = [overlays objectEnumerator];
  NSView *v;
  while ((v = [e nextObject])) { [hidden addObject:[NSNumber numberWithBool:[v isHidden]]]; [v setHidden:YES]; }
  CGFloat inset = [map leftInset];
  [map setLeftInset:0];
  [map display];
  NSImage *img = [map snapshot];
  NSUInteger i;
  for (i = 0; i < [overlays count]; i++)
    [[overlays objectAtIndex:i] setHidden:[[hidden objectAtIndex:i] boolValue]];
  [map setLeftInset:inset];
  [map setNeedsDisplay:YES];
  return img;
}

- (void)exportPNG:(id)s
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  [sp setRequiredFileType:@"png"];
  [sp setTitle:@"Export Map"];
  if ([sp runModalForDirectory:nil file:@"Map.png"] != NSOKButton) return;
  NSImage *img = [self cleanSnapshot];
  NSBitmapImageRep *rep = nil;
  NSEnumerator *e = [[img representations] objectEnumerator];
  id r;
  while ((r = [e nextObject])) if ([r isKindOfClass:[NSBitmapImageRep class]]) rep = r;
  if (!rep) rep = [NSBitmapImageRep imageRepWithData:[img TIFFRepresentation]];
  NSData *png = [rep representationUsingType:NSPNGFileType properties:[NSDictionary dictionary]];
  if (![png writeToFile:[sp filename] atomically:YES])
    NSRunAlertPanel(@"Export Failed", @"Could not write %@.", @"OK", nil, nil, [sp filename]);
}

- (void)printMap:(id)s
{
  NSPrintOperation *op = [NSPrintOperation printOperationWithView:map];
  [op runOperation];
}

/* ---------------- preferences ---------------- */

- (NSTextField *)label:(NSString *)t frame:(NSRect)f
{
  NSTextField *l = [[[NSTextField alloc] initWithFrame:f] autorelease];
  [l setStringValue:t]; [l setBezeled:NO]; [l setDrawsBackground:NO]; [l setEditable:NO]; [l setSelectable:NO];
  [l setAlignment:NSRightTextAlignment];
  return l;
}

- (void)showPrefs:(id)s
{
  if (!prefs)
    {
      prefs = [[NSPanel alloc] initWithContentRect:NSMakeRect(200, 200, 440, 250)
                                         styleMask:NSTitledWindowMask | NSClosableWindowMask
                                           backing:NSBackingStoreBuffered defer:NO];
      [prefs setTitle:@"Maps Preferences"];
      [prefs setReleasedWhenClosed:NO];
      NSView *cv = [prefs contentView];
      NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
      CGFloat y = 200;
      [cv addSubview:[self label:@"Distances:" frame:NSMakeRect(10, y, 140, 22)]];
      unitsPopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(160, y - 2, 240, 26) pullsDown:NO] autorelease];
      [unitsPopup addItemsWithTitles:[NSArray arrayWithObjects:@"Automatic", @"Kilometres", @"Miles", nil]];
      NSString *u = [ud stringForKey:@"MPUnits"];
      [unitsPopup selectItemAtIndex:[u isEqual:@"metric"] ? 1 : [u isEqual:@"imperial"] ? 2 : 0];
      [unitsPopup setTarget:self]; [unitsPopup setAction:@selector(prefsChanged:)];
      [cv addSubview:unitsPopup];
      y -= 40;
      [cv addSubview:[self label:@"Language:" frame:NSMakeRect(10, y, 140, 22)]];
      langPopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(160, y - 2, 240, 26) pullsDown:NO] autorelease];
      NSArray *langs = [NSArray arrayWithObjects:@"en English", @"de Deutsch", @"fr Français", @"it Italiano",
                                @"es Español", @"nl Nederlands", @"pl Polski", @"pt Português", @"cs Čeština",
                                @"sv Svenska", @"ru Русский", nil];
      [langPopup addItemsWithTitles:langs];
      NSUInteger i;
      for (i = 0; i < [langs count]; i++)
        if ([[langs objectAtIndex:i] hasPrefix:[[ud stringForKey:@"MPLanguage"] stringByAppendingString:@" "]])
          [langPopup selectItemAtIndex:i];
      [langPopup setTarget:self]; [langPopup setAction:@selector(prefsChanged:)];
      [cv addSubview:langPopup];
      y -= 40;
      [cv addSubview:[self label:@"Preferred transport:" frame:NSMakeRect(10, y, 140, 22)]];
      modePopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(160, y - 2, 240, 26) pullsDown:NO] autorelease];
      [modePopup addItemsWithTitles:[NSArray arrayWithObjects:@"Driving", @"Walking", @"Cycling", nil]];
      [modePopup selectItemAtIndex:[ud integerForKey:@"MPDefaultMode"]];
      [modePopup setTarget:self]; [modePopup setAction:@selector(prefsChanged:)];
      [cv addSubview:modePopup];
      y -= 40;
      NSButton *loc = [[[NSButton alloc] initWithFrame:NSMakeRect(160, y, 260, 22)] autorelease];
      [loc setButtonType:NSSwitchButton];
      [loc setTitle:@"Find approximate location at launch"];
      [loc setState:[ud boolForKey:@"MPLocateOnLaunch"]];
      [loc setTarget:self]; [loc setAction:@selector(toggleLocate:)];
      [cv addSubview:loc];
      y -= 44;
      cacheLabel = [self label:@"" frame:NSMakeRect(10, y + 2, 240, 22)];
      [cacheLabel setAlignment:NSLeftTextAlignment];
      [cv addSubview:cacheLabel];
      NSButton *clr = [[[NSButton alloc] initWithFrame:NSMakeRect(280, y, 140, 26)] autorelease];
      [clr setTitle:@"Clear Tile Cache"]; [clr setTarget:self]; [clr setAction:@selector(clearCache:)];
      [cv addSubview:clr];
    }
  [cacheLabel setStringValue:[NSString stringWithFormat:@"Tile cache: %.1f MB",
                                       [[MPTileCache shared] diskUsage] / 1048576.0]];
  [prefs center];
  [prefs makeKeyAndOrderFront:nil];
}

- (void)prefsChanged:(id)s
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSInteger u = [unitsPopup indexOfSelectedItem];
  [ud setObject:u == 1 ? @"metric" : u == 2 ? @"imperial" : @"auto" forKey:@"MPUnits"];
  NSString *l = [[[langPopup titleOfSelectedItem] componentsSeparatedByString:@" "] objectAtIndex:0];
  [ud setObject:l forKey:@"MPLanguage"];
  [ud setInteger:[modePopup indexOfSelectedItem] forKey:@"MPDefaultMode"];
  [sidebar setDirectionsMode:(MPTravelMode)[modePopup indexOfSelectedItem]];
  [map setNeedsDisplay:YES];
  [sidebar refresh];
  [self mapViewRegionDidChange:map];
}

- (void)toggleLocate:(id)s
{
  [[NSUserDefaults standardUserDefaults] setBool:[s state] == NSOnState forKey:@"MPLocateOnLaunch"];
}

- (void)clearCache:(id)s
{
  [[MPTileCache shared] clearDiskCache];
  [cacheLabel setStringValue:@"Tile cache: 0.0 MB"];
}

/* ---------------- map delegate ---------------- */

- (void)mapView:(MPMapView *)v didClickAnnotation:(MPAnnotation *)a
{
  [sidebar annotationClicked:a];
}

- (void)mapView:(MPMapView *)v didClickRoute:(int)i { [sidebar routeClicked:i]; }

- (void)mapView:(MPMapView *)v didClickPOI:(MPPlace *)p
{
  [sidebar poiClicked:p];
}

- (void)mapView:(MPMapView *)v didClickEmptyAt:(MPCoord)c
{
  [sidebar emptyMapClicked:c];
}

- (void)mapView:(MPMapView *)v contextAction:(NSString *)action at:(MPCoord)c
{
  if (sidebarHidden && ![action hasPrefix:@"Copy"] && ![action hasPrefix:@"Edit"])
    [self toggleSidebar:nil];
  if ([action isEqual:@"Drop Pin"]) [sidebar reverseGeocodeAndShow:c pin:YES];
  else if ([action isEqual:@"What's Here?"]) [sidebar reverseGeocodeAndShow:c pin:NO];
  else if ([action hasPrefix:@"Directions"])
    {
      MPPlace *p = [MPPlace pinAt:c];
      [p->name release];
      p->name = [[NSString stringWithFormat:@"%.5f, %.5f", c.lat, c.lon] retain];
      if ([action isEqual:@"Directions From Here"]) [sidebar openDirectionsTo:nil from:p];
      else [sidebar openDirectionsTo:p from:nil];
    }
  else if ([action isEqual:@"Copy Coordinates"])
    {
      NSPasteboard *pb = [NSPasteboard generalPasteboard];
      [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
      [pb setString:[NSString stringWithFormat:@"%.6f, %.6f", c.lat, c.lon] forType:NSStringPboardType];
    }
  else if ([action hasPrefix:@"Edit"])
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:
      [NSString stringWithFormat:@"https://www.openstreetmap.org/edit#map=18/%.6f/%.6f", c.lat, c.lon]]];
}

- (void)mapViewRegionDidChange:(MPMapView *)v
{
  [sidebar mapRegionChanged];
  MPCoord c = [map usableCenterCoord];
  if (![map hasUserLocation] || MPDistance([map userLocation], c) > 20000) [topGroup setActive:-1];
  [self saveState];
}

/* ---------------- startup hooks (handy for scripting and screenshots) ---------------- */

- (void)runStartupHooks
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSString *centre = [ud stringForKey:@"MPStartCenter"];
  if (centre)
    {
      NSArray *a = [centre componentsSeparatedByString:@","];
      if ([a count] >= 3)
        [map setCenter:MPCoordMake([[a objectAtIndex:0] doubleValue], [[a objectAtIndex:1] doubleValue])
                  zoom:[[a objectAtIndex:2] doubleValue] animated:NO];
    }
  NSString *style = [ud stringForKey:@"MPStartStyle"];
  if (style) [self applyStyle:[MPMapStyle styleWithIdent:style]];
  NSString *q = [ud stringForKey:@"MPStartSearch"];
  if (q) [sidebar runSearch:q];
  if ([ud objectForKey:@"MPStartCategory"]) [sidebar searchCategory:[ud integerForKey:@"MPStartCategory"]];
  NSString *route = [ud stringForKey:@"MPStartRoute"];
  if (route)
    {
      NSArray *pts = [route componentsSeparatedByString:@";"];
      if ([pts count] >= 2)
        {
          NSArray *a = [[pts objectAtIndex:0] componentsSeparatedByString:@","];
          NSArray *b = [[pts lastObject] componentsSeparatedByString:@","];
          MPPlace *pa = [MPPlace pinAt:MPCoordMake([[a objectAtIndex:0] doubleValue], [[a objectAtIndex:1] doubleValue])];
          MPPlace *pb = [MPPlace pinAt:MPCoordMake([[b objectAtIndex:0] doubleValue], [[b objectAtIndex:1] doubleValue])];
          [pa->name release]; pa->name = [([a count] > 2 ? [a objectAtIndex:2] : @"Start") copy];
          [pb->name release]; pb->name = [([b count] > 2 ? [b objectAtIndex:2] : @"Destination") copy];
          if ([ud objectForKey:@"MPStartMode"]) [sidebar setDirectionsMode:[ud integerForKey:@"MPStartMode"]];
          [sidebar openDirectionsTo:pb from:pa];
        }
    }
}
@end
