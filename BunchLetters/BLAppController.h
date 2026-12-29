/* BLAppController - application delegate: menus, panels, autosave */
#import <AppKit/AppKit.h>

@interface BLAppController : NSObject
{
  NSTimer *autosaveTimer;
  BOOL openedFile;
}
@end
