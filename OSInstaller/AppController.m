/* AppController - single window of OSInstaller.app, a GNUstep installer
   that puts Debian + GNUstep onto the hard disk of a UEFI amd64 PC.

   The real work is done by osinstaller-backend.sh (in the app's
   Resources).  The application itself must run as root - start it with
   su, there is deliberately no sudo / polkit / pkexec support.  As a
   normal user only a dry run (which changes nothing) is possible. */
#import "AppController.h"
#include <unistd.h>
#include <sys/utsname.h>

#define WIN_W 1000
#define WIN_H 640
#define ROW   26
#define LBL_W 112
#define CTL_X 120

static NSString *DefaultPackages =
  @"gnustep gnustep-games gnustep-devel menu wmaker xorg "
  @"bubblefishymon wmnd pcmciautils mc screen man-db";

static NSString *ESPType = @"c12a7328-f81f-11d2-ba4b-00a0c93ec93b";

/* ------------------------------------------------------------------ */
/* view helpers                                                        */

static NSTextField *makeLabel(NSString *text, NSRect frame)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: frame] autorelease];
  [f setStringValue: text];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  return f;
}

static NSTextField *makeRowLabel(NSString *text, CGFloat y)
{
  NSTextField *f = makeLabel(text, NSMakeRect(4, y + 3, LBL_W, 18));
  [f setAlignment: NSRightTextAlignment];
  return f;
}

static NSTextField *makeField(NSRect frame, NSString *value)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: frame] autorelease];
  [f setEditable: YES];
  [f setBezeled: YES];
  [f setStringValue: value ? value : @""];
  return f;
}

static NSSecureTextField *makeSecure(NSRect frame)
{
  NSSecureTextField *f = [[[NSSecureTextField alloc] initWithFrame: frame]
                           autorelease];
  [f setEditable: YES];
  [f setBezeled: YES];
  return f;
}

static NSButton *makeButton(NSString *title, NSRect frame, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: frame] autorelease];
  [b setTitle: title];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: a];
  return b;
}

static NSButton *makeCheck(NSString *title, NSRect frame, BOOL on,
                           id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: frame] autorelease];
  [b setTitle: title];
  [b setButtonType: NSSwitchButton];
  [b setState: on ? NSOnState : NSOffState];
  [b setTarget: target];
  [b setAction: a];
  return b;
}

static NSPopUpButton *makePopup(NSRect frame, id target, SEL a)
{
  NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame: frame
                                                 pullsDown: NO] autorelease];
  [p setAutoenablesItems: NO];
  [p setTarget: target];
  [p setAction: a];
  return p;
}

static NSComboBox *makeCombo(NSRect frame, NSArray *items, NSString *value)
{
  NSComboBox *c = [[[NSComboBox alloc] initWithFrame: frame] autorelease];
  [c addItemsWithObjectValues: items];
  [c setCompletes: YES];
  [c setStringValue: value];
  return c;
}

/* An NSBox whose content area is `height' high, `width' wide and whose
   top edge is at `top'. */
static NSBox *makeBox(NSView *parent, NSString *title, CGFloat x,
                      CGFloat top, CGFloat width, CGFloat height)
{
  NSBox *box = [[[NSBox alloc] initWithFrame:
                   NSMakeRect(x, 0, width, height + 30)] autorelease];
  NSRect f;
  [box setTitle: title];
  [box setTitlePosition: NSAtTop];
  [box setBorderType: NSGrooveBorder];
  [box setContentViewMargins: NSMakeSize(4, 4)];
  [box setFrameFromContentFrame: NSMakeRect(x, 0, width - 8, height)];
  f = [box frame];
  f.origin.x = x;
  f.size.width = width;
  f.origin.y = top - f.size.height;
  [box setFrame: f];
  [parent addSubview: box];
  return box;
}

static CGFloat rowY(NSBox *box, int row)
{
  return [[box contentView] frame].size.height - (row + 1) * ROW;
}

static void addTo(NSBox *box, NSView *v)
{
  [[box contentView] addSubview: v];
}

