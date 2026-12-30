/* MPAppController — window, menus, preferences; wires the map and sidebar */
#import <AppKit/AppKit.h>
#import "MPGeo.h"
@class MPMapView, MPSidebar, MPButtonGroup, MPPillButton;

@interface MPAppController : NSObject
{
  NSWindow *window;
  MPMapView *map;
  MPSidebar *sidebar;
  MPButtonGroup *topGroup, *zoomGroup;
  MPPillButton *searchHere;
  NSPanel *prefs;
  NSPopUpButton *unitsPopup, *langPopup, *modePopup;
  NSTextField *cacheLabel;
  BOOL sidebarHidden, followAfterLocate;
  NSMenu *viewMenu;
}
- (MPMapView *)map;
- (MPSidebar *)sidebar;
- (NSWindow *)window;
- (void)locateMe:(id)sender;
@end
