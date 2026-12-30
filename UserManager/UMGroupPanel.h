/* UMGroupPanel - create or edit a group: name, GID, members,
 * administrators (gshadow) and the group password (newgrp/sg). */
#import <AppKit/AppKit.h>
#import "UMModel.h"
#import "UMCommands.h"

@interface UMGroupPanel : NSObject
{
  UMDatabase *db;
  UMGroup *old;
  NSPanel *panel;
  BOOL applied;
  NSMutableSet *members, *admins;
  NSArray *rows;
  NSTextField *nameField, *gidField, *primaryLabel;
  NSButton *systemSwitch, *sysUsersSwitch;
  NSTableView *table;
  NSPopUpButton *pwAction, *hashPopup;
  NSSecureTextField *pw1, *pw2;
}
+ (BOOL) runForGroup: (UMGroup *)g database: (UMDatabase *)db;
- (id) initWithGroup: (UMGroup *)g database: (UMDatabase *)db;
- (BOOL) run;
- (NSArray *) operations: (NSString **)problem;
- (BOOL) apply;
- (NSPanel *) panel;
- (void) setValue: (NSString *)v forField: (NSString *)key;
@end
