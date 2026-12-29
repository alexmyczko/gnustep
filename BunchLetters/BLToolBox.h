/* BLToolBox - floating palette of things to insert into a document */
#import <AppKit/AppKit.h>

@interface BLToolBox : NSObject
{
  NSPanel *panel;
  NSPanel *symbolPanel;
  NSPanel *textPrompt;
  NSTextField *promptField;
  NSTextField *promptLabel;
}
+ (BLToolBox *) sharedToolBox;
- (void) show;
- (NSPanel *) panel;
- (void) insertImage: (id)sender;
- (void) insertBanner: (id)sender;
- (void) insertStripe: (id)sender;
- (void) insertRule: (id)sender;
- (void) insertDate: (id)sender;
- (void) insertTime: (id)sender;
- (void) showSymbols: (id)sender;
- (void) insertTable: (id)sender;
@end
