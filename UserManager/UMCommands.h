/* UMCommands - turn an edited account into the list of operations
 * (useradd/usermod/chage/chpasswd/... and file writes) */
#import <Foundation/Foundation.h>
#import "UMModel.h"

/* what the user properties panel wants */
@interface UMUserSpec : NSObject
{
@public
  UMUser *user;             /* new values (name, uid, gid, gecos, home,
                               shell, aging, expire) */
  NSArray *groups;          /* supplementary group names */
  NSString *password;       /* plain text, nil = unchanged */
  NSString *hashPrefix;     /* "$y$" ... */
  NSString *presetHash;     /* already hashed (tests), overrides password */
  int lockState;            /* -1 unchanged, 0 unlocked, 1 locked */
  BOOL forceChange;         /* must change password at next login */
  BOOL emptyPassword;       /* remove the password (passwd -d) */
  /* create only */
  BOOL createHome, userGroup, systemAccount;
  NSString *skel;
  /* modify only */
  BOOL moveHome, renameGroup;
  /* files; nil = leave alone */
  NSNumber *ftpDenied, *cronAllowed, *atAllowed, *hushLogin, *noFinger;
  NSMutableDictionary *fingerFiles;   /* ".plan" -> text ("" = remove) */
  NSString *crontab;                  /* "" = remove */
}
+ (UMUserSpec *) specForUser: (UMUser *)u db: (UMDatabase *)db;
@end

/* current contents of the access lists (nil = file absent) */
@interface UMAccessFiles : NSObject
{
@public
  NSString *ftpusers, *cronAllow, *cronDeny, *atAllow, *atDeny;
}
+ (UMAccessFiles *) current;
@end

NSArray *UMOpsCreateUser(UMUserSpec *spec, UMDatabase *db, UMAccessFiles *af);
NSArray *UMOpsModifyUser(UMUser *old, UMUserSpec *spec, UMDatabase *db,
                         UMAccessFiles *af);
NSArray *UMOpsDeleteUser(UMUser *u, BOOL removeHome, BOOL cleanLists,
                         UMDatabase *db, UMAccessFiles *af);

@interface UMGroupSpec : NSObject
{
@public
  NSString *name;
  long gid;                 /* -1 = automatic (create) */
  NSArray *members, *admins;
  int passwordAction;       /* 0 unchanged, 1 set, 2 remove, 3 restrict */
  NSString *password, *hashPrefix, *presetHash;
  BOOL systemGroup;
}
@end

NSArray *UMOpsCreateGroup(UMGroupSpec *spec);
NSArray *UMOpsModifyGroup(UMGroup *old, UMGroupSpec *spec);
NSArray *UMOpsDeleteGroup(UMGroup *g);

/* problems that make the shadow tools fail; nil if fine */
NSString *UMCheckUserSpec(UMUserSpec *spec, UMUser *old, UMDatabase *db);
NSString *UMCheckGroupSpec(UMGroupSpec *spec, UMGroup *old, UMDatabase *db);
