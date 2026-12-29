/* FileSystemTools.app - a GNUstep front end for in-place file system
 * conversion tools: ntfs2btrfs(8), btrfs-convert(8) and fstransform(8).
 */
#import <AppKit/AppKit.h>

typedef enum {
  FSToolNTFS2Btrfs = 0,
  FSToolBtrfsConvert = 1,
  FSToolFSTransform = 2,
  FSToolCount = 3
} FSTool;

@interface AppController : NSObject <NSApplicationDelegate, NSTextFieldDelegate,
                                      NSTableViewDataSource, NSTableViewDelegate,
                                      NSTabViewDelegate>
{
  NSWindow *window;

  /* device list */
  NSTableView *deviceTable;
  NSMutableArray *devices;        /* NSDictionary from lsblk */
  NSMutableDictionary *blkidCache; /* image path -> fs type */
  NSButton *refreshButton;
  NSButton *showAllCheck;

  NSTabView *tabView;
  NSTextField *deviceField[FSToolCount];
  NSTextField *toolStatus[FSToolCount];
  NSString *toolPath[FSToolCount];

  /* ntfs2btrfs */
  NSPopUpButton *n2bMode, *n2bCompress, *n2bHash;
  NSButton *n2bNoDatasum;

  /* btrfs-convert */
  NSPopUpButton *bcMode, *bcCsum, *bcUUID;
  NSTextField *bcNodesize, *bcLabel, *bcUUIDField, *bcFeatures;
  NSButton *bcCopyLabel, *bcNoDatasum, *bcNoXattr, *bcNoInline, *bcProgress;

  /* fstransform */
  NSComboBox *ftTarget;
  NSTextField *ftCurrent, *ftNewSize, *ftMkfsOpts, *ftFsckSrc, *ftFsckDst;
  NSTextField *ftLoopFile;
  NSPopUpButton *ftQuestions;
  NSButton *ftForce, *ftReversible, *ftShowTime;
  NSTextField *ftHint;

  /* command / run controls */
  NSTextField *commandField;
  NSButton *startButton, *abortButton, *clearButton, *saveButton;
  NSButton *rootCheck;
  NSTextField *statusLabel, *timeLabel;
  NSProgressIndicator *progressBar;
  NSTextView *logView;
  NSTextField *inputField;
  NSButton *sendButton;

  /* run state */
  NSTask *task;
  NSFileHandle *outHandle, *errHandle, *inHandle;
  BOOL outEOF, errEOF, taskEnded, abortRequested, viaPkexec;
  int childPid;
  FSTool runningTool;
  NSString *runningDevice;
  NSTimer *timer;
  NSDate *startDate;
  char outLine[16384]; int outLen;
  char errLine[16384]; int errLen;
  NSString *lastProgress[2];      /* last \r-terminated segment per stream */
}
- (void) optionChanged: (id)sender;
- (void) refreshDevices: (id)sender;
- (void) appendLog: (NSString *)s color: (NSColor *)color;
- (void) saveLog: (id)sender;
- (FSTool) currentTool;
- (void) maybeFinish;
- (void) tick: (NSTimer *)tm;
@end
