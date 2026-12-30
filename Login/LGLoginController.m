#import "LGLoginController.h"
#import "LGSessions.h"
#import "LGConfig.h"
#include <sys/mman.h>
#include <unistd.h>
#include <string.h>
#include <stdlib.h>

/* Secrets live in fixed-size locked buffers so that the exact range that
   was mlock()ed is wiped and unlocked again. */
#define LG_SECRET_CAP 1024

static void freeSecret(char *buf)
{
  if (buf == NULL) return;
  explicit_bzero(buf, LG_SECRET_CAP);
  munlock(buf, LG_SECRET_CAP);
  free(buf);
}

void (*LGFinishHook)(void) = NULL;

/* ------------------------------------------------------------------ */
/* A field editor with no contextual menu, no spell checking and no
   pasteboard access: in a greeter, pasteboard and services both reach
   other processes (gpbs, service providers) that must not be started. */
@interface LGFieldEditor : NSTextView
@end
@implementation LGFieldEditor
- (NSMenu *) menuForEvent: (NSEvent *)e { return nil; }
- (NSMenu *) menu { return nil; }
- (void) copy: (id)s {}
- (void) cut: (id)s {}
- (void) paste: (id)s {}
- (void) pasteAsPlainText: (id)s {}
- (void) pasteAsRichText: (id)s {}
- (void) pasteFont: (id)s {}
- (void) pasteRuler: (id)s {}
- (void) copyFont: (id)s {}
- (void) copyRuler: (id)s {}
- (void) yank: (id)s {}
- (void) checkSpelling: (id)s {}
- (void) showGuessPanel: (id)s {}
- (void) otherMouseDown: (NSEvent *)e {}     /* X11 primary-selection paste */
- (void) otherMouseUp: (NSEvent *)e {}
- (BOOL) readSelectionFromPasteboard: (NSPasteboard *)pb { return NO; }
- (BOOL) readSelectionFromPasteboard: (NSPasteboard *)pb type: (NSString *)t { return NO; }
- (BOOL) writeSelectionToPasteboard: (NSPasteboard *)pb types: (NSArray *)t { return NO; }
- (id) validRequestorForSendType: (NSString *)s returnType: (NSString *)r { return nil; }
- (NSArray *) readablePasteboardTypes { return [NSArray array]; }
- (NSArray *) writablePasteboardTypes { return [NSArray array]; }
- (NSDragOperation) draggingEntered: (id)s { return NSDragOperationNone; }
- (BOOL) performDragOperation: (id)s { return NO; }
- (void) updateDragTypeRegistration {}
@end

/* Secure field: same restrictions, and the cell never exposes its text
   through the pasteboard either. */
@interface LGSecureField : NSSecureTextField
@end
@implementation LGSecureField
- (NSMenu *) menuForEvent: (NSEvent *)e { return nil; }
@end

/* Plain non-editable label that does not take part in key-view loops. */
static NSTextField *label(NSRect r, NSString *s, NSFont *f, NSTextAlignment a)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [t setStringValue: s ? s : @""];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setFont: f];
  [t setAlignment: a];
  [t setRefusesFirstResponder: YES];
  return t;
}

/* ------------------------------------------------------------------ */
@interface LGBackgroundView : NSView
{
  NSColor *bg;
  NSRect panel;
}
- (void) setBackground: (NSColor *)c;
- (void) setPanelRect: (NSRect)r;
@end

