/* PrefsPanel - Preferences (display defaults for new sound windows). */
#import <AppKit/AppKit.h>

@interface PrefsPanel : NSObject
{
  NSPanel *panel;
  NSMatrix *displayRadios, *zoomRadios;
  NSButton *ticksSwitch, *zeroSwitch, *ampSwitch, *autoScrollSwitch;
  NSPopUpButton *ampPopup, *unitsPopup, *openPopup;
  NSTextField *minorField, *majorField;
}
- (void) show;
@end
