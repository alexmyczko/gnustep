/* MemTester.app - a GNUstep front end for memtester(8). */
#import <AppKit/AppKit.h>

#define MT_MAX_TESTS 18

typedef enum {
  MTStatusNotSelected = 0,
  MTStatusPending,
  MTStatusRunning,
  MTStatusFailing,
  MTStatusOK,
  MTStatusFailed
} MTStatus;

@interface AppController : NSObject <NSApplicationDelegate, NSTextFieldDelegate,
                                      NSTableViewDataSource, NSTableViewDelegate,
                                      NSWindowDelegate>
{
  /* window & option controls */
  NSWindow *window;
  NSView *rootView;         /* never smaller than the window's minSize */
  NSTextField *memField;
  NSPopUpButton *unitPopup;
  NSTextField *availLabel;
  NSTextField *loopsField;
  NSButton *infiniteCheck;
  NSTextField *userLabel;
  NSTextField *pathField;
  NSButton *browseButton;
  NSButton *physCheck;
  NSTextField *physField;
  NSButton *devCheck;
  NSTextField *devField;
  NSButton *devBrowseButton;
  NSButton *uncachedCheck;
  NSButton *testChecks[MT_MAX_TESTS];
  NSButton *allButton, *noneButton;
  NSTextField *commandField;

  /* run controls / progress */
  NSButton *startButton, *stopButton, *clearButton, *saveButton;
  NSTextField *loopLabel, *testLabel, *timeLabel, *errorLabel, *infoLabel;
  NSProgressIndicator *overallBar, *testBar;
  NSTableView *table;
  NSTextView *logView;

  /* test model */
  int testCount;            /* number of tests incl. Stuck Address */
  NSString *testNames[MT_MAX_TESTS];
  NSString *testHeaders[MT_MAX_TESTS];
  int testSteps[MT_MAX_TESTS];   /* 0 = spinner only */
  int testWeight[MT_MAX_TESTS];
  MTStatus status[MT_MAX_TESTS];
  int passes[MT_MAX_TESTS];
  int fails[MT_MAX_TESTS];
  BOOL hasNarrow;

  /* run state */
  NSTask *task;
  NSFileHandle *outHandle, *errHandle;
  BOOL outEOF, errEOF, taskEnded, stopRequested;
  NSTimer *timer;
  NSDate *startDate;
  unsigned long loopsWanted;  /* 0 = infinite */
  unsigned long currentLoop;
  int currentTest;
  double currentFrac;
  BOOL currentIndeterminate;
  int weightDone, weightTotal;
  unsigned long failureLines;
  unsigned long reduceCount;
  BOOL pendingFailure;
  NSTextField *lockHint;
  char outLine[8192]; int outLen;
}
- (void) optionChanged: (id)sender;
- (void) resetStatus;
- (void) appendLog: (NSString *)s color: (NSColor *)color;
- (void) maybeFinish;
- (void) saveLog: (id)sender;
@end