@implementation LGBackgroundView
- (void) setBackground: (NSColor *)c { ASSIGN(bg, c); }
- (void) setPanelRect: (NSRect)r { panel = r; [self setNeedsDisplay: YES]; }
- (BOOL) isOpaque { return YES; }
- (void) drawRect: (NSRect)r
{
  NSRect p = panel;
  [bg set];
  NSRectFill(r);
  /* drop shadow, then a NeXT-style raised panel */
  [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.35] set];
  NSRectFillUsingOperation(NSOffsetRect(p, 6, -6), NSCompositeSourceOver);
  [[NSColor colorWithCalibratedWhite: 0.67 alpha: 1.0] set];
  NSRectFill(p);
  [[NSColor whiteColor] set];
  NSRectFill(NSMakeRect(NSMinX(p), NSMaxY(p) - 1, NSWidth(p), 1));
  NSRectFill(NSMakeRect(NSMinX(p), NSMinY(p), 1, NSHeight(p)));
  [[NSColor blackColor] set];
  NSRectFill(NSMakeRect(NSMinX(p), NSMinY(p), NSWidth(p), 1));
  NSRectFill(NSMakeRect(NSMaxX(p) - 1, NSMinY(p), 1, NSHeight(p)));
  [[NSColor colorWithCalibratedWhite: 0.33 alpha: 1.0] set];
  NSRectFill(NSMakeRect(NSMinX(p) + 1, NSMinY(p) + 1, NSWidth(p) - 2, 1));
  NSRectFill(NSMakeRect(NSMaxX(p) - 2, NSMinY(p) + 1, 1, NSHeight(p) - 2));
  /* separator above the session row */
  [[NSColor colorWithCalibratedWhite: 0.45 alpha: 1.0] set];
  NSRectFill(NSMakeRect(NSMinX(p) + 16, NSMinY(p) + 60, NSWidth(p) - 32, 1));
  [[NSColor colorWithCalibratedWhite: 0.85 alpha: 1.0] set];
  NSRectFill(NSMakeRect(NSMinX(p) + 16, NSMinY(p) + 59, NSWidth(p) - 32, 1));
}
- (void) dealloc { [bg release]; [super dealloc]; }
@end

/* A borderless window must be told it may become key. */
@interface LGWindow : NSWindow
@end
@implementation LGWindow
- (BOOL) canBecomeKeyWindow { return YES; }
- (BOOL) canBecomeMainWindow { return YES; }
@end

static NSColor *parseColor(NSString *s)
{
  NSArray *c = [s componentsSeparatedByString: @" "];
  if ([c count] == 3)
    return [NSColor colorWithCalibratedRed: [[c objectAtIndex: 0] floatValue]
                                     green: [[c objectAtIndex: 1] floatValue]
                                      blue: [[c objectAtIndex: 2] floatValue]
                                     alpha: 1.0];
  return [NSColor colorWithCalibratedRed: 0.32 green: 0.33 blue: 0.36 alpha: 1.0];
}

/* ------------------------------------------------------------------ */
@implementation LGLoginController

- (LGState) state { return state; }
- (NSTextField *) nameField { return nameField; }
- (NSSecureTextField *) secretField { return secretField; }
- (NSTextField *) visibleField { return visibleField; }
- (NSPopUpButton *) sessionPopup { return sessionPopup; }
- (NSTextField *) messageLabel { return messageLabel; }
- (NSTextField *) promptLabel { return promptLabel; }
- (NSArray *) sessions { return sessions; }
- (NSWindow *) window { return window; }

- (void) wipePending
{
  freeSecret(pending);
  pending = NULL;
  pendingLen = 0;
}

/* Copy the field's text into a locked C buffer and clear the field. */
- (char *) takeSecretFrom: (NSTextField *)f length: (size_t *)lenp
{
  NSString *s = [f stringValue];
  char *buf = calloc(1, LG_SECRET_CAP);

  mlock(buf, LG_SECRET_CAP);
  /* longer than the buffer: send an empty answer (fails as a wrong one) */
  if (![s getCString: buf maxLength: LG_SECRET_CAP encoding: NSUTF8StringEncoding])
    explicit_bzero(buf, LG_SECRET_CAP);
  *lenp = strlen(buf);
  [f setStringValue: @""];
  /* drop the field editor's copy too */
  if ([window firstResponder] == fieldEditor
      || [[window firstResponder] isKindOfClass: [NSTextView class]])
    [(NSTextView *)[window firstResponder] setString: @""];
  return buf;
}

- (void) setMessage: (NSString *)m error: (BOOL)isError
{
  [messageLabel setTextColor: isError
     ? [NSColor colorWithCalibratedRed: 0.55 green: 0.0 blue: 0.0 alpha: 1.0]
     : [NSColor blackColor]];
  [messageLabel setStringValue: m ? m : @""];
}

