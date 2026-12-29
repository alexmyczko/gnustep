/* BadBlocks.app - a GNUstep front end for badblocks(8). */
#import <AppKit/AppKit.h>

typedef enum {
  BBModeReadOnly = 0,
  BBModeNonDestructive,   /* -n */
  BBModeWrite             /* -w */
} BBMode;

@interface AppController : NSObject <NSApplicationDelegate, NSTextFieldDelegate,
                                      NSComboBoxDelegate,
                                      NSTableViewDataSource, NSTableViewDelegate>
{
  NSWindow *window;
  NSScrollView *formScroll;   /* whole form; scrolls if the window is
                                 smaller than the layout (tiling WMs) */
  NSView *formView;
  BOOL inFormLayout;

  /* device */
  NSPopUpButton *devicePopup;
  NSButton *refreshButton;
  NSTextField *deviceField;
  NSButton *deviceBrowse;
  NSTextField *deviceInfo;
  NSMutableArray *devices;          /* NSDictionary per popup entry */
  unsigned long long deviceBytes;   /* 0 = unknown */
  NSString *deviceBusy;             /* nil = not in use */
  BOOL deviceIsBlock;

  /* mode */
  NSButton *modeRadio[3];
  NSTextField *modeHelp;

  /* blocks & range */
  NSComboBox *blockSizeCombo;
  NSTextField *blocksAtOnceField;
  NSTextField *delayField;
  NSTextField *firstField, *lastField;
  NSTextField *rangeInfo;

  /* patterns & passes */
  NSTextField *patternField;
  NSTextField *patternHelp;
  NSTextField *passesField;
  NSTextField *maxBadField;

  /* flags */
  NSButton *progressCheck;   /* -s */
  NSButton *verboseCheck;    /* -v */
  NSButton *bufferedCheck;   /* -B */
  NSButton *forceCheck;      /* -f */
  NSButton *exclusiveCheck;  /* -X */

  /* files / execution */
  NSButton *inputCheck;  NSTextField *inputField;  NSButton *inputBrowse;
  NSButton *outputCheck; NSTextField *outputField; NSButton *outputBrowse;
  NSButton *rootCheck;
  NSTextField *pathField; NSButton *pathBrowse;

  NSTextField *commandField;
  NSButton *startButton, *stopButton, *clearButton, *saveLogButton,
           *saveListButton;
  NSTextField *infoLabel;

  /* progress */
  NSTextField *passLabel, *timeLabel, *phaseLabel, *errorLabel;
  NSProgressIndicator *overallBar, *phaseBar;

  /* results */
  NSTableView *table;
  NSTextView *logView;
  NSMutableArray *badBlocks;        /* NSNumber block numbers, in order found */
  NSMutableArray *badPass;          /* NSNumber pass in which each was found */
  NSMutableSet *badSet;
  unsigned long runBlockSize;       /* block size used for the list */

  /* run state */
  NSTask *task;
  NSPipe *stdinPipe;
  NSFileHandle *outHandle, *errHandle;
  BOOL outEOF, errEOF, taskEnded, stopRequested, forceStopped, runAsRoot;
  NSTimer *timer;
  NSDate *startDate;
  BBMode runMode;
  NSString *runOutputFile;          /* -o file, or nil */
  unsigned long passesWanted;       /* -p value */
  int phasesPerPass;
  int phasesDone;                   /* completed phases in current pass */
  double phaseFrac;
  NSString *phaseName;
  unsigned long passesDone, lastDirtyPass;
  unsigned long long rangeFirst, rangeLast;
  BOOL haveRange;
  unsigned long readErrs, writeErrs, corruptErrs;
  unsigned long loggedBad;
  char outLine[4096]; int outLen;
  char errLine[4096]; int errLen;
}
- (void) optionChanged: (id)sender;
- (void) selectPopupForDevice;
- (void) appendLog: (NSString *)s color: (NSColor *)color;
- (void) maybeFinish;
- (void) saveLog: (id)sender;
- (void) saveList: (id)sender;
@end
