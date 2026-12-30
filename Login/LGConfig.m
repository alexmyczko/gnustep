#import "LGConfig.h"
#include <sys/stat.h>

static LGConfig *shared = nil;

@implementation LGConfig

+ (NSDictionary *) defaults
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
    [NSArray arrayWithObjects: @"/usr/local/share/wayland-sessions",
             @"/usr/share/wayland-sessions", nil], @"WaylandSessionDirs",
    [NSArray arrayWithObjects: @"/usr/local/share/xsessions",
             @"/usr/share/xsessions", nil], @"X11SessionDirs",
    [NSArray array], @"HiddenSessions",
    @"", @"DefaultSession",
    @"/usr/libexec/gnustep-login/x11-session", @"X11Wrapper",
    @"YES", @"RememberLastUser",
    @"YES", @"AllowPowerActions",
    [NSArray arrayWithObjects: @"/usr/bin/systemctl", @"poweroff", nil], @"PowerOffCommand",
    [NSArray arrayWithObjects: @"/usr/bin/systemctl", @"reboot", nil], @"RestartCommand",
    @"", @"Title",
    @"", @"Banner",
    @"0.32 0.33 0.36", @"BackgroundColor",
    @"~/.gnustep-login.plist", @"StateFile",
    nil];
}

+ (LGConfig *) shared
{
  if (shared == nil) shared = [self new];
  return shared;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      NSMutableDictionary *d = [[[self class] defaults] mutableCopy];
      NSString *path = [[[NSProcessInfo processInfo] environment]
                          objectForKey: @"LOGIN_CONFIG"];
      NSDictionary *f;

      if (path == nil) path = @"/etc/GNUstep/Login.plist";
      f = [NSDictionary dictionaryWithContentsOfFile: path];
      if (f != nil) [d addEntriesFromDictionary: f];
      dict = d;

      statePath = [[[self stringForKey: @"StateFile"]
                      stringByExpandingTildeInPath] copy];
      state = [[NSMutableDictionary dictionaryWithContentsOfFile: statePath]
                 mutableCopy];
      if (state == nil) state = [NSMutableDictionary new];
    }
  return self;
}

- (id) objectForKey: (NSString *)k { return [dict objectForKey: k]; }

- (NSString *) stringForKey: (NSString *)k
{
  id v = [dict objectForKey: k];
  return [v isKindOfClass: [NSString class]] ? v : nil;
}

- (BOOL) boolForKey: (NSString *)k
{
  id v = [dict objectForKey: k];
  return [v respondsToSelector: @selector(boolValue)] ? [v boolValue] : NO;
}

- (NSArray *) arrayForKey: (NSString *)k
{
  id v = [dict objectForKey: k];
  return [v isKindOfClass: [NSArray class]] ? v : [NSArray array];
}

- (NSString *) lastUser
{
  if (![self boolForKey: @"RememberLastUser"]) return nil;
  return [state objectForKey: @"LastUser"];
}

- (NSString *) lastSessionForUser: (NSString *)user
{
  NSDictionary *m = [state objectForKey: @"Sessions"];
  NSString *s = nil;
  if (user != nil && [self boolForKey: @"RememberLastUser"]
      && [m isKindOfClass: [NSDictionary class]])
    s = [m objectForKey: user];
  if (s == nil) s = [state objectForKey: @"LastSession"];
  return s;
}

- (void) rememberUser: (NSString *)user session: (NSString *)ident
{
  NSMutableDictionary *m;
  mode_t old;

  if (statePath == nil || ident == nil) return;
  [state setObject: ident forKey: @"LastSession"];
  if ([self boolForKey: @"RememberLastUser"] && user != nil)
    {
      m = [[[state objectForKey: @"Sessions"] mutableCopy] autorelease];
      if (![m isKindOfClass: [NSMutableDictionary class]])
        m = [NSMutableDictionary dictionary];
      [m setObject: ident forKey: user];
      [state setObject: m forKey: @"Sessions"];
      [state setObject: user forKey: @"LastUser"];
    }
  else
    {
      [state removeObjectForKey: @"Sessions"];
      [state removeObjectForKey: @"LastUser"];
    }
  old = umask(077);
  [state writeToFile: statePath atomically: YES];
  umask(old);
}

@end
