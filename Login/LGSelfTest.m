/* Scripted self-test, built with "make selftest=yes" and driven by
 * tools/selftest.sh (which starts tools/mock-greetd.py and writes the
 * session fixtures). */
#import <AppKit/AppKit.h>
#import "LGLoginController.h"
#import "LGGreetd.h"
#import "LGSessions.h"
#import "LGConfig.h"
#include <unistd.h>

static int passed = 0, failed = 0;
static BOOL finished = NO;

static void check(BOOL ok, NSString *what)
{
  if (ok) passed++; else failed++;
  fprintf(stderr, "%s %s\n", ok ? "PASS" : "FAIL", [what UTF8String]);
}

static void finishHook(void) { finished = YES; }

typedef BOOL (*LGCond)(LGLoginController *);
static BOOL isIdle(LGLoginController *c) { return [c state] == LGIdle; }
static BOOL isFinished(LGLoginController *c) { return finished; }
static BOOL settled(LGLoginController *c);

static BOOL waitFor(LGCond cond, LGLoginController *c, NSTimeInterval secs)
{
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow: secs];
  while (!cond(c) && [end timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                             beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
  return cond(c);
}

static NSString *mockLog(void)
{
  NSString *p = [[[NSProcessInfo processInfo] environment] objectForKey: @"LG_MOCK_LOG"];
  NSString *s = [NSString stringWithContentsOfFile: p encoding: NSUTF8StringEncoding error: NULL];
  return s ? s : @"";
}

static NSString *lastStarted(void)
{
  NSArray *lines = [mockLog() componentsSeparatedByString: @"\n"];
  NSEnumerator *e = [lines reverseObjectEnumerator];
  NSString *l;
  while ((l = [e nextObject]) != nil)
    if ([l hasPrefix: @"STARTED "]) return [l substringFromIndex: 8];
  return nil;
}

static void selectSession(LGLoginController *c, NSString *ident)
{
  NSArray *s = [c sessions];
  NSUInteger i;
  for (i = 0; i < [s count]; i++)
    if ([[[s objectAtIndex: i] ident] isEqualToString: ident])
      [[c sessionPopup] selectItemAtIndex: i];
}

static void attempt(LGLoginController *c, NSString *user, NSString *pw, NSString *sess)
{
  [[c nameField] setStringValue: user];
  [[c secretField] setStringValue: pw];
  if (sess) selectSession(c, sess);
  finished = NO;
  [c login: nil];
}

static BOOL settled(LGLoginController *c)
{
  return finished || [c state] == LGIdle || [c state] == LGPrompting;
}

static void unitTests(void)
{
  char out[256];
  const char *in = "a\"b\\c\n\001\xc3\xa9";
  size_t n = LGJSONEscape(in, strlen(in), out);
  check(strcmp(out, "a\\\"b\\\\c\\u000a\\u0001\xc3\xa9") == 0 && n == strlen(out),
        @"JSON escaping of quotes, backslash, control chars, UTF-8");
  {
    NSData *d = [[NSString stringWithFormat: @"{\"r\":\"%s\"}", out]
                   dataUsingEncoding: NSUTF8StringEncoding];
    id o = [NSJSONSerialization JSONObjectWithData: d options: 0 error: NULL];
    check([[o objectForKey: @"r"] isEqualToString:
             [NSString stringWithUTF8String: in]], @"escaped secret round-trips through a JSON parser");
  }

  check([LGSplitExec(@"sway") isEqual: [NSArray arrayWithObject: @"sway"]], @"Exec: single word");
  check([LGSplitExec(@"\"/opt/my wm/bin/wm\" --flag %U")
          isEqual: [NSArray arrayWithObjects: @"/opt/my wm/bin/wm", @"--flag", nil]],
        @"Exec: quoted path with space, field code dropped");
  check([LGSplitExec(@"env FOO=1 \"a\\\"b\" 100%%")
          isEqual: [NSArray arrayWithObjects: @"env", @"FOO=1", @"a\"b", @"100%", nil]],
        @"Exec: escaped quote inside quotes, %% literal");
  check([LGSplitExec(@"uwsm start -- hyprland.desktop") count] == 4, @"Exec: uwsm line");
  check([LGSplitExec(@"   ") count] == 0, @"Exec: blank");
}

static void sessionTests(LGLoginController *c)
{
  NSArray *s = [c sessions];
  NSMutableArray *names = [NSMutableArray array];
  NSEnumerator *e = [s objectEnumerator];
  LGSession *x;
  LGSession *gx = nil, *sway = nil;

  while ((x = [e nextObject]) != nil)
    {
      [names addObject: [x name]];
      if ([[x ident] isEqualToString: @"x11/gnome"]) gx = x;
      if ([[x ident] isEqualToString: @"wayland/sway"]) sway = x;
    }
  fprintf(stderr, "     sessions: %s\n", [[names description] UTF8String]);
  check([names containsObject: @"GNOME (Wayland)"] && [names containsObject: @"GNOME (X11)"],
        @"same-named Wayland/X11 sessions are told apart");
  check(![names containsObject: @"Hidden"], @"Hidden=true session skipped");
  check(![names containsObject: @"Missing"], @"TryExec of a missing program skips the session");
  check(![names containsObject: @"Secret WM"], @"HiddenSessions config removes a session");
  check([names containsObject: @"Window Maker DE"], @"Name[de] used for LANG=de_DE");
  check([names containsObject: @"Sway Local"] && ![names containsObject: @"Sway"],
        @"first session directory wins for the same file name");
  check([[[gx commandWithX11Wrapper: @"/W"] objectAtIndex: 0] isEqual: @"/W"]
        && [[[gx commandWithX11Wrapper: @"/W"] objectAtIndex: 1] isEqual: @"gnome-session --x"],
        @"X11 session wrapped, Exec passed as one argument");
  check([[gx environment] containsObject: @"XDG_SESSION_TYPE=x11"]
        && [[gx environment] containsObject: @"XDG_CURRENT_DESKTOP=GNOME:Classic"],
        @"X11 environment with DesktopNames");
  check([[sway commandWithX11Wrapper: @"/W"] isEqual: [NSArray arrayWithObject: @"sway"]]
        && [[sway environment] containsObject: @"XDG_SESSION_TYPE=wayland"],
        @"Wayland session runs Exec directly");
}

static void flowTests(LGLoginController *c)
{
  NSString *st;

  /* wrong password */
  attempt(c, @"alice", @"wrong", @"wayland/sway");
  check([c state] == LGWaiting, @"UI waits while greetd answers");
  check([[[c secretField] stringValue] length] == 0, @"password field cleared at submit");
  waitFor(isIdle, c, 5);
  check([[[c messageLabel] stringValue] isEqual: @"Login incorrect."] && !finished,
        @"wrong password: 'Login incorrect.' and back to idle");
  check([mockLog() rangeOfString: @"\"response\": \"<5 chars>\""].location != NSNotFound,
        @"password sent once, as typed");
  check([mockLog() rangeOfString: @"cancel_session"].location != NSNotFound,
        @"failed attempt cancels the greetd session");

  /* good password, Wayland */
  attempt(c, @"alice", @"secret", @"wayland/sway");
  waitFor(isFinished, c, 5);
  st = lastStarted();
  check(finished && [st rangeOfString: @"\"cmd\": [\"sway\"]"].location != NSNotFound
        && [st rangeOfString: @"\"user\": \"alice\""].location != NSNotFound,
        @"alice logs in to sway (Wayland)");
  [c resetToIdle];

  /* two-factor */
  attempt(c, @"bob", @"hunter2", @"x11/wmaker");
  waitFor(settled, c, 5);
  check([c state] == LGPrompting && [[[c promptLabel] stringValue] isEqual: @"Verification code:"]
        && ![[c visibleField] isHidden] && [[c secretField] isHidden],
        @"bob: second PAM question shown as a visible prompt");
  [[c visibleField] setStringValue: @"123456"];
  [c login: nil];
  waitFor(isFinished, c, 5);
  st = lastStarted();
  check(finished && [st rangeOfString: @"x11-session"].location != NSNotFound
        && [st rangeOfString: @"\"user\": \"bob\""].location != NSNotFound
        && [st rangeOfString: @"XDG_SESSION_TYPE=x11"].location != NSNotFound,
        @"bob logs in to Window Maker (X11) after the one-time code");
  check([mockLog() rangeOfString: @"{\"type\": \"post_auth_message_response\"}"].location != NSNotFound,
        @"info message answered with no response");
  [c resetToIdle];

  /* cancel in the middle */
  attempt(c, @"bob", @"hunter2", nil);
  waitFor(settled, c, 5);
  [c cancel: nil];
  waitFor(isIdle, c, 5);
  check([c state] == LGIdle && !finished && [[c visibleField] isHidden],
        @"Cancel during a prompt returns to the login panel");

  /* passwordless */
  attempt(c, @"carol", @"", @"wayland/gnome");
  waitFor(isFinished, c, 5);
  check(finished && [lastStarted() rangeOfString: @"carol"].location != NSNotFound,
        @"carol (no password) logs in");
  [c resetToIdle];

  /* session fails to start */
  attempt(c, @"dave", @"pw", nil);
  waitFor(isIdle, c, 5);
  check(!finished && [[[c messageLabel] stringValue] hasPrefix: @"could not start session"],
        @"start_session error shown, back to idle");

  /* empty name does nothing */
  attempt(c, @"  ", @"x", nil);
  check([c state] == LGIdle, @"blank name is not sent to greetd");

  /* remembered state */
  {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:
                         [[[LGConfig shared] stringForKey: @"StateFile"] stringByExpandingTildeInPath]];
    check([[d objectForKey: @"LastUser"] isEqual: @"carol"]
          && [[[d objectForKey: @"Sessions"] objectForKey: @"bob"] isEqual: @"x11/wmaker"]
          && [[[d objectForKey: @"Sessions"] objectForKey: @"alice"] isEqual: @"wayland/sway"],
          @"last user and per-user session remembered");
    check([[d description] rangeOfString: @"secret"].location == NSNotFound
          && [[d description] rangeOfString: @"hunter2"].location == NSNotFound,
          @"no password in the state file");
  }
  check([mockLog() rangeOfString: @"secret\""].location == NSNotFound,
        @"(mock never logs secrets)");
}