- (void) updateControls
{
  BOOL idle = (state == LGIdle);
  BOOL prompting = (state == LGPrompting);
  BOOL power = [[LGConfig shared] boolForKey: @"AllowPowerActions"];

  [nameField setEditable: idle];
  [nameField setEnabled: idle];
  [secretField setHidden: prompting && !promptSecret];
  [visibleField setHidden: !(prompting && !promptSecret)];
  [secretField setEnabled: idle || prompting];
  [visibleField setEnabled: prompting];
  [sessionPopup setEnabled: idle || prompting];
  [loginButton setEnabled: idle || prompting];
  [cancelButton setHidden: !prompting];
  [restartButton setHidden: !power || prompting];
  [powerButton setHidden: !power || prompting];
  [restartButton setEnabled: idle];
  [powerButton setEnabled: idle];
  if (!prompting) [promptLabel setStringValue: @"Password:"];
}

- (void) focus: (NSView *)v
{
  [window makeFirstResponder: v];
}

- (void) resetToIdle
{
  [self wipePending];
  state = LGIdle;
  [secretField setStringValue: @""];
  [visibleField setStringValue: @""];
  [self updateControls];
  [self focus: [[nameField stringValue] length] ? (NSView *)secretField
                                                  : (NSView *)nameField];
}

- (LGSession *) selectedSession
{
  NSInteger i = [sessionPopup indexOfSelectedItem];
  if (i < 0 || i >= (NSInteger)[sessions count]) return nil;
  return [sessions objectAtIndex: i];
}

- (void) selectSessionIdent: (NSString *)ident
{
  NSUInteger i;
  for (i = 0; i < [sessions count]; i++)
    if ([[[sessions objectAtIndex: i] ident] isEqualToString: ident])
      {
        [sessionPopup selectItemAtIndex: i];
        return;
      }
}

- (void) tick: (NSTimer *)t
{
  NSDate *now = [NSDate date];
  [clockLabel setStringValue:
    [now descriptionWithCalendarFormat: @"%A, %e %B %Y   %H:%M"
                              timeZone: nil locale: nil]];
}

/* ---------------- window ---------------- */

- (NSButton *) button: (NSString *)t frame: (NSRect)r action: (SEL)a
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: t];
  [b setTarget: self];
  [b setAction: a];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRoundedBezelStyle];
  return b;
}

