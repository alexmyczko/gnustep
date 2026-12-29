/* AppController - the single window of OSInstaller.app.
   Collects the installation settings, then runs osinstaller-backend.sh
   (as root - start the application with su; no sudo/polkit is used) and
   shows its progress and log. */
#import <AppKit/AppKit.h>

@interface AppController : NSObject
{
  NSWindow *window;

  /* target disk */
  NSPopUpButton *modePopup;
  NSPopUpButton *diskPopup;
  NSButton *refreshButton;
  NSPopUpButton *fsPopup;
  NSTextField *espSizeField;
  NSPopUpButton *rootPartPopup;
  NSPopUpButton *espPartPopup;
  NSButton *formatEspCheck;
  NSTextField *diskWarning;

  /* system */
  NSPopUpButton *suitePopup;
  NSComboBox *mirrorBox;
  NSTextField *hostField;
  NSComboBox *localeBox;
  NSComboBox *timezoneBox;

  /* accounts */
  NSTextField *fullNameField;
  NSTextField *userField;
  NSSecureTextField *userPw1, *userPw2;
  NSSecureTextField *rootPw1, *rootPw2;

  /* software */
  NSTextView *packagesView;
  NSButton *copySkelCheck;
  NSButton *removableCheck;
  NSButton *dryRunCheck;

  /* progress */
  NSTextField *firmwareLabel;
  NSTextField *stepLabel;
  NSProgressIndicator *progress;
  NSTextView *logView;
  NSButton *installButton;
  NSButton *abortButton;
  NSButton *rebootButton;
  NSButton *saveLogButton;

  NSMutableArray *inputs;      /* controls disabled while installing */
  NSArray *devices;            /* lsblk rows (NSDictionary) */

  NSTask *task;
  NSFileHandle *taskInput;
  NSMutableData *pending;      /* partial output line */
  BOOL succeeded;
  BOOL failed;
  BOOL wasDryRun;
  NSString *failure;
}

- (void) refreshDisks: (id)sender;
- (void) modeChanged: (id)sender;
- (void) diskChanged: (id)sender;
- (void) install: (id)sender;
- (void) abort: (id)sender;
- (void) reboot: (id)sender;
- (void) saveLog: (id)sender;
- (void) showInfo: (id)sender;

@end
