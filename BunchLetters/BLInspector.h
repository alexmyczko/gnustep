/* BLInspector - paragraph / character / document inspector panel */
#import <AppKit/AppKit.h>

@interface BLInspector : NSObject
{
  NSPanel *panel;
  NSTabView *tabs;
  /* paragraph */
  NSPopUpButton *alignPopup;
  NSTextField *lineSpacing, *spaceBefore, *spaceAfter;
  NSTextField *firstIndent, *leftIndent, *rightIndent;
  NSPopUpButton *lineHeightPopup;
  /* character */
  NSPopUpButton *familyPopup;
  NSTextField *sizeField;
  NSButton *boldBox, *italicBox, *underlineBox, *strikeBox, *highlightBox;
  NSColorWell *textColor, *highlightColor;
  NSPopUpButton *baselinePopup;
  NSPopUpButton *unitsPopup;
  NSTextField *unitLabels[3];
  /* tabs */
  NSPopUpButton *tabList, *tabType;
  NSTextField *tabLocation;
  /* document */
  NSTextField *statsField;
}
+ (BLInspector *) sharedInspector;
- (NSPanel *) panel;
- (void) show;
- (void) refresh;
- (void) showTab: (NSString *)identifier;
@end