- (void) setupWindow
{
  LGConfig *cfg = [LGConfig shared];
  NSRect sf = [[NSScreen mainScreen] frame];
  NSRect p;
  LGBackgroundView *bv;
  NSString *title = [cfg stringForKey: @"Title"];
  NSString *banner = [cfg stringForKey: @"Banner"];
  NSString *last;
  CGFloat W = 480, H = 300, x0, y0, fx = 150, fw = 300;
  NSUInteger i;

  if ([title length] == 0)
    title = [[NSProcessInfo processInfo] hostName];

  window = [[LGWindow alloc] initWithContentRect: sf
                                       styleMask: NSBorderlessWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setLevel: NSNormalWindowLevel];
  [window setDelegate: (id)self];
  [window setReleasedWhenClosed: NO];
  [window setTitle: @"Login"];

  p = NSMakeRect(floor((sf.size.width - W) / 2), floor((sf.size.height - H) / 2 + 40), W, H);
  x0 = NSMinX(p); y0 = NSMinY(p);
  bv = [[[LGBackgroundView alloc] initWithFrame: NSMakeRect(0, 0, sf.size.width, sf.size.height)] autorelease];
  [bv setBackground: parseColor([cfg stringForKey: @"BackgroundColor"])];
  [bv setPanelRect: p];
  [window setContentView: bv];

  titleLabel = label(NSMakeRect(x0 + 16, y0 + H - 46, W - 32, 28), title,
                     [NSFont boldSystemFontOfSize: 20], NSCenterTextAlignment);
  bannerLabel = label(NSMakeRect(x0 + 16, y0 + H - 68, W - 32, 18), banner,
                      [NSFont systemFontOfSize: 11], NSCenterTextAlignment);
  nameLabel = label(NSMakeRect(x0 + 10, y0 + 186, fx - 18, 20), @"Name:",
                    [NSFont systemFontOfSize: 13], NSRightTextAlignment);
  nameField = [[[NSTextField alloc] initWithFrame:
                  NSMakeRect(x0 + fx, y0 + 184, fw, 24)] autorelease];
  promptLabel = label(NSMakeRect(x0 + 10, y0 + 150, fx - 18, 20), @"Password:",
                      [NSFont systemFontOfSize: 13], NSRightTextAlignment);
  secretField = [[[LGSecureField alloc] initWithFrame:
                    NSMakeRect(x0 + fx, y0 + 148, fw, 24)] autorelease];
  visibleField = [[[NSTextField alloc] initWithFrame:
                     NSMakeRect(x0 + fx, y0 + 148, fw, 24)] autorelease];
  messageLabel = label(NSMakeRect(x0 + 16, y0 + 112, W - 32, 30), @"",
                       [NSFont systemFontOfSize: 12], NSCenterTextAlignment);
  sessionLabel = label(NSMakeRect(x0 + 10, y0 + 76, fx - 18, 20), @"Session:",
                       [NSFont systemFontOfSize: 13], NSRightTextAlignment);
  sessionPopup = [[[NSPopUpButton alloc] initWithFrame:
                     NSMakeRect(x0 + fx, y0 + 72, fw - 100, 26) pullsDown: NO] autorelease];
  loginButton = [self button: @"Log In" frame: NSMakeRect(x0 + W - 108, y0 + 72, 92, 28)
                      action: @selector(login:)];
  /* no Return key equivalent: the text fields handle Return themselves,
     a default button would fire as well and send an empty password */
  [loginButton setImage: [NSImage imageNamed: @"common_ret"]];
  [loginButton setImagePosition: NSImageRight];
  restartButton = [self button: @"Restart" frame: NSMakeRect(x0 + 16, y0 + 16, 92, 28)
                        action: @selector(restart:)];
  powerButton = [self button: @"Power Off" frame: NSMakeRect(x0 + 116, y0 + 16, 92, 28)
                      action: @selector(powerOff:)];
  cancelButton = [self button: @"Cancel" frame: NSMakeRect(x0 + 16, y0 + 16, 92, 28)
                       action: @selector(cancel:)];
  [cancelButton setKeyEquivalent: @"\e"];
  clockLabel = label(NSMakeRect(0, 24, sf.size.width, 22), @"",
                     [NSFont systemFontOfSize: 14], NSCenterTextAlignment);
  [clockLabel setTextColor: [NSColor colorWithCalibratedWhite: 0.92 alpha: 1.0]];

  [nameField setTarget: self];
  [nameField setAction: @selector(nameEntered:)];
  [nameField setDelegate: (id)self];
  [secretField setTarget: self];
  [secretField setAction: @selector(login:)];
  [visibleField setTarget: self];
  [visibleField setAction: @selector(login:)];
  [nameField setNextKeyView: secretField];
  [secretField setNextKeyView: nameField];

  {
    NSView *views[] = { titleLabel, bannerLabel, nameLabel, nameField, promptLabel,
                        secretField, visibleField, messageLabel, sessionLabel,
                        sessionPopup, loginButton, restartButton, powerButton,
                        cancelButton, clockLabel };
    for (i = 0; i < sizeof(views) / sizeof(views[0]); i++)
      [bv addSubview: views[i]];
  }

  /* sessions */
  sessions = [LGFindSessions([cfg arrayForKey: @"WaylandSessionDirs"],
                             [cfg arrayForKey: @"X11SessionDirs"],
                             [cfg arrayForKey: @"HiddenSessions"]) retain];
  [sessionPopup removeAllItems];
  for (i = 0; i < [sessions count]; i++)
    [sessionPopup addItemWithTitle: [[sessions objectAtIndex: i] name]];
  if ([sessions count] == 0)
    {
      [sessionPopup addItemWithTitle: @"(no sessions installed)"];
      [sessionPopup setEnabled: NO];
    }
  if ([[cfg stringForKey: @"DefaultSession"] length])
    [self selectSessionIdent: [cfg stringForKey: @"DefaultSession"]];

  last = [cfg lastUser];
  if ([last length])
    [nameField setStringValue: last];
  {
    NSString *ls = [cfg lastSessionForUser: last];
    if (ls) [self selectSessionIdent: ls];
  }

  /* greetd */
  {
    NSString *sock = [[[NSProcessInfo processInfo] environment]
                        objectForKey: @"GREETD_SOCK"];
    NSString *err = nil;
    greetd = [[LGGreetd alloc] initWithSocketPath: sock delegate: self];
    if (sock == nil)
      [self setMessage: @"GREETD_SOCK is not set: Login must be started by greetd."
                 error: YES];
    else if (![greetd connect: &err])
      [self setMessage: err error: YES];
  }

  [self tick: nil];
  clockTimer = [NSTimer scheduledTimerWithTimeInterval: 15 target: self
                                              selector: @selector(tick:)
                                              userInfo: nil repeats: YES];
  state = LGIdle;
  [self updateControls];
  [window makeKeyAndOrderFront: nil];
  [self focus: [last length] ? (NSView *)secretField : (NSView *)nameField];
}

