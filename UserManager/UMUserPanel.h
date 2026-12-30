/* UMUserPanel - create or edit a user: account, password, aging, groups,
 * access (ftpusers, cron/at, hushlogin, crontab), finger files, info. */
#import <AppKit/AppKit.h>
#import "UMModel.h"
#import "UMCommands.h"

@interface UMUserPanel : NSObject
{
  UMDatabase *db;
  UMUser *old;              /* nil when creating */
  UMAccessFiles *access;
  NSPanel *panel;
  NSTabView *tabs;
  BOOL done, applied;
  NSArray *groupRows;       /* UMGroup, for the groups table */
  NSMutableSet *memberOf;
  NSDictionary *origFiles;  /* finger files as loaded */
  NSString *origCrontab;    /* nil = not loaded */
  BOOL filesLoaded;
  NSArray *history;

  /* account */
  NSTextField *nameField, *uidField, *fullField, *roomField, *workField,
    *homePhoneField, *otherField, *homeField, *skelField;
  NSPopUpButton *groupPopup;
  NSComboBox *shellBox;
  NSButton *userGroupSwitch, *renameGroupSwitch, *createHomeSwitch,
    *moveHomeSwitch, *systemSwitch;
  /* password */
  NSPopUpButton *pwAction, *hashPopup;
  NSSecureTextField *pw1, *pw2;
  NSTextField *pwShown, *strengthText, *pwStatus, *genLength;
  NSLevelIndicator *strength;
  NSButton *genLower, *genUpper, *genDigits, *genSymbols, *genUnambiguous;
  NSButton *lockSwitch, *forceSwitch;
  /* aging */
  NSTextField *minField, *maxField, *warnField, *inactField, *expireField,
    *lastChangeLabel;
  NSButton *neverSwitch;
  /* groups */
  NSTableView *groupTable;
  NSButton *sysGroupsSwitch;
  /* access */
  NSButton *ftpSwitch, *cronSwitch, *atSwitch, *hushSwitch, *loadButton;
  NSTextField *cronPolicy, *atPolicy, *nologinNote;
  NSTextView *crontabView;
  /* finger */
  NSTextView *planView, *pgpView;
  NSTextField *projectField, *forwardField;
  NSButton *nofingerSwitch;
  /* info */
  NSTextView *infoView;
  NSTableView *historyTable;
  NSTextField *duLabel;
}
/* returns YES if something was changed on the system */
+ (BOOL) runForUser: (UMUser *)u database: (UMDatabase *)db;
- (id) initWithUser: (UMUser *)u database: (UMDatabase *)db;
- (BOOL) run;
/* for the self-test: build the operations without running them */
- (NSArray *) operations: (NSString **)problem;
- (BOOL) apply;
- (NSPanel *) panel;
- (void) setValue: (NSString *)v forField: (NSString *)key;
@end
