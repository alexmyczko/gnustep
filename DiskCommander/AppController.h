/* DiskCommander.app - a GNUstep port of the "DISK COMMANDER" iselect menu.
 *
 * Every menu entry of the original shell script is a button here; the
 * commands are run directly (no script, no iselect, no screen).  Output of
 * informational commands goes to the console view, badblocks checks run as
 * background jobs listed in the job table. */
#import <AppKit/AppKit.h>

@class DCJob;

@interface AppController : NSObject <NSApplicationDelegate,
                                      NSTableViewDataSource, NSTableViewDelegate>
{
  NSWindow *window;

  /* tools found at launch: name -> absolute path */
  NSMutableDictionary *tools;

  /* devices (NSDictionary per entry, see -scanDevices:) */
  NSMutableArray *disks;        /* [DISK]  whole disks + md arrays */
  NSMutableArray *parts;        /* [PART]  partitions, md arrays, dm/LVM */
  NSMutableArray *members;      /* [MDSK]  candidates for RAID members */
  NSMutableSet *checkedMembers; /* paths of checked members */

  NSBox *diskBox, *partBox, *raidBox, *bbBox;

  /* disk box */
  NSPopUpButton *diskPopup;
  NSTextField *diskInfo;
  NSButton *creaButton, *infoButton, *readButton;

  /* partition / filesystem box */
  NSPopUpButton *partPopup;
  NSTextField *partInfo;
  NSPopUpButton *fsPopup;
  NSTextField *labelField;
  NSButton *mkfsButton;
  NSPopUpButton *convPopup;
  NSButton *convButton;

  /* RAID box */
  NSTableView *memberTable;
  NSPopUpButton *levelPopup;
  NSTextField *mdField;
  NSTextField *mdskInfo;
  NSButton *raidButton;

  /* badblocks box */
  NSButton *bbroButton, *bbrwButton;
  NSTextField *jobCountLabel;

  /* information box */
  NSButton *mkfsListButton, *mntsButton, *lvmButton, *mdButton;

  /* console */
  NSTextView *console;
  NSTextField *statusLabel;

  /* jobs */
  NSTableView *jobTable;
  NSMutableArray *jobs;
  NSButton *jobStopButton, *jobLogButton, *jobClearButton;
  NSTimer *jobTimer;

  /* the one console command that may run at a time */
  NSTask *cmdTask;
  NSFileHandle *cmdHandle;
  BOOL cmdEOF, cmdEnded;
  SEL cmdDone;
  NSMutableArray *terminals;    /* NSTask: cfdisk / converters in a terminal */
}
- (void) scanDevices: (id)sender;
- (void) appendConsole: (NSString *)s color: (NSColor *)c;
- (void) clearConsole: (id)sender;
- (void) saveConsole: (id)sender;
@end