- (id) windowWillReturnFieldEditor: (NSWindow *)w toObject: (id)obj
{
  if (obj == secretField) return nil;     /* GNUstep's secure editor */
  if (fieldEditor == nil)
    {
      fieldEditor = [[LGFieldEditor alloc] initWithFrame: NSZeroRect];
      [fieldEditor setFieldEditor: YES];
      [fieldEditor setRichText: NO];
      [fieldEditor setImportsGraphics: NO];
      [fieldEditor setUsesFontPanel: NO];
      [fieldEditor setUsesRuler: NO];
      [fieldEditor setContinuousSpellCheckingEnabled: NO];
      [fieldEditor setAllowsUndo: NO];
    }
  return fieldEditor;
}

/* restore the user's last session when the name changes */
- (void) controlTextDidEndEditing: (NSNotification *)n
{
  if ([n object] == nameField)
    {
      NSString *ls = [[LGConfig shared] lastSessionForUser: [nameField stringValue]];
      if (ls) [self selectSessionIdent: ls];
    }
}

- (void) nameEntered: (id)sender
{
  if ([[nameField stringValue] length] == 0) return;
  if ([[secretField stringValue] length] == 0)
    [self focus: secretField];
  else
    [self login: sender];
}

/* ---------------- greetd conversation ---------------- */

- (void) send: (NSString *)what
{
  lastRequest = what;
  state = LGWaiting;
  [self updateControls];
}

