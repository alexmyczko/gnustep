/* ConsolePanel - transport (record/play/stop/pause), level meter, position. */
#import <AppKit/AppKit.h>

@interface RSMeterView : NSView
{
  float level, hold;
  int holdCount;
}
- (void) setLevel: (float)l;
- (void) reset;
@end

@interface ConsolePanel : NSObject
{
  NSPanel *panel;
  RSMeterView *meter;
  NSTextField *posField;
  NSPopUpButton *units;
  NSButton *recordButton, *playButton, *stopButton, *pauseButton;
}
- (void) show;
- (void) refresh;       /* called periodically and on document changes */
- (BOOL) showsSeconds;
@end
