/* UMSessions - who is logged in (utmp), login history (wtmp / wtmpdb,
 * through last(1)), and finger(1)-style user information. */
#import <Foundation/Foundation.h>
#import "UMModel.h"

@interface UMSession : NSObject
{
@public
  NSString *user, *tty, *host, *login, *logout, *length;
  NSDate *loginDate;
  long idleSeconds;   /* -1 unknown */
  int pid;
}
@end

/* current sessions (USER_PROCESS entries of utmp) */
NSArray *UMCurrentSessions(void);
/* login history, newest first; user nil = everyone; limit 0 = all */
NSArray *UMLoginHistory(NSString *user, int limit);
/* parsers for last(1) output (self-test) */
NSArray *UMParseLastJSON(NSString *json);
NSArray *UMParseLastText(NSString *text);
/* who -u output (Debian 13 has no utmp file; who asks logind) */
NSArray *UMParseWho(NSString *text);
/* "user" -> most recent login string */
NSDictionary *UMLastLogins(void);
NSString *UMIdleString(long seconds);

/* finger -l style report.  files: ".plan" -> text etc. (missing = absent,
 * NSNull = unreadable) */
NSString *UMFingerReport(UMUser *u, NSArray *sessions, NSDictionary *files);
/* the user's dotfiles that finger and login look at */
NSArray *UMFingerFileNames(void);
/* read them as the current user (no privileges); unreadable -> NSNull */
NSDictionary *UMReadFingerFiles(UMUser *u);
