/* LGLoginController - the login screen and the greetd conversation. */
#import <AppKit/AppKit.h>
#import "LGGreetd.h"

typedef enum {
  LGIdle,          /* waiting for the user to type name + password */
  LGWaiting,       /* a request is in flight */
  LGPrompting,     /* PAM asked a further question; waiting for the user */
  LGStarting       /* start_session sent */
} LGState;

@interface LGLoginController : NSObject <LGGreetdDelegate>
{
  NSWindow *window;
  NSTextField *titleLabel, *bannerLabel, *nameLabel, *nameField;
  NSTextField *promptLabel, *messageLabel, *clockLabel, *sessionLabel;
  NSSecureTextField *secretField;
  NSTextField *visibleField;
  NSPopUpButton *sessionPopup;
  NSButton *loginButton, *restartButton, *powerButton, *cancelButton;
  NSTextView *fieldEditor;

  LGGreetd *greetd;
  NSArray *sessions;
  LGState state;
  NSString *lastRequest;      /* "create", "response", "start", "cancel" */
  char *pending;              /* password typed before create_session */
  size_t pendingLen;
  BOOL promptSecret;
  NSString *user;
  NSTimer *clockTimer;
}
- (void) setupWindow;
- (void) resetToIdle;
- (IBAction) login: (id)sender;
- (IBAction) cancel: (id)sender;
- (IBAction) powerOff: (id)sender;
- (IBAction) restart: (id)sender;

/* used by the self-test */
- (LGState) state;
- (NSTextField *) nameField;
- (NSSecureTextField *) secretField;
- (NSTextField *) visibleField;
- (NSPopUpButton *) sessionPopup;
- (NSTextField *) messageLabel;
- (NSTextField *) promptLabel;
- (NSArray *) sessions;
- (NSWindow *) window;
@end

/* Called with the start_session request just before the greeter exits;
   the self-test replaces this to keep running. */
extern void (*LGFinishHook)(void);
