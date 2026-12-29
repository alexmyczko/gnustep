/* AppController - main window of EthTool.app */
#import <AppKit/AppKit.h>

@class KVSource, FeatureSource, StatsSource;

@interface AppController : NSObject <NSTextFieldDelegate, NSTabViewDelegate, NSWindowDelegate>
{
  NSWindow *window;
  NSPopUpButton *ifacePopup;
  NSTextField *statusField;
  NSProgressIndicator *spinner;
  NSTabView *tabView;
  int busyCount;

  /* Settings tab */
  NSTableView *settingsTable;
  KVSource *settingsSource;
  NSPopUpButton *autonegPopup, *speedPopup, *duplexPopup;
  NSTextField *wolField, *msglvlField;

  /* Info tab */
  NSTableView *infoTable;
  KVSource *infoSource;

  /* Features tab */
  NSTableView *featuresTable;
  FeatureSource *featureSource;
  NSTextField *featuresFilter;
  NSArray *allFeatures;

  /* Parameters tab */
  NSPopUpButton *paramGroupPopup;
  NSTableView *paramTable;
  KVSource *paramSource;
  NSTextField *paramHint;

  /* Statistics tab */
  NSTableView *statsTable;
  StatsSource *statsSource;
  NSTextField *statsFilter, *statsCount;
  NSButton *hideZeroCheck, *autoRefreshCheck;
  NSTimer *statsTimer;

  /* Diagnostics tab */
  NSTextField *blinkSecondsField, *customField;
  NSPopUpButton *testModePopup;
  NSButton *asRootCheck;
  NSTextView *console;
}

- (void) refresh: (id)sender;
- (void) interfaceChanged: (id)sender;
- (void) saveReport: (id)sender;

- (void) applyLinkSettings: (id)sender;
- (void) restartAutoneg: (id)sender;
- (void) paramGroupChanged: (id)sender;
- (void) applyParams: (id)sender;
- (void) revertParams: (id)sender;
- (void) statsOptionsChanged: (id)sender;
- (void) identify: (id)sender;
- (void) selfTest: (id)sender;
- (void) diagnosticButton: (id)sender;
- (void) runCustom: (id)sender;
- (void) clearConsole: (id)sender;

@end
