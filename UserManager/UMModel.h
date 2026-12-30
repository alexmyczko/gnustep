/* UMModel - users, groups, shadow data and login.defs, read from the
 * target root (normally "/", or a --prefix tree). */
#import <Foundation/Foundation.h>

/* the target root ("/" or an absolute directory) */
NSString *UMRoot(void);
void UMSetRoot(NSString *root);
BOOL UMIsPrefixed(void);
/* path inside the target root, e.g. UMPath(@"/etc/passwd") */
NSString *UMPath(NSString *path);
/* contents of a target file; nil if absent (*denied = YES if unreadable) */
NSString *UMReadFile(NSString *path, BOOL *denied);
BOOL UMFileExists(NSString *path);

/* shadow day numbers */
long UMToday(void);
NSString *UMDayString(long day);         /* "2026-12-30", "" for -1 */
long UMDayFromString(NSString *s);      /* -1 if empty/invalid */

@interface UMUser : NSObject <NSCopying>
{
@public
  NSString *name, *passwd, *gecos, *home, *shell;
  long uid, gid;
  /* /etc/shadow; -1 = empty field */
  BOOL hasShadow;
  NSString *hash;
  long lastChange, minDays, maxDays, warnDays, inactiveDays, expireDate;
}
+ (UMUser *) userWithPasswdLine: (NSString *)line;
- (NSString *) name;
- (NSString *) fullName;
/* the five GECOS fields (full name, room, work phone, home phone, other) */
- (NSArray *) gecosFields;
+ (NSString *) gecosFromFields: (NSArray *)fields;
- (void) applyShadowLine: (NSArray *)fields;
- (BOOL) isLocked;          /* hash starts with '!' */
- (BOOL) hasEmptyPassword;  /* no password at all */
- (BOOL) hasNoLoginPassword;/* "*", "!", "!*" - no usable password */
- (BOOL) isAccountExpired;
- (BOOL) isPasswordExpired;
- (BOOL) mustChangePassword;/* last change = 0 */
- (BOOL) hasLoginShell;     /* not nologin/false */
- (NSString *) hashMethodName;
- (NSString *) statusString;
- (NSString *) passwdLine;
- (NSComparisonResult) compareByName: (UMUser *)o;
- (NSComparisonResult) compareByUID: (UMUser *)o;
@end

@interface UMGroup : NSObject <NSCopying>
{
@public
  NSString *name, *passwd;
  long gid;
  NSMutableArray *members;
  BOOL hasShadow;
  NSString *hash;
  NSMutableArray *admins, *shadowMembers;
}
+ (UMGroup *) groupWithLine: (NSString *)line;
- (NSString *) name;
- (void) applyShadowLine: (NSArray *)fields;
- (BOOL) hasPassword;
- (NSComparisonResult) compareByName: (UMGroup *)o;
- (NSComparisonResult) compareByGID: (UMGroup *)o;
@end

@interface UMDatabase : NSObject
{
@public
  NSMutableArray *users, *groups;
  NSMutableDictionary *loginDefs;
  NSMutableArray *shells;
  BOOL shadowLoaded, gshadowLoaded;
  /* target paths that exist but could not be read */
  NSMutableArray *unreadable;
}
/* read everything from the target root */
- (void) reload;
/* parsers, also used by the self-test */
- (void) parsePasswd: (NSString *)passwd group: (NSString *)group;
- (void) parseShadow: (NSString *)text;
- (void) parseGShadow: (NSString *)text;
+ (NSMutableDictionary *) parseLoginDefs: (NSString *)text;

- (UMUser *) userNamed: (NSString *)n;
- (UMUser *) userWithUID: (long)uid;
- (UMGroup *) groupNamed: (NSString *)n;
- (UMGroup *) groupWithGID: (long)gid;
- (NSString *) groupNameForGID: (long)gid;
/* supplementary group names of a user, sorted */
- (NSArray *) groupNamesOfUser: (NSString *)user;
- (NSArray *) usersWithPrimaryGroup: (UMGroup *)g;
- (NSArray *) userNames;
- (NSArray *) groupNames;

- (long) loginDefsLong: (NSString *)key default: (long)d;
- (long) uidMin;
- (long) uidMax;
- (long) gidMin;
- (long) gidMax;
- (BOOL) isSystemUser: (UMUser *)u;
- (BOOL) isSystemGroup: (UMGroup *)g;
- (long) nextFreeUID: (BOOL)system;
- (long) nextFreeGID: (BOOL)system;
/* /etc/shells plus nologin and false */
- (NSArray *) shellChoices;
@end

/* common name check (shadow's default rules, relaxed like Debian) */
BOOL UMValidName(NSString *n);
