/* LGSessions - discovery of installed desktop sessions.
 *
 * Reads freedesktop session files from wayland-sessions/ and xsessions/
 * and turns the chosen one into the argv + environment handed to greetd.
 */
#import <Foundation/Foundation.h>

@interface LGSession : NSObject
{
  NSString *ident;     /* "wayland/sway", "x11/wmaker" */
  NSString *name;      /* label shown in the popup */
  NSString *exec;      /* raw Exec= line */
  NSString *desktopNames;
  BOOL x11;
}
+ (LGSession *) sessionWithFile: (NSString *)file x11: (BOOL)isX11;
- (NSString *) ident;
- (NSString *) name;
- (void) setName: (NSString *)n;
- (NSString *) exec;
- (BOOL) isX11;
/* argv for greetd start_session; x11Wrapper wraps X11 sessions */
- (NSArray *) commandWithX11Wrapper: (NSString *)x11Wrapper;
- (NSArray *) environment;
@end

/* All visible sessions from the given directories, sorted by name.
   Duplicate names (GNOME on Wayland and on Xorg) get a "(X11)" suffix. */
NSArray *LGFindSessions(NSArray *waylandDirs, NSArray *x11Dirs, NSArray *hidden);

/* Desktop-entry Exec= splitting (quotes, escapes, field codes removed). */
NSArray *LGSplitExec(NSString *exec);

/* Minimal desktop-entry parser: keys of the [Desktop Entry] group. */
NSDictionary *LGParseDesktopFile(NSString *file);

/* PATH lookup used for TryExec= */
BOOL LGProgramExists(NSString *prog);