static NSString *trim(NSString *s)
{
  return [s stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL matches(NSString *s, NSString *allowedFirst, NSString *allowed,
                    NSUInteger maxLen)
{
  NSCharacterSet *first, *rest;
  NSUInteger i, n = [s length];
  if (n == 0 || n > maxLen)
    return NO;
  first = [NSCharacterSet characterSetWithCharactersInString: allowedFirst];
  rest = [NSCharacterSet characterSetWithCharactersInString: allowed];
  for (i = 0; i < n; i++)
    if (![(i == 0 ? first : rest) characterIsMember: [s characterAtIndex: i]])
      return NO;
  return YES;
}

static NSString *formatSize(NSString *bytes)
{
  double b = [bytes doubleValue];
  if (b >= 1e12)
    return [NSString stringWithFormat: @"%.1f TB", b / 1e12];
  if (b >= 1e9)
    return [NSString stringWithFormat: @"%.1f GB", b / 1e9];
  return [NSString stringWithFormat: @"%.0f MB", b / 1e6];
}

static NSString *findExecutable(NSArray *candidates)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *e = [candidates objectEnumerator];
  NSString *p;
  while ((p = [e nextObject]) != nil)
    if ([fm isExecutableFileAtPath: p])
      return p;
  return nil;
}

/* lsblk -P escapes unusual bytes as \xHH */
static NSString *unescapeLsblk(NSString *s)
{
  NSData *in;
  NSMutableData *out;
  const unsigned char *b;
  NSUInteger i, n;
  NSString *r;

  if ([s rangeOfString: @"\\x"].location == NSNotFound)
    return s;
  in = [s dataUsingEncoding: NSUTF8StringEncoding];
  b = [in bytes];
  n = [in length];
  out = [NSMutableData dataWithCapacity: n];
  for (i = 0; i < n; i++)
    {
      unsigned int v;
      if (b[i] == '\\' && i + 3 < n + 0 && b[i + 1] == 'x'
          && sscanf((const char *)b + i + 2, "%2x", &v) == 1)
        {
          unsigned char c = (unsigned char)v;
          [out appendBytes: &c length: 1];
          i += 3;
        }
      else
        [out appendBytes: b + i length: 1];
    }
  r = [[[NSString alloc] initWithData: out encoding: NSUTF8StringEncoding]
        autorelease];
  return r ? r : s;
}

static NSMutableDictionary *parseLsblkLine(NSString *line)
{
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  NSUInteger i = 0, n = [line length];

  while (i < n)
    {
      NSRange eq, q;
      NSUInteger start;
      while (i < n && [line characterAtIndex: i] == ' ')
        i++;
      if (i >= n)
        break;
      eq = [line rangeOfString: @"=\"" options: 0
                         range: NSMakeRange(i, n - i)];
      if (eq.location == NSNotFound)
        break;
      start = NSMaxRange(eq);
      q = [line rangeOfString: @"\"" options: 0
                        range: NSMakeRange(start, n - start)];
      if (q.location == NSNotFound)
        break;
      [d setObject: unescapeLsblk([line substringWithRange:
                                     NSMakeRange(start, q.location - start)])
            forKey: [line substringWithRange:
                            NSMakeRange(i, eq.location - i)]];
      i = q.location + 1;
    }
  return d;
}

/* ------------------------------------------------------------------ */

@interface AppController (Private)
- (void) buildMenu;
- (void) buildWindow;
- (void) setRunning: (BOOL)running;
- (void) appendLog: (NSString *)text color: (NSColor *)color;
- (void) taskOutput: (NSNotification *)n;
- (void) finishTask;
- (void) updateWarning;
- (NSString *) selectedPath: (NSPopUpButton *)p;
@end

@implementation AppController

+ (BOOL) isRoot
{
  return geteuid() == 0;
}

+ (BOOL) isUEFI
{
  return [[NSFileManager defaultManager] fileExistsAtPath: @"/sys/firmware/efi"];
}

+ (BOOL) isAmd64
{
  struct utsname u;
  return uname(&u) == 0 && strcmp(u.machine, "x86_64") == 0;
}

- (id) init
{
  if ((self = [super init]) != nil)
    {
      inputs = [NSMutableArray new];
      pending = [NSMutableData new];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [inputs release];
  [devices release];
  [task release];
  [taskInput release];
  [pending release];
  [failure release];
  [window release];
  [super dealloc];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  [self buildMenu];
  [self buildWindow];
  [self refreshDisks: nil];
  [self setRunning: NO];
  [window center];
  [window makeKeyAndOrderFront: self];
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)sender
{
  return YES;
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (id)sender
{
  int i;
  if (task == nil || ![task isRunning])
    return NSTerminateNow;
  if (NSRunAlertPanel(@"Installation running",
                      @"An installation is in progress. Abort it and quit?",
                      @"Keep Installing", @"Abort and Quit", nil)
      == NSAlertDefaultReturn)
    return NSTerminateCancel;
  NS_DURING
    [taskInput writeData: [@"ABORT\n" dataUsingEncoding:
                                         NSUTF8StringEncoding]];
  NS_HANDLER
    [task terminate];
  NS_ENDHANDLER
  /* give the back end time to unmount /target */
  for (i = 0; i < 300 && [task isRunning]; i++)
    [[NSRunLoop currentRunLoop] runUntilDate:
       [NSDate dateWithTimeIntervalSinceNow: 0.1]];
  return NSTerminateNow;
}

/* ------------------------------------------------------------------ */
/* UI construction                                                     */

- (void) buildMenu
{
  NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"OSInstaller"]
                   autorelease];
  NSMenu *edit = [[[NSMenu alloc] initWithTitle: @"Edit"] autorelease];
  NSMenuItem *item;

  [menu addItemWithTitle: @"Info..." action: @selector(showInfo:)
           keyEquivalent: @""];
  item = [menu addItemWithTitle: @"Edit" action: NULL keyEquivalent: @""];
  [edit addItemWithTitle: @"Cut" action: @selector(cut:)
           keyEquivalent: @"x"];
  [edit addItemWithTitle: @"Copy" action: @selector(copy:)
           keyEquivalent: @"c"];
  [edit addItemWithTitle: @"Paste" action: @selector(paste:)
           keyEquivalent: @"v"];
  [edit addItemWithTitle: @"Select All" action: @selector(selectAll:)
           keyEquivalent: @"a"];
  [menu setSubmenu: edit forItem: item];
  [menu addItemWithTitle: @"Refresh Disks" action: @selector(refreshDisks:)
           keyEquivalent: @"r"];
  [menu addItemWithTitle: @"Save Log..." action: @selector(saveLog:)
           keyEquivalent: @"s"];
  [menu addItemWithTitle: @"Hide" action: @selector(hide:)
           keyEquivalent: @"h"];
  [menu addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: menu];
}

- (void) buildWindow
{
  NSView *cv;
  NSBox *box;
  NSImageView *iv;
  NSTextField *t;
  NSScrollView *sv;
  CGFloat top, y, lx = 10, lw = 480, rx = 500, rw = 490;
  NSString *s;
  NSArray *suites;
  int i;

  window = [[NSWindow alloc]
             initWithContentRect: NSMakeRect(0, 0, WIN_W, WIN_H)
                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                  | NSMiniaturizableWindowMask
                         backing: NSBackingStoreBuffered
                           defer: NO];
  [window setTitle: @"GNUstep OS Installer"];
  [window setReleasedWhenClosed: NO];
  cv = [window contentView];

  /* --- header ---------------------------------------------------- */
  iv = [[[NSImageView alloc] initWithFrame:
          NSMakeRect(lx, WIN_H - 64, 56, 56)] autorelease];
  [iv setImage: [NSApp applicationIconImage]];
  [iv setEditable: NO];
  [cv addSubview: iv];
  t = makeLabel(@"Install GNUstep", NSMakeRect(lx + 64, WIN_H - 32, 400, 24));
  [t setFont: [NSFont boldSystemFontOfSize: 18]];
  [cv addSubview: t];
  [cv addSubview: makeLabel(@"Debian with GNUstep and Window Maker, "
                            @"for UEFI amd64 PCs",
                            NSMakeRect(lx + 64, WIN_H - 50, 410, 18))];
  firmwareLabel = makeLabel(@"", NSMakeRect(lx + 64, WIN_H - 68, 410, 18));
  [firmwareLabel setFont: [NSFont boldSystemFontOfSize: 0]];
  [cv addSubview: firmwareLabel];
  if (![AppController isAmd64] || ![AppController isUEFI])
    {
      [firmwareLabel setTextColor: [NSColor redColor]];
      [firmwareLabel setStringValue: ![AppController isAmd64]
        ? @"Not an amd64 machine - only a dry run is possible."
        : @"Not booted via UEFI - only a dry run is possible."];
    }
  else if (![AppController isRoot])
    {
      [firmwareLabel setTextColor: [NSColor redColor]];
      [firmwareLabel setStringValue:
        @"Not running as root (use su) - only a dry run is possible."];
    }
  else
    {
      [firmwareLabel setTextColor:
        [NSColor colorWithCalibratedRed: 0 green: 0.45 blue: 0 alpha: 1]];
      [firmwareLabel setStringValue: @"UEFI firmware, amd64, running as root."];
    }
  top = WIN_H - 76;

  /* --- target disk ----------------------------------------------- */
  box = makeBox(cv, @"Target Disk", lx, top, lw, 6 * ROW + 4);
  y = rowY(box, 0);
  addTo(box, makeRowLabel(@"Mode:", y));
  modePopup = makePopup(NSMakeRect(CTL_X, y, 340, 24), self,
                        @selector(modeChanged:));
  [modePopup addItemWithTitle: @"Erase entire disk (automatic GPT layout)"];
  [modePopup addItemWithTitle: @"Use existing partitions"];
  addTo(box, modePopup);

  y = rowY(box, 1);
  addTo(box, makeRowLabel(@"Disk:", y));
  diskPopup = makePopup(NSMakeRect(CTL_X, y, 262, 24), self,
                        @selector(diskChanged:));
  addTo(box, diskPopup);
  refreshButton = makeButton(@"Refresh", NSMakeRect(CTL_X + 268, y, 72, 24),
                             self, @selector(refreshDisks:));
  addTo(box, refreshButton);

  y = rowY(box, 2);
  addTo(box, makeRowLabel(@"Filesystem:", y));
  fsPopup = makePopup(NSMakeRect(CTL_X, y, 90, 24), nil, NULL);
  [fsPopup addItemWithTitle: @"ext4"];
  [fsPopup addItemWithTitle: @"xfs"];
  [fsPopup addItemWithTitle: @"btrfs"];
  addTo(box, fsPopup);
  t = makeLabel(@"EFI size (MiB):", NSMakeRect(CTL_X + 110, y + 3, 120, 18));
  [t setAlignment: NSRightTextAlignment];
  addTo(box, t);
  espSizeField = makeField(NSMakeRect(CTL_X + 236, y, 64, 22), @"512");
  addTo(box, espSizeField);

  y = rowY(box, 3);
  addTo(box, makeRowLabel(@"Root partition:", y));
  rootPartPopup = makePopup(NSMakeRect(CTL_X, y, 340, 24), self,
                            @selector(modeChanged:));
  addTo(box, rootPartPopup);

  y = rowY(box, 4);
  addTo(box, makeRowLabel(@"EFI partition:", y));
  espPartPopup = makePopup(NSMakeRect(CTL_X, y, 262, 24), self,
                           @selector(modeChanged:));
  addTo(box, espPartPopup);
  formatEspCheck = makeCheck(@"Format", NSMakeRect(CTL_X + 268, y + 2, 80, 20),
                             NO, self, @selector(modeChanged:));
  [formatEspCheck setToolTip: @"Leave unchecked to keep other operating "
                              @"systems' boot loaders on a shared ESP"];
  addTo(box, formatEspCheck);

  y = rowY(box, 5);
  diskWarning = makeLabel(@"", NSMakeRect(8, y + 3, lw - 24, 18));
  [diskWarning setTextColor: [NSColor redColor]];
  addTo(box, diskWarning);
  top = NSMinY([box frame]) - 4;

  /* --- system ---------------------------------------------------- */
  box = makeBox(cv, @"System", lx, top, lw, 5 * ROW + 4);
  y = rowY(box, 0);
  addTo(box, makeRowLabel(@"Debian suite:", y));
  suitePopup = makePopup(NSMakeRect(CTL_X, y, 340, 24), nil, NULL);
  suites = [NSArray arrayWithObjects:
    @"trixie", @"trixie - Debian 13 (stable)",
    @"forky", @"forky - testing",
    @"sid", @"sid - unstable",
    @"bookworm", @"bookworm - Debian 12 (oldstable)", nil];
  for (i = 0; i < (int)[suites count]; i += 2)
    {
      [suitePopup addItemWithTitle: [suites objectAtIndex: i + 1]];
      [[suitePopup lastItem] setRepresentedObject: [suites objectAtIndex: i]];
    }
  addTo(box, suitePopup);

  y = rowY(box, 1);
  addTo(box, makeRowLabel(@"Mirror:", y));
  mirrorBox = makeCombo(NSMakeRect(CTL_X, y, 340, 24),
    [NSArray arrayWithObjects: @"http://deb.debian.org/debian",
             @"http://ftp.ch.debian.org/debian",
             @"http://ftp.de.debian.org/debian",
             @"http://ftp.us.debian.org/debian", nil],
    @"http://deb.debian.org/debian");
  addTo(box, mirrorBox);

  y = rowY(box, 2);
  addTo(box, makeRowLabel(@"Hostname:", y));
  hostField = makeField(NSMakeRect(CTL_X, y + 1, 200, 22), @"gnustep");
  addTo(box, hostField);

  y = rowY(box, 3);
  addTo(box, makeRowLabel(@"Locale:", y));
  s = [[[NSProcessInfo processInfo] environment] objectForKey: @"LANG"];
  if (s == nil || [s rangeOfString: @"_"].location == NSNotFound)
    s = @"en_US.UTF-8";
  s = [s stringByReplacingOccurrencesOfString: @".utf8"
                                   withString: @".UTF-8"];
  localeBox = makeCombo(NSMakeRect(CTL_X, y, 200, 24),
    [NSArray arrayWithObjects: @"en_US.UTF-8", @"en_GB.UTF-8",
             @"de_CH.UTF-8", @"de_DE.UTF-8", @"fr_CH.UTF-8",
             @"fr_FR.UTF-8", @"it_CH.UTF-8", @"it_IT.UTF-8",
             @"es_ES.UTF-8", @"nl_NL.UTF-8", @"pl_PL.UTF-8",
             @"pt_BR.UTF-8", @"sv_SE.UTF-8", @"ja_JP.UTF-8", nil], s);
  addTo(box, localeBox);

  y = rowY(box, 4);
  addTo(box, makeRowLabel(@"Time zone:", y));
  s = [NSString stringWithContentsOfFile: @"/etc/timezone"];
  s = s ? trim(s) : nil;
  if ([s length] == 0)
    {
      NSString *l = [[NSFileManager defaultManager]
                      pathContentOfSymbolicLinkAtPath: @"/etc/localtime"];
      NSRange r = [l rangeOfString: @"zoneinfo/"];
      s = (r.location != NSNotFound)
        ? [l substringFromIndex: NSMaxRange(r)] : @"Etc/UTC";
    }
  timezoneBox = makeCombo(NSMakeRect(CTL_X, y, 200, 24),
    [NSArray arrayWithObjects: @"Etc/UTC", @"Europe/Zurich",
             @"Europe/Berlin", @"Europe/London", @"Europe/Paris",
             @"Europe/Rome", @"America/New_York", @"America/Chicago",
             @"America/Los_Angeles", @"Asia/Tokyo", @"Australia/Sydney",
             nil], s);
  addTo(box, timezoneBox);
  top = NSMinY([box frame]) - 4;

  /* --- accounts -------------------------------------------------- */
  box = makeBox(cv, @"Accounts", lx, top, lw, 6 * ROW + 4);
  y = rowY(box, 0);
  addTo(box, makeRowLabel(@"Full name:", y));
  fullNameField = makeField(NSMakeRect(CTL_X, y + 1, 240, 22), @"");
  addTo(box, fullNameField);
  y = rowY(box, 1);
  addTo(box, makeRowLabel(@"User name:", y));
  userField = makeField(NSMakeRect(CTL_X, y + 1, 160, 22), @"me");
  addTo(box, userField);
  y = rowY(box, 2);
  addTo(box, makeRowLabel(@"Password:", y));
  userPw1 = makeSecure(NSMakeRect(CTL_X, y + 1, 160, 22));
  addTo(box, userPw1);
  y = rowY(box, 3);
  addTo(box, makeRowLabel(@"Confirm:", y));
  userPw2 = makeSecure(NSMakeRect(CTL_X, y + 1, 160, 22));
  addTo(box, userPw2);
  y = rowY(box, 4);
  addTo(box, makeRowLabel(@"Root password:", y));
  rootPw1 = makeSecure(NSMakeRect(CTL_X, y + 1, 160, 22));
  addTo(box, rootPw1);
  y = rowY(box, 5);
  addTo(box, makeRowLabel(@"Confirm:", y));
  rootPw2 = makeSecure(NSMakeRect(CTL_X, y + 1, 160, 22));
  addTo(box, rootPw2);
  t = makeLabel(@"(administer with su)", NSMakeRect(CTL_X + 170, y + 3, 170, 18));
  addTo(box, t);

  /* --- software (right column) ----------------------------------- */
  top = WIN_H - 8;
  box = makeBox(cv, @"Software", rx, top, rw, 156);
  y = [[box contentView] frame].size.height - 20;
  addTo(box, makeLabel(@"Packages (apt-get --no-install-recommends install):",
                       NSMakeRect(4, y, rw - 20, 18)));
  sv = [[[NSScrollView alloc] initWithFrame:
          NSMakeRect(4, y - 60, rw - 20, 58)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  packagesView = [[[NSTextView alloc] initWithFrame:
                    NSMakeRect(0, 0, [sv contentSize].width,
                               [sv contentSize].height)] autorelease];
  [packagesView setHorizontallyResizable: NO];
  [packagesView setVerticallyResizable: YES];
  [packagesView setRichText: NO];
  [packagesView setAutoresizingMask: NSViewWidthSizable];
  [[packagesView textContainer] setWidthTracksTextView: YES];
  [packagesView setString: DefaultPackages];
  [packagesView setToolTip: @"linux-image-amd64, grub-efi-amd64, efibootmgr "
                            @"and a DHCP client are always installed"];
  [sv setDocumentView: packagesView];
  addTo(box, sv);
  y -= 84;
  copySkelCheck = makeCheck(@"Copy /etc/skel and /var/www from the live system",
                            NSMakeRect(4, y, rw - 20, 20), NO, nil, NULL);
  addTo(box, copySkelCheck);
  y -= 22;
  removableCheck = makeCheck(@"Also install fallback loader EFI/BOOT/BOOTX64.EFI",
                             NSMakeRect(4, y, rw - 20, 20), YES, nil, NULL);
  [removableCheck setToolTip: @"Helps firmware that loses or ignores "
                              @"NVRAM boot entries"];
  addTo(box, removableCheck);
  y -= 22;
  dryRunCheck = makeCheck(@"Dry run - only show the commands, change nothing",
                          NSMakeRect(4, y, rw - 20, 20),
                          ![AppController isRoot] || ![AppController isUEFI]
                          || ![AppController isAmd64], nil, NULL);
  addTo(box, dryRunCheck);
  top = NSMinY([box frame]) - 6;

  /* --- progress and log ------------------------------------------ */
  stepLabel = makeLabel(@"Ready.", NSMakeRect(rx + 2, top - 18, rw - 4, 18));
  [cv addSubview: stepLabel];
  progress = [[[NSProgressIndicator alloc] initWithFrame:
                NSMakeRect(rx, top - 40, rw, 18)] autorelease];
  [progress setIndeterminate: NO];
  [progress setMinValue: 0];
  [progress setMaxValue: 11];
  [progress setDoubleValue: 0];
  [cv addSubview: progress];

  sv = [[[NSScrollView alloc] initWithFrame:
          NSMakeRect(rx, 48, rw, top - 48 - 46)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  logView = [[[NSTextView alloc] initWithFrame:
               NSMakeRect(0, 0, [sv contentSize].width,
                          [sv contentSize].height)] autorelease];
  [logView setEditable: NO];
  [logView setHorizontallyResizable: NO];
  [logView setVerticallyResizable: YES];
  [logView setAutoresizingMask: NSViewWidthSizable];
  [[logView textContainer] setWidthTracksTextView: YES];
  [sv setDocumentView: logView];
  [cv addSubview: sv];

  saveLogButton = makeButton(@"Save Log...", NSMakeRect(rx, 12, 100, 28),
                             self, @selector(saveLog:));
  [cv addSubview: saveLogButton];
  rebootButton = makeButton(@"Reboot", NSMakeRect(rx + 106, 12, 90, 28),
                            self, @selector(reboot:));
  [cv addSubview: rebootButton];
  abortButton = makeButton(@"Abort", NSMakeRect(rx + rw - 214, 12, 90, 28),
                           self, @selector(abort:));
  [cv addSubview: abortButton];
  installButton = makeButton(@"Install", NSMakeRect(rx + rw - 118, 12, 118, 28),
                             self, @selector(install:));
  [installButton setKeyEquivalent: @"\r"];
  [cv addSubview: installButton];

  [inputs addObjectsFromArray: [NSArray arrayWithObjects:
    modePopup, diskPopup, refreshButton, fsPopup, espSizeField,
    rootPartPopup, espPartPopup, formatEspCheck, suitePopup, mirrorBox,
    hostField, localeBox, timezoneBox, fullNameField, userField,
    userPw1, userPw2, rootPw1, rootPw2, copySkelCheck, removableCheck,
    dryRunCheck, nil]];

  [self appendLog: @"Fill in the settings on the left and press Install.\n"
                   @"The installer partitions the disk (GPT: EFI System "
                   @"Partition + root), runs (c)debootstrap, installs the "
                   @"kernel, GNUstep and GRUB for UEFI, and creates the "
                   @"user.\n\n"
                   color: [NSColor darkGrayColor]];
}

/* ------------------------------------------------------------------ */
/* disks                                                               */

- (void) refreshDisks: (id)sender
{
  NSString *lsblk = findExecutable([NSArray arrayWithObjects:
    @"/usr/bin/lsblk", @"/bin/lsblk", @"/sbin/lsblk", nil]);
  NSTask *t;
  NSPipe *pipe = [NSPipe pipe];
  NSData *data;
  NSString *out;
  NSMutableArray *rows = [NSMutableArray array];
  NSMutableDictionary *byName = [NSMutableDictionary dictionary];
  NSMutableSet *busy = [NSMutableSet set];
  NSEnumerator *e;
  NSString *line;
  NSMutableDictionary *d;
  NSString *previous = [[[self selectedPath: diskPopup] retain] autorelease];

  if (lsblk == nil)
    {
      [self appendLog: @"lsblk not found - cannot list disks.\n"
                color: [NSColor redColor]];
      return;
    }
  t = [[NSTask new] autorelease];
  [t setLaunchPath: lsblk];
  [t setArguments: [NSArray arrayWithObjects: @"-P", @"-b", @"-p", @"-o",
    @"NAME,KNAME,PKNAME,SIZE,TYPE,MODEL,TRAN,MOUNTPOINT,FSTYPE,"
    @"PARTTYPE,LABEL,RO", nil]];
  [t setStandardOutput: pipe];
  [t setStandardError: [NSFileHandle fileHandleWithNullDevice]];
  NS_DURING
    [t launch];
  NS_HANDLER
    {
      [self appendLog: @"Running lsblk failed.\n" color: [NSColor redColor]];
      NS_VOIDRETURN;
    }
  NS_ENDHANDLER
  data = [[pipe fileHandleForReading] readDataToEndOfFile];
  [t waitUntilExit];
  out = [[[NSString alloc] initWithData: data encoding: NSUTF8StringEncoding]
          autorelease];

  e = [[out componentsSeparatedByString: @"\n"] objectEnumerator];
  while ((line = [e nextObject]) != nil)
    {
      if ([trim(line) length] == 0)
        continue;
      d = parseLsblkLine(line);
      if ([d objectForKey: @"NAME"] == nil)
        continue;
      [rows addObject: d];
      [byName setObject: d forKey: [d objectForKey: @"KNAME"]
                                   ? [d objectForKey: @"KNAME"]
                                   : [d objectForKey: @"NAME"]];
    }

  /* anything mounted, swapped on or stacked (crypt, LVM, RAID)
     makes it and all of its parents busy */
  e = [rows objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      NSString *type = [d objectForKey: @"TYPE"];
      NSString *parent;
      if ([[d objectForKey: @"MOUNTPOINT"] length] == 0
          && ([type isEqual: @"disk"] || [type isEqual: @"part"]))
        continue;
      [busy addObject: [d objectForKey: @"NAME"]];
      [busy addObject: [d objectForKey: @"KNAME"] ? [d objectForKey: @"KNAME"]
                                                  : @""];
      parent = [d objectForKey: @"PKNAME"];
      while ([parent length] > 0 && ![busy containsObject: parent])
        {
          NSDictionary *p = [byName objectForKey: parent];
          [busy addObject: parent];
          if (p == nil)
            break;
          [busy addObject: [p objectForKey: @"NAME"]];
          parent = [p objectForKey: @"PKNAME"];
        }
    }
  e = [rows objectEnumerator];
  while ((d = [e nextObject]) != nil)
    if ([busy containsObject: [d objectForKey: @"NAME"]]
        || [busy containsObject: [d objectForKey: @"KNAME"]])
      [d setObject: @"1" forKey: @"BUSY"];

  [devices release];
  devices = [rows retain];

  [diskPopup removeAllItems];
  e = [devices objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      NSString *name = [d objectForKey: @"NAME"];
      NSString *model = trim([d objectForKey: @"MODEL"]);
      NSString *tran = [d objectForKey: @"TRAN"];
      NSMutableString *title;

      if (![[d objectForKey: @"TYPE"] isEqual: @"disk"]
          || [[d objectForKey: @"RO"] isEqual: @"1"]
          || [name hasPrefix: @"/dev/zram"] || [name hasPrefix: @"/dev/loop"]
          || [name hasPrefix: @"/dev/sr"] || [name hasPrefix: @"/dev/fd"])
        continue;
      title = [NSMutableString stringWithFormat: @"%@  %@", name,
                               formatSize([d objectForKey: @"SIZE"])];
      if ([model length])
        [title appendFormat: @"  %@", model];
      if ([tran length])
        [title appendFormat: @" (%@)", tran];
      if ([d objectForKey: @"BUSY"])
        [title appendString: @"  - in use"];
      [diskPopup addItemWithTitle: title];
      [[diskPopup lastItem] setRepresentedObject: name];
    }
  if ([diskPopup numberOfItems] == 0)
    {
      [diskPopup addItemWithTitle: @"No disks found"];
      [[diskPopup lastItem] setEnabled: NO];
    }
  else
    {
      int i, pick = -1;
      for (i = 0; i < [diskPopup numberOfItems]; i++)
        {
          NSMenuItem *it = (NSMenuItem *)[diskPopup itemAtIndex: i];
          if (previous && [[it representedObject] isEqual: previous])
            pick = i;
          else if (pick < 0
                   && [[it title] rangeOfString: @"- in use"].location
                      == NSNotFound)
            pick = i;
        }
      [diskPopup selectItemAtIndex: pick < 0 ? 0 : pick];
    }
  [self diskChanged: nil];
}

- (NSDictionary *) deviceNamed: (NSString *)name
{
  NSEnumerator *e = [devices objectEnumerator];
  NSDictionary *d;
  while ((d = [e nextObject]) != nil)
    if ([[d objectForKey: @"NAME"] isEqual: name])
      return d;
  return nil;
}

- (NSString *) selectedPath: (NSPopUpButton *)p
{
  id o = [[p selectedItem] representedObject];
  return [o isKindOfClass: [NSString class]] ? o : nil;
}

- (void) diskChanged: (id)sender
{
  NSString *disk = [self selectedPath: diskPopup];
  NSDictionary *diskInfo = [self deviceNamed: disk];
  NSString *diskK = [diskInfo objectForKey: @"KNAME"];
  NSEnumerator *e = [devices objectEnumerator];
  NSDictionary *d;
  int espIndex = -1, rootIndex = -1;

  [rootPartPopup removeAllItems];
  [espPartPopup removeAllItems];
  while ((d = [e nextObject]) != nil)
    {
      NSString *parent = [d objectForKey: @"PKNAME"];
      NSString *label = [d objectForKey: @"LABEL"];
      NSString *fs = [d objectForKey: @"FSTYPE"];
      BOOL isEsp, busy;
      NSMutableString *title;

      if (disk == nil || ![[d objectForKey: @"TYPE"] isEqual: @"part"]
          || !([parent isEqual: disk] || [parent isEqual: diskK]))
        continue;
      isEsp = [[[d objectForKey: @"PARTTYPE"] lowercaseString]
                isEqual: ESPType];
      busy = [d objectForKey: @"BUSY"] != nil;
      title = [NSMutableString stringWithFormat: @"%@  %@",
                               [d objectForKey: @"NAME"],
                               formatSize([d objectForKey: @"SIZE"])];
      if ([fs length])
        [title appendFormat: @"  %@", fs];
      if ([label length])
        [title appendFormat: @" \"%@\"", label];
      if (isEsp)
        [title appendString: @"  [EFI]"];
      if (busy)
        [title appendString: @"  - in use"];

      [rootPartPopup addItemWithTitle: title];
      [[rootPartPopup lastItem] setRepresentedObject: [d objectForKey: @"NAME"]];
      [[rootPartPopup lastItem] setEnabled: !busy && !isEsp];
      if (rootIndex < 0 && !busy && !isEsp)
        rootIndex = [rootPartPopup numberOfItems] - 1;

      if (isEsp)
        {
          [espPartPopup addItemWithTitle: title];
          [[espPartPopup lastItem] setRepresentedObject:
                                     [d objectForKey: @"NAME"]];
          [[espPartPopup lastItem] setEnabled: !busy];
          if (espIndex < 0 && !busy)
            espIndex = [espPartPopup numberOfItems] - 1;
        }
    }
  if ([rootPartPopup numberOfItems] == 0 || rootIndex < 0)
    {
      [rootPartPopup addItemWithTitle:
        @"No usable partition - create one with cfdisk"];
      [[rootPartPopup lastItem] setEnabled: NO];
      rootIndex = [rootPartPopup numberOfItems] - 1;
    }
  [rootPartPopup selectItemAtIndex: rootIndex];
  if ([espPartPopup numberOfItems] == 0 || espIndex < 0)
    {
      [espPartPopup addItemWithTitle: @"No free EFI System Partition"];
      [[espPartPopup lastItem] setEnabled: NO];
      espIndex = [espPartPopup numberOfItems] - 1;
    }
  [espPartPopup selectItemAtIndex: espIndex];
  [self modeChanged: nil];
}

- (BOOL) manualMode
{
  return [modePopup indexOfSelectedItem] == 1;
}

- (void) modeChanged: (id)sender
{
  BOOL manual = [self manualMode];
  BOOL idle = (task == nil);
  NSEnumerator *e;
  NSMenuItem *it;

  [rootPartPopup setEnabled: idle && manual];
  [espPartPopup setEnabled: idle && manual];
  [formatEspCheck setEnabled: idle && manual];
  [espSizeField setEnabled: idle && !manual];

  /* busy disks may not be erased */
  e = [[diskPopup itemArray] objectEnumerator];
  while ((it = [e nextObject]) != nil)
    if ([it representedObject] != nil)
      [it setEnabled: manual
          || [[it title] rangeOfString: @"- in use"].location == NSNotFound];
  [self updateWarning];
}

- (void) updateWarning
{
  NSString *disk = [self selectedPath: diskPopup];
  NSString *root = [self selectedPath: rootPartPopup];
  NSString *esp = [self selectedPath: espPartPopup];

  if (disk == nil)
    [diskWarning setStringValue: @"No target disk selected."];
  else if (![self manualMode])
    [diskWarning setStringValue: [NSString stringWithFormat:
      @"ALL data on %@ will be erased!", disk]];
  else if (root == nil || esp == nil)
    [diskWarning setStringValue:
      @"Choose a root partition and an EFI System Partition."];
  else if ([formatEspCheck state] == NSOnState)
    [diskWarning setStringValue: [NSString stringWithFormat:
      @"%@ and %@ will be formatted!", root, esp]];
  else
    [diskWarning setStringValue: [NSString stringWithFormat:
      @"%@ will be formatted; %@ is kept.", root, esp]];
}

/* ------------------------------------------------------------------ */
/* installation                                                        */

- (BOOL) complain: (NSString *)msg
{
  NSRunAlertPanel(@"Cannot install", @"%@", @"OK", nil, nil, msg);
  return NO;
}

- (NSArray *) buildArguments: (NSString *)script
{
  NSMutableArray *a = [NSMutableArray arrayWithObject: script];
  NSString *pkgs = [[trim([packagesView string])
                      componentsSeparatedByCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]]
                     componentsJoinedByString: @" "];
  while ([pkgs rangeOfString: @"  "].location != NSNotFound)
    pkgs = [pkgs stringByReplacingOccurrencesOfString: @"  "
                                           withString: @" "];

  [a addObjectsFromArray: [NSArray arrayWithObjects:
    @"--mode", [self manualMode] ? @"manual" : @"erase",
    @"--disk", [self selectedPath: diskPopup], nil]];
  if ([self manualMode])
    {
      [a addObjectsFromArray: [NSArray arrayWithObjects:
        @"--root-part", [self selectedPath: rootPartPopup],
        @"--esp-part", [self selectedPath: espPartPopup], nil]];
      if ([formatEspCheck state] != NSOnState)
        [a addObject: @"--no-format-esp"];
    }
  else
    [a addObjectsFromArray: [NSArray arrayWithObjects:
      @"--esp-size", trim([espSizeField stringValue]), nil]];
  [a addObjectsFromArray: [NSArray arrayWithObjects:
    @"--fs", [fsPopup titleOfSelectedItem],
    @"--suite", [[suitePopup selectedItem] representedObject],
    @"--mirror", trim([mirrorBox stringValue]),
    @"--hostname", trim([hostField stringValue]),
    @"--locale", trim([localeBox stringValue]),
    @"--timezone", trim([timezoneBox stringValue]),
    @"--username", trim([userField stringValue]),
    @"--fullname", trim([fullNameField stringValue]),
    @"--packages", pkgs, nil]];
  if ([copySkelCheck state] == NSOnState)
    [a addObject: @"--copy-skel"];
  if ([removableCheck state] != NSOnState)
    [a addObject: @"--no-removable"];
  if ([dryRunCheck state] == NSOnState)
    [a addObject: @"--dry-run"];
  return a;
}

- (BOOL) validate
{
  BOOL dry = [dryRunCheck state] == NSOnState;
  NSString *lower = @"abcdefghijklmnopqrstuvwxyz";
  NSString *alnum = @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
                    @"0123456789";
  NSString *host = trim([hostField stringValue]);
  NSString *user = trim([userField stringValue]);
  NSString *mirror = trim([mirrorBox stringValue]);
  NSString *full = trim([fullNameField stringValue]);

  if (!dry && ![AppController isRoot])
    return [self complain: @"OSInstaller must run as root to install.\n"
              @"Quit and start it from a root shell (su), "
              @"or select \"Dry run\"."];
  if (!dry && (![AppController isUEFI] || ![AppController isAmd64]))
    return [self complain: @"Only UEFI amd64 machines are supported. "
              @"Boot the live system in UEFI mode."];
  if ([self selectedPath: diskPopup] == nil)
    return [self complain: @"Select a target disk."];
  if (!dry && ![self manualMode]
      && [[diskPopup titleOfSelectedItem] rangeOfString: @"- in use"].location
         != NSNotFound)
    return [self complain: @"The selected disk is in use (mounted, swap, "
              @"LVM or encrypted volumes) and cannot be erased."];
  if ([self manualMode])
    {
      if ([self selectedPath: rootPartPopup] == nil
          || [self selectedPath: espPartPopup] == nil)
        return [self complain: @"Select a root partition and an EFI System "
                  @"Partition, or use \"Erase entire disk\"."];
    }
  else if ([[espSizeField stringValue] intValue] < 100
           || ![trim([espSizeField stringValue]) isEqual:
                 [NSString stringWithFormat: @"%d",
                           [[espSizeField stringValue] intValue]]])
    return [self complain: @"The EFI partition size must be a number "
              @"of at least 100 MiB."];
  if (![mirror hasPrefix: @"http://"] && ![mirror hasPrefix: @"https://"]
      && ![mirror hasPrefix: @"ftp://"] && ![mirror hasPrefix: @"file://"])
    return [self complain: @"The mirror must be an http(s):// URL."];
  if (!matches(host, alnum, [alnum stringByAppendingString: @"-"], 63)
      || [host hasSuffix: @"-"])
    return [self complain: @"The hostname may contain letters, digits "
              @"and '-' only."];
  if (!matches(user, [lower stringByAppendingString: @"_"],
               [lower stringByAppendingString: @"0123456789_-"], 32)
      || [user isEqual: @"root"])
    return [self complain: @"The user name must start with a lower case "
              @"letter and contain only a-z, 0-9, '_' and '-'."];
  if ([full rangeOfString: @":"].location != NSNotFound)
    return [self complain: @"The full name may not contain ':'."];
  if ([[userPw1 stringValue] length] == 0)
    return [self complain: @"Enter a password for the user."];
  if (![[userPw1 stringValue] isEqual: [userPw2 stringValue]])
    return [self complain: @"The user passwords do not match."];
  if ([[rootPw1 stringValue] length] == 0)
    return [self complain: @"Enter a root password - without sudo it is "
              @"the only way to administer the new system."];
  if (![[rootPw1 stringValue] isEqual: [rootPw2 stringValue]])
    return [self complain: @"The root passwords do not match."];
  if ([[NSBundle mainBundle] pathForResource: @"osinstaller-backend"
                                      ofType: @"sh"] == nil)
    return [self complain: @"osinstaller-backend.sh is missing from the "
              @"application bundle."];
  return YES;
}

- (void) install: (id)sender
{
  NSString *script = [[NSBundle mainBundle]
                       pathForResource: @"osinstaller-backend" ofType: @"sh"];
  NSPipe *outPipe, *inPipe;
  NSFileHandle *fh;
  NSString *secrets;
  BOOL dry = [dryRunCheck state] == NSOnState;

  if (task != nil || ![self validate])
    return;

  if (!dry)
    {
      NSString *what = [self manualMode]
        ? [NSString stringWithFormat: @"The partition %@%@ will be formatted "
                    @"and everything on it destroyed.",
                    [self selectedPath: rootPartPopup],
                    [formatEspCheck state] == NSOnState
                      ? [NSString stringWithFormat: @" and the EFI partition %@",
                                  [self selectedPath: espPartPopup]]
                      : @""]
        : [NSString stringWithFormat: @"ALL partitions and data on %@ will "
                    @"be permanently destroyed.",
                    [diskPopup titleOfSelectedItem]];
      if (NSRunAlertPanel(@"Really install?", @"%@\n\nThis cannot be undone.",
                          @"Cancel", @"Erase and Install", nil, what)
          != NSAlertAlternateReturn)
        return;
    }

  [[logView textStorage] setAttributedString:
    [[[NSAttributedString alloc] initWithString: @""] autorelease]];
  [progress setDoubleValue: 0];
  succeeded = NO;
  failed = NO;
  wasDryRun = dry;
  [failure release];
  failure = nil;
  [pending setLength: 0];

  outPipe = [NSPipe pipe];
  inPipe = [NSPipe pipe];
  task = [NSTask new];
  [task setLaunchPath: @"/bin/bash"];
  [task setArguments: [self buildArguments: script]];
  [task setStandardOutput: outPipe];
  [task setStandardError: outPipe];
  [task setStandardInput: inPipe];
  taskInput = [[inPipe fileHandleForWriting] retain];
  fh = [outPipe fileHandleForReading];
  [[NSNotificationCenter defaultCenter]
    addObserver: self
       selector: @selector(taskOutput:)
           name: NSFileHandleReadCompletionNotification
         object: fh];

  NS_DURING
    [task launch];
  NS_HANDLER
    {
      [[NSNotificationCenter defaultCenter] removeObserver: self];
      [self appendLog: [NSString stringWithFormat: @"Cannot start the "
                          @"installer: %@\n", [localException reason]]
                color: [NSColor redColor]];
      [task release];
      task = nil;
      [taskInput release];
      taskInput = nil;
      NS_VOIDRETURN;
    }
  NS_ENDHANDLER

  /* the passwords never appear on a command line */
  secrets = [NSString stringWithFormat: @"%@\n%@\n",
                      [rootPw1 stringValue], [userPw1 stringValue]];
  NS_DURING
    [taskInput writeData: [secrets dataUsingEncoding: NSUTF8StringEncoding]];
  NS_HANDLER
  NS_ENDHANDLER

  [fh readInBackgroundAndNotify];
  [stepLabel setStringValue: dry ? @"Dry run started..."
                                 : @"Installation started..."];
  [self setRunning: YES];
}

- (void) abort: (id)sender
{
  if (task == nil || ![task isRunning])
    return;
  if (NSRunAlertPanel(@"Abort installation?",
                      @"The target disk will be left incomplete and "
                      @"unbootable.", @"Continue", @"Abort", nil)
      != NSAlertAlternateReturn)
    return;
  [stepLabel setStringValue: @"Aborting..."];
  NS_DURING
    [taskInput writeData: [@"ABORT\n" dataUsingEncoding:
                                         NSUTF8StringEncoding]];
  NS_HANDLER
    [task terminate];
  NS_ENDHANDLER
}

- (void) handleLine: (NSString *)line into: (NSMutableAttributedString *)buf
{
  static NSColor *blue = nil, *orange = nil, *green = nil;
  NSColor *color = [NSColor blackColor];
  NSString *text = line;
  NSDictionary *attrs;
  NSAttributedString *as;

  if (blue == nil)
    {
      blue = [[NSColor colorWithCalibratedRed: 0.1 green: 0.2 blue: 0.65
                                        alpha: 1] retain];
      orange = [[NSColor colorWithCalibratedRed: 0.75 green: 0.4 blue: 0
                                          alpha: 1] retain];
      green = [[NSColor colorWithCalibratedRed: 0 green: 0.45 blue: 0
                                         alpha: 1] retain];
    }

  if ([line hasPrefix: @"@@STEP "])
    {
      NSArray *f = [[line substringFromIndex: 7]
                     componentsSeparatedByString: @" "];
      if ([f count] >= 3)
        {
          int n = [[f objectAtIndex: 0] intValue];
          int total = [[f objectAtIndex: 1] intValue];
          NSString *title = [[f subarrayWithRange:
                                  NSMakeRange(2, [f count] - 2)]
                              componentsJoinedByString: @" "];
          [progress setMaxValue: total];
          [progress setDoubleValue: n - 1];
          [stepLabel setStringValue: [NSString stringWithFormat:
            @"%@Step %d of %d: %@", wasDryRun ? @"[dry run] " : @"",
            n, total, title]];
          text = [NSString stringWithFormat: @"\n==> %@", title];
          color = green;
        }
    }
  else if ([line hasPrefix: @"@@WARN "])
    {
      text = [@"Warning: " stringByAppendingString:
                [line substringFromIndex: 7]];
      color = orange;
    }
  else if ([line hasPrefix: @"@@FAIL "])
    {
      failed = YES;
      [failure release];
      failure = [[line substringFromIndex: 7] retain];
      text = [@"ERROR: " stringByAppendingString: failure];
      color = [NSColor redColor];
    }
  else if ([line isEqual: @"@@DONE"])
    {
      succeeded = YES;
      [progress setDoubleValue: [progress maxValue]];
      text = @"\nDone.";
      color = green;
    }
  else if ([line hasPrefix: @"+ "])
    color = blue;
  else if ([line hasPrefix: @"E: "] || [line hasPrefix: @"W: "])
    color = orange;

  attrs = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    color, NSForegroundColorAttributeName, nil];
  as = [[NSAttributedString alloc]
         initWithString: [text stringByAppendingString: @"\n"]
             attributes: attrs];
  [buf appendAttributedString: as];
  [as release];
}

- (void) taskOutput: (NSNotification *)n
{
  NSData *data = [[n userInfo] objectForKey: NSFileHandleNotificationDataItem];
  NSMutableAttributedString *buf;
  const char *bytes;
  NSUInteger len, start = 0, i;

  if ([data length] == 0)
    {
      [[NSNotificationCenter defaultCenter]
        removeObserver: self
                  name: NSFileHandleReadCompletionNotification
                object: [n object]];
      if ([pending length] > 0)
        {
          [pending appendBytes: "\n" length: 1];
          data = [NSData data];
        }
      else
        {
          [self finishTask];
          return;
        }
    }

  [pending appendData: data];
  bytes = [pending bytes];
  len = [pending length];
  buf = [[[NSMutableAttributedString alloc] init] autorelease];
  for (i = 0; i < len; i++)
    if (bytes[i] == '\n' || bytes[i] == '\r')
      {
        NSData *ld = [NSData dataWithBytes: bytes + start
                                    length: i - start];
        NSString *line = [[[NSString alloc]
                            initWithData: ld encoding: NSUTF8StringEncoding]
                           autorelease];
        if (line == nil)
          line = [[[NSString alloc] initWithData: ld
                                        encoding: NSISOLatin1StringEncoding]
                   autorelease];
        /* collapse progress output that uses bare carriage returns */
        if (!(bytes[i] == '\r' && i + 1 < len && bytes[i + 1] != '\n'))
          {
            if ([line length] > 0 || bytes[i] == '\n')
              [self handleLine: line into: buf];
          }
        if (bytes[i] == '\r' && i + 1 < len && bytes[i + 1] == '\n')
          i++;
        start = i + 1;
      }
  [pending replaceBytesInRange: NSMakeRange(0, start)
                     withBytes: NULL length: 0];
  if ([buf length] > 0)
    {
      [[logView textStorage] appendAttributedString: buf];
      [logView scrollRangeToVisible:
                 NSMakeRange([[logView string] length], 0)];
    }

  if ([data length] == 0)
    [self finishTask];
  else
    [[n object] readInBackgroundAndNotify];
}

- (void) finishTask
{
  int status;

  [task waitUntilExit];
  status = [task terminationStatus];
  [task release];
  task = nil;
  NS_DURING
    [taskInput closeFile];
  NS_HANDLER
  NS_ENDHANDLER
  [taskInput release];
  taskInput = nil;
  [self setRunning: NO];

  if (status == 0 && succeeded && !failed)
    {
      if (wasDryRun)
        {
          [stepLabel setStringValue: @"Dry run finished - nothing was changed."];
        }
      else
        {
          [stepLabel setStringValue: @"Installation complete."];
          [rebootButton setEnabled: YES];
          NSRunAlertPanel(@"Installation complete",
                          @"Debian with GNUstep has been installed. Remove "
                          @"the live medium and reboot. Log in as %@ and "
                          @"type startx to start Window Maker.",
                          @"OK", nil, nil, trim([userField stringValue]));
        }
    }
  else
    {
      NSString *msg = failure ? failure
        : [NSString stringWithFormat: @"The installer exited with status %d.",
                    status];
      [stepLabel setStringValue: [@"Failed: " stringByAppendingString: msg]];
      NSRunAlertPanel(@"Installation failed", @"%@\n\nSee the log for "
                      @"details.", @"OK", nil, nil, msg);
    }
}

- (void) setRunning: (BOOL)running
{
  NSEnumerator *e = [inputs objectEnumerator];
  NSControl *c;
  while ((c = [e nextObject]) != nil)
    [c setEnabled: !running];
  [packagesView setEditable: !running];
  [installButton setEnabled: !running];
  [abortButton setEnabled: running];
  [rebootButton setEnabled: NO];
  if (!running)
    [self modeChanged: nil];
}

- (void) appendLog: (NSString *)text color: (NSColor *)color
{
  NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    color, NSForegroundColorAttributeName, nil];
  NSAttributedString *as = [[NSAttributedString alloc]
                             initWithString: text attributes: attrs];
  [[logView textStorage] appendAttributedString: as];
  [as release];
  [logView scrollRangeToVisible: NSMakeRange([[logView string] length], 0)];
}

/* ------------------------------------------------------------------ */

- (void) reboot: (id)sender
{
  NSString *cmd = findExecutable([NSArray arrayWithObjects:
    @"/sbin/reboot", @"/usr/sbin/reboot", @"/bin/systemctl", nil]);
  if (cmd == nil || ![AppController isRoot])
    return;
  if (NSRunAlertPanel(@"Reboot", @"Remove the live medium, then reboot now?",
                      @"Reboot", @"Cancel", nil) != NSAlertDefaultReturn)
    return;
  NS_DURING
    [NSTask launchedTaskWithLaunchPath: cmd
                             arguments: [cmd hasSuffix: @"systemctl"]
                                         ? [NSArray arrayWithObject: @"reboot"]
                                         : [NSArray array]];
  NS_HANDLER
    NSRunAlertPanel(@"Reboot", @"Could not run %@.", @"OK", nil, nil, cmd);
  NS_ENDHANDLER
}

- (void) saveLog: (id)sender
{
  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setTitle: @"Save Installation Log"];
  if ([panel runModalForDirectory: NSHomeDirectory()
                             file: @"osinstaller.log"] == NSOKButton)
    {
      if (![[logView string] writeToFile: [panel filename] atomically: YES])
        NSRunAlertPanel(@"Save Log", @"Could not write %@.", @"OK", nil, nil,
                        [panel filename]);
    }
}

- (void) showInfo: (id)sender
{
  [NSApp orderFrontStandardInfoPanel: sender];
}

@end
