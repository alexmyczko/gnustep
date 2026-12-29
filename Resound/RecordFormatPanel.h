/* RecordFormatPanel - settings used by the Console's record button. */
#import <AppKit/AppKit.h>

@interface RecordFormatPanel : NSObject
{
  NSPanel *panel;
  NSPopUpButton *formatPopup, *ratePopup;
  NSTextField *rateField, *maxField;
  NSSlider *leftSlider, *rightSlider, *bothSlider;
  NSMatrix *channelRadios, *sourceRadios;
}
- (void) show;
/* push the current gain settings to the engine */
- (void) applyGain;
@end
