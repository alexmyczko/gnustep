/* Login.app - a GNUstep greeter for greetd.
 *
 * Runs as the unprivileged greeter user. It never sees /etc/shadow and
 * never starts a session itself: it only relays PAM's questions and the
 * user's answers between the screen and greetd, then asks greetd to
 * start the chosen Wayland or X11 session. */
#import <AppKit/AppKit.h>
#import "LGLoginController.h"
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/stat.h>

#ifdef LG_SELFTEST
extern void LGRunSelfTest(LGLoginController *c);
#endif

@interface LGAppDelegate : NSObject
{
  LGLoginController *login;
}
@end

@implementation LGAppDelegate
- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  /* a kiosk: no Services, no Info panel, no Hide, no Quit */
  NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Login"] autorelease];
  [NSApp setMainMenu: m];
  [NSApp setServicesMenu: nil];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  [[[NSApp mainMenu] window] orderOut: nil];
  [[NSApp mainMenu] close];
  login = [LGLoginController new];
  [login setupWindow];
#ifdef LG_SELFTEST
  if ([[NSUserDefaults standardUserDefaults] boolForKey: @"LGSelfTest"])
    LGRunSelfTest(login);
#endif
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)a
{
  return NSTerminateCancel;   /* only greetd decides when we go away */
}

- (BOOL) applicationShouldHandleReopen: (NSApplication *)a hasVisibleWindows: (BOOL)f
{
  return NO;
}
@end

static void harden(void)
{
  struct rlimit nocore = { 0, 0 };
  /* no core dumps (they could hold a typed password) and no ptrace by
     other processes of the greeter user */
  setrlimit(RLIMIT_CORE, &nocore);
  prctl(PR_SET_DUMPABLE, 0, 0, 0, 0);
  umask(077);
}

/* Settings that must hold whatever the defaults database says. */
static void forceDefaults(void)
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *args = [[[d volatileDomainForName: NSArgumentDomain]
                                  mutableCopy] autorelease];
  NSDictionary *forced = [NSDictionary dictionaryWithObjectsAndKeys:
    @"YES", @"GSSuppressAppIcon",              /* no app icon to drag/click */
    @"YES", @"GSDisableSpellCheckerServer",    /* never spawn GSspell */
    @"YES", @"NSPortIsMessagePort",            /* local DO only, no gdomap */
    [NSArray array], @"GSAppKitUserBundles",   /* load no extra bundles */
    @"NO", @"NSUseRunningCopy",
    @"NO", @"GSUseFreedesktopNotifications",
    nil];

  if (args == nil) args = [NSMutableDictionary dictionary];
  [args addEntriesFromDictionary: forced];
  [d removeVolatileDomainForName: NSArgumentDomain];
  [d setVolatileDomain: args forName: NSArgumentDomain];
}

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool;

  harden();
  pool = [NSAutoreleasePool new];
  forceDefaults();
  [NSApplication sharedApplication];
  [NSApp setDelegate: [LGAppDelegate new]];
  [pool release];
  return NSApplicationMain(argc, argv);
}
