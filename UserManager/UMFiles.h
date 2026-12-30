/* UMFiles - the "special files" (nologin, issue, motd, ftpusers,
 * cron.allow/deny, shells, login.defs, services ...): catalogue, parsers
 * and writers that keep comments and order. */
#import <Foundation/Foundation.h>

typedef enum {
  UMKindNologin, UMKindIssue, UMKindIssueNet, UMKindMotd, UMKindUserList,
  UMKindShells, UMKindTtyList, UMKindLoginDefs, UMKindServices
} UMFileKind;

@interface UMSpecialFile : NSObject
{
@public
  NSString *path, *title, *section, *manPage, *summary, *header, *mode;
  UMFileKind kind;
}
@end

/* every special file, in display order */
NSArray *UMSpecialFiles(void);
UMSpecialFile *UMSpecialFileForPath(NSString *path);

/* ---- one-entry-per-line lists (ftpusers, cron.allow, shells ...) ---- */
NSArray *UMListEntries(NSString *text);
/* new text with exactly these entries: comments and the order of kept
 * entries stay, new ones are appended; header is used for a new file */
NSString *UMListText(NSString *old, NSArray *entries, NSString *header);
NSString *UMListTextSetting(NSString *old, NSString *entry, BOOL present,
                            NSString *header);

/* ---- cron.allow / cron.deny and at.allow / at.deny ---- */
typedef enum { UMAccessEveryone, UMAccessAllowList, UMAccessDenyList } UMAccessPolicy;
/* base: @"cron" or @"at"; texts are nil when the file does not exist */
UMAccessPolicy UMAccessPolicyFor(NSString *allowText, NSString *denyText);
BOOL UMUserMayUse(NSString *user, NSString *allowText, NSString *denyText);
/* ops that give / take away access for one user (empty if no change) */
NSArray *UMOpsSetAccess(NSString *base, NSString *user, BOOL allowed,
                        NSString *allowText, NSString *denyText);
/* ops that remove a user from both lists (for user deletion) */
NSArray *UMOpsForgetUser(NSString *base, NSString *user,
                         NSString *allowText, NSString *denyText);

/* ---- login.defs ---- */
/* set (value != nil) or comment out (value == nil) a key, in place */
NSString *UMLoginDefsSet(NSString *text, NSString *key, NSString *value);
/* { key, description } of the keys login, useradd, passwd ... read */
NSArray *UMLoginDefsKnownKeys(void);
NSString *UMLoginDefsDescription(NSString *key);

/* ---- /etc/services ---- */
@interface UMService : NSObject
{
@public
  NSString *name, *port, *proto, *comment;
  NSMutableArray *aliases;
  NSString *raw;      /* original line, nil once edited (or for new ones) */
}
- (NSString *) line;
- (NSString *) aliasString;
@end
/* items: UMService, or NSString for comment/blank lines */
NSMutableArray *UMParseServices(NSString *text);
NSString *UMServicesText(NSArray *items);
/* name/port/proto problems, nil if fine */
NSString *UMServiceProblem(UMService *s, NSArray *items);

/* ---- issue / issue.net escapes ---- */
NSArray *UMIssueEscapes(void);      /* { "\\n", "host name" } ... */
NSArray *UMIssueNetEscapes(void);   /* { "%h", "host name" } ... */
NSString *UMExpandIssue(NSString *text, NSString *tty);
NSString *UMExpandIssueNet(NSString *text, NSString *tty);

/* ---- /etc/update-motd.d ---- */
/* { name, enabled (NSNumber) } */
NSArray *UMMotdScripts(void);