- (IBAction) login: (id)sender
{
  if (state == LGPrompting)
    {
      NSTextField *f = promptSecret ? (NSTextField *)secretField : visibleField;
      size_t len;
      char *answer = [self takeSecretFrom: f length: &len];
      [self send: @"response"];
      [self setMessage: @"" error: NO];
      [greetd postResponse: answer length: len];
      freeSecret(answer);
      return;
    }
  if (state != LGIdle) return;

  {
    NSString *name = [[nameField stringValue] stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *err = nil;
    if ([name length] == 0)
      {
        [self focus: nameField];
        return;
      }
    if ([self selectedSession] == nil)
      {
        [self setMessage: @"No desktop session is installed." error: YES];
        return;
      }
    if (![greetd connect: &err])
      {
        [self setMessage: err error: YES];
        return;
      }
    ASSIGN(user, name);
    [self wipePending];
    pending = [self takeSecretFrom: secretField length: &pendingLen];
    [self setMessage: @"" error: NO];
    [self send: @"create"];
    [greetd createSession: name];
  }
}

- (IBAction) cancel: (id)sender
{
  if (state != LGPrompting) return;
  [self setMessage: @"" error: NO];
  [self send: @"cancel"];
  [greetd cancelSession];
}

- (void) finish
{
  LGSession *s = [self selectedSession];
  [[LGConfig shared] rememberUser: user session: [s ident]];
  if (LGFinishHook) { LGFinishHook(); return; }
  /* greetd starts the session once the greeter has exited. Leave at
     once: -terminate: may wait on Distributed Objects replies. */
  _exit(0);
}

- (void) greetd: (LGGreetd *)g didReceive: (NSDictionary *)reply
          error: (NSString *)error
{
  NSString *type = [reply objectForKey: @"type"];

  if (reply == nil)
    {
      [self setMessage: [NSString stringWithFormat: @"%@", error] error: YES];
      [greetd close];        /* reconnect on the next attempt */
      [self resetToIdle];
      return;
    }

  if ([lastRequest isEqualToString: @"cancel"])
    {
      [self resetToIdle];
      return;
    }

  if ([type isEqualToString: @"success"])
    {
      if ([lastRequest isEqualToString: @"start"])
        {
          [self finish];
          return;
        }
      /* authenticated: start the chosen session */
      [self wipePending];
      {
        LGSession *s = [self selectedSession];
        NSString *wrap = [[LGConfig shared] stringForKey: @"X11Wrapper"];
        [self setMessage: [NSString stringWithFormat: @"Starting %@…", [s name]]
                   error: NO];
        [self send: @"start"];
        state = LGStarting;
        [self updateControls];
        [greetd startSession: [s commandWithX11Wrapper: wrap]
                         env: [s environment]];
      }
      return;
    }

  if ([type isEqualToString: @"error"])
    {
      NSString *et = [reply objectForKey: @"error_type"];
      NSString *desc = [reply objectForKey: @"description"];
      if ([et isEqualToString: @"auth_error"])
        [self setMessage: @"Login incorrect." error: YES];
      else
        [self setMessage: [desc length] ? desc : @"Login failed." error: YES];
      /* After a failed start_session the PAM session is gone already;
         otherwise tell greetd to drop the half-open one. */
      [self send: @"cancel"];
      [greetd cancelSession];
      return;
    }

  if ([type isEqualToString: @"auth_message"])
    {
      NSString *mt = [reply objectForKey: @"auth_message_type"];
      NSString *msg = [reply objectForKey: @"auth_message"];
      if (![msg isKindOfClass: [NSString class]]) msg = @"";
      msg = [msg stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];

      if ([mt isEqualToString: @"info"] || [mt isEqualToString: @"error"])
        {
          [self setMessage: msg error: [mt isEqualToString: @"error"]];
          [self send: @"response"];
          [greetd postResponse: NULL length: 0];
          return;
        }
      if ([mt isEqualToString: @"secret"] && pending != NULL)
        {
          /* the password typed on the login panel answers the first
             secret question; it is wiped right after being sent */
          [self send: @"response"];
          [greetd postResponse: pending length: pendingLen];
          [self wipePending];
          return;
        }
      /* any further question: ask the user */
      [self wipePending];
      promptSecret = ![mt isEqualToString: @"visible"];
      state = LGPrompting;
      [self updateControls];
      if ([msg length] > 0 && ![msg hasSuffix: @":"] && ![msg hasSuffix: @"?"])
        msg = [msg stringByAppendingString: @":"];
      if ([msg length] > 0
          && [[promptLabel font] widthOfString: msg] <= NSWidth([promptLabel frame]) - 4)
        [promptLabel setStringValue: msg];
      else
        {
          /* long PAM prompts go into the message line */
          [promptLabel setStringValue: promptSecret ? @"Secret:" : @"Answer:"];
          if ([msg length]) [self setMessage: msg error: NO];
        }
      [self focus: promptSecret ? (NSView *)secretField : (NSView *)visibleField];
      return;
    }

  [self setMessage: [NSString stringWithFormat: @"Unexpected reply from greetd: %@", type]
             error: YES];
  [self send: @"cancel"];
  [greetd cancelSession];
}

/* ---------------- power ---------------- */

- (void) runPower: (NSString *)key verb: (NSString *)verb
{
  NSArray *cmd = [[LGConfig shared] arrayForKey: key];
  NSTask *t;

  if (state != LGIdle || [cmd count] == 0) return;
  if (NSRunAlertPanel(verb, @"Do you really want to %@ the computer?",
                      verb, @"Cancel", nil, [verb lowercaseString])
      != NSAlertDefaultReturn)
    return;
  t = [[NSTask new] autorelease];
  [t setLaunchPath: [cmd objectAtIndex: 0]];
  [t setArguments: [cmd subarrayWithRange: NSMakeRange(1, [cmd count] - 1)]];
  NS_DURING
    [t launch];
    [t waitUntilExit];
    if ([t terminationStatus] != 0)
      [self setMessage: [NSString stringWithFormat:
                           @"Could not %@ (other users may be logged in).",
                           [verb lowercaseString]] error: YES];
  NS_HANDLER
    [self setMessage: [localException reason] error: YES];
  NS_ENDHANDLER
}

- (IBAction) powerOff: (id)sender { [self runPower: @"PowerOffCommand" verb: @"Power Off"]; }
- (IBAction) restart: (id)sender { [self runPower: @"RestartCommand" verb: @"Restart"]; }

@end
