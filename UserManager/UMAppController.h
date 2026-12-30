/* UMAppController - main window (Users, Groups, Special Files, Logins),
 * menus, preferences, the command log. */
#import <AppKit/AppKit.h>
#import "UMModel.h"

@class UMFilesView;

/* run a batch with privileges, log it, report errors, reload the
 * database.  Returns YES if every operation succeeded. */
BOOL UMExecute(NSArray *ops, NSString *title);

@interface UMAppController : NSObject
{
  UMDatabase *db;
  NSWindow *window;
  NSTabView *tabs;
  NSSearchField *search;
  NSTextField *status;
  NSButton *authButton;
  /* users */
  NSTableView *userTable;
  NSTextView *userInfo;
  NSButton *sysUsersSwitch;
  NSArray *userRows;
  NSString *userSort;
  NSDictionary *lastLogins;
  /* groups */
  NSTableView *groupTable;
  NSTextView *groupInfo;
  NSButton *sysGroupsSwitch;
  NSArray *groupRows;
  NSString *groupSort;
  /* files */
  UMFilesView *filesView;
  /* logins */
  NSTableView *sessionTable, *historyTable;
  NSButton *historyUserSwitch;
  NSArray *sessions, *historyRows;
  /* log */
  NSMutableString *log;
  NSPanel *prefsPanel;
  NSPopUpButton *prefsMode;
  NSTextField *prefsRoot;
  NSButton *prefsRemember;
}
+ (UMAppController *) shared;
- (UMDatabase *) database;
- (void) reload;
- (void) logText: (NSString *)s;
- (NSString *) logContents;
- (NSWindow *) window;
- (UMFilesView *) filesView;
- (NSTabView *) tabs;
- (NSTableView *) userTable;
- (NSTableView *) groupTable;
- (NSArray *) userRows;
- (void) selectUserNamed: (NSString *)n;
- (void) selectGroupNamed: (NSString *)n;
- (NSString *) askPassword: (NSString *)why;
@end
