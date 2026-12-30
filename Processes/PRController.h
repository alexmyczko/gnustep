#import <AppKit/AppKit.h>
#import "PRSystem.h"
#import "PRViews.h"

@interface PRTableView : NSTableView
@end

@interface PRController : NSObject
{
  NSWindow *window;
  NSTabView *tabs;
  PRTableView *appTable, *procTable;
  NSButton *allUsersCheck;
  NSTextField *statusProcs, *statusCpu, *statusMem;
  PRMeterView *cpuMeter, *memMeter, *swapMeter;
  PRHistoryView *cpuHist, *memHist, *swapHist;
  NSBox *cpuHistBox;
  NSMutableDictionary *fields;
  NSTextField *freeText, *swapText;
  PRSystem *sys;
  NSMutableArray *rows;
  NSMutableArray *apps;
  NSString *sortKey;
  BOOL sortAscending;
  NSTimer *timer;
  double interval;
  BOOL perCpu, showKernel, allUsers;
  NSDictionary *columnDefs;
  NSArray *columnOrder;
  /* modal panels */
  NSPanel *modalPanel;
  NSTextField *runField;
}
- (void) refresh: (id)sender;
- (void) updateSortIndicator;
- (void) applyGraphOptions;
- (void) restartTimer;
- (void) updateViews;
- (void) endTask: (id)sender;
- (void) endProcess: (id)sender;
@end
