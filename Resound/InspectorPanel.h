/* InspectorPanel - "Sound Inspector": attributes and selection of the
 * current sound. */
#import <AppKit/AppKit.h>

@interface InspectorPanel : NSObject
{
  NSPanel *panel;
  NSPopUpButton *modePopup;
  NSView *attrView, *selView;
  /* attributes */
  NSPopUpButton *formatPopup;
  NSTextField *rateField, *channelsField, *samplesField, *secondsField,
    *infoField, *fileField;
  /* selection */
  NSTextField *startField, *endField, *lenField, *lenSecField, *peakField,
    *rmsField;
}
- (void) show;
- (void) refresh;
@end