static void hardeningTests(LGLoginController *c)
{
  NSWindow *w = [c window];
  id ed;
  [w makeFirstResponder: [c nameField]];
  ed = [w fieldEditor: NO forObject: [c nameField]];
  check([NSStringFromClass([ed class]) isEqual: @"LGFieldEditor"]
        && [ed menuForEvent: nil] == nil && ![ed isRichText],
        @"name field uses the restricted field editor (no menu, plain text)");
  check([[NSUserDefaults standardUserDefaults] boolForKey: @"GSSuppressAppIcon"]
        && [[NSUserDefaults standardUserDefaults] boolForKey: @"GSDisableSpellCheckerServer"],
        @"hardening defaults forced");
  check([[NSApp mainMenu] numberOfItems] == 0 && [NSApp servicesMenu] == nil,
        @"no main menu items, no Services menu");
  check([[NSApp delegate] applicationShouldTerminate: NSApp] == NSTerminateCancel,
        @"the greeter refuses to quit");
}

void LGRunSelfTest(LGLoginController *c)
{
  LGFinishHook = finishHook;
  unitTests();
  sessionTests(c);
  hardeningTests(c);
  if (![[[[NSProcessInfo processInfo] environment] objectForKey: @"LG_SKIP_FLOW"] length])
    flowTests(c);
  fprintf(stderr, "\n%d passed, %d failed\n", passed, failed);
  _exit(failed ? 1 : 0);
}
