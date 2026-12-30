/* LGConfig - system configuration (/etc/GNUstep/Login.plist) and the
 * small per-greeter state file (last user, per-user last session). */
#import <Foundation/Foundation.h>

@interface LGConfig : NSObject
{
  NSDictionary *dict;
  NSMutableDictionary *state;
  NSString *statePath;
}
+ (LGConfig *) shared;
- (id) objectForKey: (NSString *)k;
- (NSString *) stringForKey: (NSString *)k;
- (BOOL) boolForKey: (NSString *)k;
- (NSArray *) arrayForKey: (NSString *)k;

- (NSString *) lastUser;
- (NSString *) lastSessionForUser: (NSString *)user;
- (void) rememberUser: (NSString *)user session: (NSString *)ident;
@end
