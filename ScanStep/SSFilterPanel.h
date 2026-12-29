/* SSFilterPanel - the unpaper "Filter" panel (all options, presets,
 * preview / apply, command line and log). */
#import <AppKit/AppKit.h>
#import "SSUtil.h"

@interface SSFilterPanel : NSObject <SSBinderDelegate>
{
  NSPanel *panel;
  NSMatrix *strip;
  NSView *pageHolder;
  NSMutableArray *pageViews;     /* one scrolling page per group */
  NSTextField *groupTitle, *cmdField, *versionLabel;
  NSTextView *log;
  NSPopUpButton *presets;
  NSButton *autoSwitch;
  SSBinder *binder;
  NSMutableDictionary *settings;
  int current;
}
+ (SSFilterPanel *) shared;
- (NSPanel *) panel;
- (void) show: (id)sender;
- (NSDictionary *) settings;
- (void) setSettings: (NSDictionary *)d;
- (BOOL) autoRun;
- (void) setAutoRun: (BOOL)f;
- (void) showLog: (NSString *)text;
- (void) selectGroup: (int)i;
- (NSString *) commandLine;
@end
