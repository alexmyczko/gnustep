/* W3Controller.h - application delegate: menus and shared panels */
#import <AppKit/AppKit.h>

@interface W3Controller : NSObject
{
  NSPanel     *infoPanel;
  NSPanel     *openPanel;
  NSTextField *openField;
  NSButton    *openNewWindow;
  NSPanel     *findPanel;
  NSTextField *findField;
  NSButton    *findIgnoreCase;
  NSPanel     *navPanel;
  NSString    *markedAddress;
  NSTimer     *pumpTimer;
}
@end
