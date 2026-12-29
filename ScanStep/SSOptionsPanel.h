/* SSOptionsPanel - every option of the current scanner, generated from
 * the SANE option descriptors (one tab per option group). */
#import <AppKit/AppKit.h>

@class SSScanner;

@interface SSOptionsPanel : NSObject
{
  NSPanel *panel;
  NSTabView *tabs;
  NSTextField *status, *deviceLabel;
  NSButton *advanced;
  SSScanner *scanner;
  NSMutableArray *rowOptions;      /* option for control tag */
  BOOL rebuildPending;
}
+ (SSOptionsPanel *) shared;
- (NSPanel *) panel;
- (void) show: (id)sender;
- (void) setScanner: (SSScanner *)s;
- (void) rebuild;
- (int) controlCount;              /* for the self-test */
@end
