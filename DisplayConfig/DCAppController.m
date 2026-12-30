#import "DCAppController.h"
#import "DCBackend.h"
#import "DCOutput.h"
#import "DCTask.h"
#import "DCIcon.h"
#include <math.h>
#include <unistd.h>

#define CONFIRM_SECONDS 15

/* ---------- small UI builders ---------- */

static NSTextField *label(NSView *v, NSRect r, NSString *s)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [t setStringValue: s ? s : @""];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: 12]];
  [v addSubview: t];
  return t;
}

static NSTextField *rlabel(NSView *v, NSRect r, NSString *s)
{
  NSTextField *t = label(v, r, s);
  [t setAlignment: NSRightTextAlignment];
  return t;
}

static NSTextField *small(NSView *v, NSRect r, NSString *s)
{
  NSTextField *t = label(v, r, s);
  [t setFont: [NSFont systemFontOfSize: 10]];
  [t setTextColor: [NSColor darkGrayColor]];
  return t;
}

static NSTextField *field(NSView *v, NSRect r, id target, SEL a)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [t setTarget: target];
  [t setAction: a];
  [v addSubview: t];
  return t;
}

static NSPopUpButton *popup(NSView *v, NSRect r, id target, SEL a)
{
  NSPopUpButton *p = [[[NSPopUpButton alloc] initWithFrame: r pullsDown: NO] autorelease];
  [p setTarget: target];
  [p setAction: a];
  [v addSubview: p];
  return p;
}

static NSButton *button(NSView *v, NSRect r, NSString *title, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: a];
  [v addSubview: b];
  return b;
}

static NSButton *check(NSView *v, NSRect r, NSString *title, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: title];
  [b setTarget: target];
  [b setAction: a];
  [v addSubview: b];
  return b;
}

static NSSlider *slider(NSView *v, NSRect r, double min, double max, id target, SEL a)
{
  NSSlider *s = [[[NSSlider alloc] initWithFrame: r] autorelease];
  [s setMinValue: min];
  [s setMaxValue: max];
  [s setContinuous: YES];
  [s setTarget: target];
  [s setAction: a];
  [v addSubview: s];
  return s;
}

static NSBox *box(NSView *v, NSRect r, NSString *title)
{
  NSBox *b = [[[NSBox alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setBorderType: NSGrooveBorder];
  [v addSubview: b];
  return b;
}

/* rows inside an NSBox (content view not flipped): y from top */
static NSRect row(NSView *c, double top, double x, double w, double h)
{
  return NSMakeRect(x, [c frame].size.height - top - h, w, h);
}

static NSMenuItem *mitem(NSMenu *m, NSString *t, SEL a, NSString *key, id target)
{
  NSMenuItem *i = (NSMenuItem *)[m addItemWithTitle: t action: a keyEquivalent: key ? key : @""];
  if (target)
    [i setTarget: target];
  return i;
}

@interface DCAppController (Private)
- (void) buildMenu;
- (void) buildWindow;
- (void) setPending: (NSArray *)p;
- (void) updateButtons;
- (void) refreshColour;
- (void) rebuildProfilesMenu;
- (void) probeHardware;
- (void) showConfirm;
- (void) closeIdentify: (id)x;
- (void) customMode: (DCOutput *)o;
- (void) alert: (NSString *)title text: (NSString *)msg;
@end

@implementation DCAppController

- (id) init
{
  if ((self = [super init]))
    {
      hardware = [NSMutableDictionary new];
      modeCache = [NSMutableDictionary new];
      identifyWindows = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  [backend release];
  [current release];
  [pending release];
  [confirmSnapshot release];
  [hardware release];
  [queryError release];
  [identifyWindows release];
  [super dealloc];
}

/* ================= launch ================= */

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenu];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSString *kind = [d stringForKey: @"DCBackend"];
  NSString *prof = [d stringForKey: @"DCApplyProfile"];

  if ([d stringForKey: @"DCWriteIcon"])
    _exit(DCWriteIcon([d stringForKey: @"DCWriteIcon"]) ? 0 : 1);
  if ([[NSBundle mainBundle] pathForResource: @"DisplayConfig" ofType: @"tiff"] == nil)
    [NSApp setApplicationIconImage: DCIconImage(48)];
  ASSIGN(backend, [DCBackend backendForKind: kind ? kind : @"auto"]);

  if (prof)
    {
      /* DisplayConfig -DCApplyProfile NAME: apply and quit (for autostart) */
      int rc;
      quiet = YES;
      [self reload: nil];
      rc = [self loadProfileNamed: prof] && [self applyOutputs: pending confirm: NO] ? 0 : 1;
      if (rc)
        fprintf(stderr, "DisplayConfig: cannot apply profile %s%s%s\n", [prof UTF8String],
                queryError ? ": " : "", queryError ? [queryError UTF8String] : "");
      [[DCColor sharedColor] reapplyAllForBackend: [backend kind] outputs: current];
      /* let the worker finish */
      [NSThread sleepForTimeInterval: 1.5];
      [d synchronize];
      _exit(rc);
    }

  [self buildWindow];
  [self reload: nil];
  [[DCColor sharedColor] reapplyAllForBackend: [backend kind] outputs: current];
  [window makeKeyAndOrderFront: nil];
#ifdef DC_SELFTEST
  if ([d boolForKey: @"DCSelfTest"])
    {
      extern void DCRunSelfTest(DCAppController *);
      [self performSelector: @selector(runSelfTest:) withObject: nil afterDelay: 0.5];
    }
#endif
}

#ifdef DC_SELFTEST
- (void) runSelfTest: (id)x
{
  extern void DCRunSelfTest(DCAppController *);
  DCRunSelfTest(self);
}
#endif

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (id)s
{
  return YES;
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (id)s
{
  [[NSUserDefaults standardUserDefaults] synchronize];
  return NSTerminateNow;
}

/* ================= menu ================= */

- (void) buildMenu
{
  NSMenu *main = [[NSMenu alloc] initWithTitle: @"DisplayConfig"];
  NSMenu *info = [[[NSMenu alloc] initWithTitle: @"Info"] autorelease];
  NSMenu *disp = [[[NSMenu alloc] initWithTitle: @"Display"] autorelease];
  NSMenu *exp = [[[NSMenu alloc] initWithTitle: @"Export"] autorelease];
  NSMenu *win = [[[NSMenu alloc] initWithTitle: @"Windows"] autorelease];
  NSMenu *serv = [[[NSMenu alloc] initWithTitle: @"Services"] autorelease];
  NSMenuItem *i;

  mitem(info, @"Info Panel...", @selector(orderFrontStandardInfoPanel:), nil, nil);
  mitem(info, @"Help...", @selector(showHelp:), @"?", self);
  [main setSubmenu: info forItem: mitem(main, @"Info", NULL, nil, nil)];

  mitem(disp, @"Apply", @selector(apply:), @"s", self);
  mitem(disp, @"Revert", @selector(revert:), @"z", self);
  mitem(disp, @"Reload", @selector(reload:), @"r", self);
  mitem(disp, @"Identify", @selector(identify:), @"i", self);
  mitem(disp, @"Arrange Left to Right", @selector(arrangeRow:), nil, self);
  mitem(disp, @"Mirror All", @selector(mirrorAll:), nil, self);
  mitem(disp, @"Preferred Modes", @selector(preferredModes:), nil, self);
  backendMenu = [[[NSMenu alloc] initWithTitle: @"Backend"] autorelease];
  i = mitem(backendMenu, @"Automatic", @selector(chooseBackend:), nil, self);
  [i setRepresentedObject: @"auto"];
  i = mitem(backendMenu, @"Wayland (wlr-randr)", @selector(chooseBackend:), nil, self);
  [i setRepresentedObject: @"wayland"];
  i = mitem(backendMenu, @"X11 (xrandr)", @selector(chooseBackend:), nil, self);
  [i setRepresentedObject: @"x11"];
  [disp setSubmenu: backendMenu forItem: mitem(disp, @"Backend", NULL, nil, nil)];
  [main setSubmenu: disp forItem: mitem(main, @"Display", NULL, nil, nil)];

  profilesMenu = [[[NSMenu alloc] initWithTitle: @"Profiles"] autorelease];
  [main setSubmenu: profilesMenu forItem: mitem(main, @"Profiles", NULL, nil, nil)];
  [self rebuildProfilesMenu];

  mitem(exp, @"Commands and Config...", @selector(showExport:), @"e", self);
  [main setSubmenu: exp forItem: mitem(main, @"Export", NULL, nil, nil)];

  mitem(win, @"Arrange In Front", @selector(arrangeInFront:), nil, nil);
  mitem(win, @"Miniaturize Window", @selector(performMiniaturize:), @"m", nil);
  mitem(win, @"Close Window", @selector(performClose:), @"w", nil);
  [main setSubmenu: win forItem: mitem(main, @"Windows", NULL, nil, nil)];
  [NSApp setWindowsMenu: win];
  [main setSubmenu: serv forItem: mitem(main, @"Services", NULL, nil, nil)];
  [NSApp setServicesMenu: serv];
  mitem(main, @"Hide", @selector(hide:), @"h", nil);
  mitem(main, @"Quit", @selector(terminate:), @"q", nil);
  [NSApp setMainMenu: main];
  [main release];
}

- (BOOL) validateMenuItem: (id <NSMenuItem>)item
{
  SEL a = [item action];
  if (a == @selector(chooseBackend:))
    {
      NSString *want = [[NSUserDefaults standardUserDefaults] stringForKey: @"DCBackend"];
      if (want == nil) want = @"auto";
      [item setState: [[item representedObject] isEqual: want] ? NSOnState : NSOffState];
      return YES;
    }
  if (a == @selector(apply:) || a == @selector(revert:))
    return [applyButton isEnabled];
  if (a == @selector(mirrorAll:))
    return [backend supportsMirror] && [pending count] > 1;
  return YES;
}

/* ================= window ================= */

- (void) buildWindow
{
  NSRect fr = NSMakeRect(120, 120, 840, 680);
  NSView *cv;
  NSBox *b;
  NSView *c;
  double t, lx = 8, lw = 84, cx = 98;
  int i;

  window = [[NSWindow alloc] initWithContentRect: fr
                                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                         backing: NSBackingStoreBuffered defer: NO];
  [window setTitle: @"DisplayConfig"];
  [window setFrameAutosaveName: @"DCMainWindow"];
  [window setReleasedWhenClosed: NO];
  cv = [window contentView];

  statusLabel = label(cv, NSMakeRect(12, 654, 816, 18), @"");
  [statusLabel setFont: [NSFont systemFontOfSize: 11]];

  layout = [[[DCLayoutView alloc] initWithFrame: NSMakeRect(12, 358, 816, 292)] autorelease];
  [layout setDelegate: self];
  [cv addSubview: layout];

  /* ---- Display box ---- */
  b = box(cv, NSMakeRect(8, 48, 412, 304), @"Display");
  c = [b contentView];
  t = 4;
  rlabel(c, row(c, t + 3, lx, lw, 18), @"Display:");
  outputPopup = popup(c, row(c, t, cx, 290, 24), self, @selector(chooseOutput:));
  t += 28;
  enabledCheck = check(c, row(c, t, cx, 110, 20), @"On", self, @selector(toggleEnabled:));
  primaryCheck = check(c, row(c, t, cx + 120, 150, 20), @"Primary display",
                       self, @selector(togglePrimary:));
  t += 26;
  rlabel(c, row(c, t + 3, lx, lw, 18), @"Resolution:");
  modePopup = popup(c, row(c, t, cx, 200, 24), self, @selector(chooseMode:));
  t += 28;
  rlabel(c, row(c, t + 3, lx, lw, 18), @"Refresh:");
  ratePopup = popup(c, row(c, t, cx, 120, 24), self, @selector(chooseRate:));
  vrrCheck = check(c, row(c, t + 2, cx + 130, 160, 20), @"Adaptive sync",
                   self, @selector(toggleVRR:));
  t += 28;
  rlabel(c, row(c, t + 3, lx, lw, 18), @"Rotation:");
  rotationPopup = popup(c, row(c, t, cx, 150, 24), self, @selector(chooseRotation:));
  [rotationPopup addItemsWithTitles: [NSArray arrayWithObjects:
    @"Normal", @"Left (90°)", @"Upside down", @"Right (270°)", nil]];
  for (i = 0; i < 4; i++)
    [[rotationPopup itemAtIndex: i] setTag: i * 90];
  flipPopup = popup(c, row(c, t, cx + 158, 132, 24), self, @selector(chooseFlip:));
  t += 28;
  scaleLabel = rlabel(c, row(c, t + 3, lx, lw, 18), @"Scale:");
  scaleBox = [[[NSComboBox alloc] initWithFrame: row(c, t, cx, 100, 24)] autorelease];
  [scaleBox addItemsWithObjectValues: [NSArray arrayWithObjects:
    @"1", @"1.25", @"1.333333", @"1.5", @"1.6", @"1.75", @"2", @"2.5", @"3", nil]];
  [scaleBox setTarget: self];
  [scaleBox setAction: @selector(changeScale:)];
  [scaleBox setDelegate: (id)self];
  [c addSubview: scaleBox];
  t += 28;
  rlabel(c, row(c, t + 3, lx, lw, 18), @"Position:");
  posX = field(c, row(c, t, cx, 70, 22), self, @selector(changePosition:));
  label(c, row(c, t + 2, cx + 74, 12, 18), @",");
  posY = field(c, row(c, t, cx + 86, 70, 22), self, @selector(changePosition:));
  t += 28;
  mirrorLabel = rlabel(c, row(c, t + 3, lx, lw, 18), @"Mirror of:");
  mirrorPopup = popup(c, row(c, t, cx, 200, 24), self, @selector(chooseMirror:));
  t += 30;
  infoLabel = small(c, row(c, t, lx, 390, 28), @"");

  /* ---- Colour box ---- */
  b = box(cv, NSMakeRect(424, 48, 412, 304), @"Brightness & Colour");
  c = [b contentView];
  t = 2;
  label(c, row(c, t, lx, 80, 18), @"Monitor");
  hwSource = small(c, row(c, t + 2, 80, 310, 16), @"");
  t += 22;
  rlabel(c, row(c, t + 2, lx, lw, 18), @"Brightness:");
  hwBright = slider(c, row(c, t, cx, 236, 20), 0, 100, self, @selector(changeHWBrightness:));
  hwBrightVal = small(c, row(c, t + 3, cx + 242, 50, 16), @"");
  t += 24;
  rlabel(c, row(c, t + 2, lx, lw, 18), @"Contrast:");
  hwContrast = slider(c, row(c, t, cx, 236, 20), 0, 100, self, @selector(changeHWContrast:));
  hwContrastVal = small(c, row(c, t + 3, cx + 242, 50, 16), @"");
  t += 24;
  hwHint = small(c, row(c, t, lx, 390, 28), @"");
  t += 34;
  label(c, row(c, t, lx, 80, 18), @"Software");
  swMethod = small(c, row(c, t + 2, 80, 310, 16), @"");
  t += 22;
  rlabel(c, row(c, t + 2, lx, lw, 18), @"Brightness:");
  swBright = slider(c, row(c, t, cx, 236, 20), 0.2, 1.0, self, @selector(changeSoft:));
  swBrightVal = small(c, row(c, t + 3, cx + 242, 50, 16), @"");
  t += 24;
  rlabel(c, row(c, t + 2, lx, lw, 18), @"Contrast:");
  swContrast = slider(c, row(c, t, cx, 236, 20), 0.5, 1.5, self, @selector(changeSoft:));
  swContrastVal = small(c, row(c, t + 3, cx + 242, 50, 16), @"");
  t += 24;
  rlabel(c, row(c, t + 2, lx, lw, 18), @"Gamma:");
  swGamma = slider(c, row(c, t, cx, 236, 20), 0.5, 2.5, self, @selector(changeSoft:));
  swGammaVal = small(c, row(c, t + 3, cx + 242, 50, 16), @"");
  t += 24;
  rlabel(c, row(c, t + 2, lx, lw, 18), @"Warmth:");
  swTemp = slider(c, row(c, t, cx, 236, 20), -6500, -1900, self, @selector(changeSoft:));
  swTempVal = small(c, row(c, t + 3, cx + 242, 50, 16), @"");
  t += 26;
  swReset = button(c, row(c, t, cx + 156, 80, 24), @"Reset", self, @selector(resetSoft:));

  /* ---- buttons ---- */
  identifyButton = button(cv, NSMakeRect(12, 12, 90, 28), @"Identify", self,
                          @selector(identify:));
  reloadButton = button(cv, NSMakeRect(108, 12, 90, 28), @"Reload", self,
                        @selector(reload:));
  revertButton = button(cv, NSMakeRect(640, 12, 90, 28), @"Revert", self,
                        @selector(revert:));
  applyButton = button(cv, NSMakeRect(738, 12, 90, 28), @"Apply", self,
                       @selector(apply:));
  [applyButton setKeyEquivalent: @"\r"];
  [window setInitialFirstResponder: layout];
}

/* ================= data ================= */

- (DCOutput *) selectedOutput
{
  return [layout selected];
}

- (void) setPending: (NSArray *)p
{
  DCOutput *cur = [self selectedOutput];
  NSString *sel = [cur ? cur->name : nil retain];
  DCOutput *s;
  ASSIGN(pending, p);
  [layout setOutputs: pending];
  [layout setUseScale: [backend usesScale]];
  s = sel ? DCFindOutput(pending, sel) : nil;
  if (s == nil)
    {
      NSEnumerator *e = [pending objectEnumerator];
      DCOutput *o;
      while ((o = [e nextObject]) != nil)
        if (o->enabled && (s == nil || o->primary || ([o isInternal] && !s->primary)))
          s = o;
      if (s == nil && [pending count])
        s = [pending objectAtIndex: 0];
    }
  [layout setSelected: s];
  [sel release];
  [self refreshInspector];
}

/* some compositors list no modes for a disabled output: reuse the ones
 * seen while it was on */
- (NSArray *) fillModes: (NSArray *)outs
{
  NSEnumerator *e = [outs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    {
      if ([o->modes count])
        [modeCache setObject: DCDeepCopy(o->modes) forKey: o->name];
      else if ([modeCache objectForKey: o->name])
        {
          NSArray *old = DCDeepCopy([modeCache objectForKey: o->name]);
          NSEnumerator *f = [old objectEnumerator];
          DCMode *m;
          while ((m = [f nextObject]) != nil)
            {
              m->remembered = YES;
              m->current = NO;
            }
          [o->modes addObjectsFromArray: old];
          if (o->mode == nil)
            ASSIGN(o->mode, [o preferredMode]);
        }
    }
  return outs;
}

- (void) reload: (id)sender
{
  NSString *err = nil;
  NSArray *outs = [self fillModes: [backend queryOutputs: &err]];
  ASSIGN(queryError, err);
  [statusLabel setStringValue: [backend title]];
  if (outs == nil)
    {
      ASSIGN(current, [NSArray array]);
      [self setPending: [NSArray array]];
      [layout setMessage: [NSString stringWithFormat: @"%@\n\n%@", err ? err : @"",
        [backend isKindOfClass: [DCWlrBackend class]]
        ? @"Your compositor needs the wlr-output-management protocol (sway, Hyprland, "
          @"river, wayfire, labwc, niri, ...). Try Display ▸ Backend ▸ X11."
        : @"Is DISPLAY set? Try Display ▸ Backend ▸ Wayland."]];
      [self updateButtons];
      return;
    }
  [layout setMessage: nil];
  ASSIGN(current, outs);
  [self setPending: DCDeepCopy(outs)];
  [self probeHardware];
}

- (void) setBackendKind: (NSString *)kind
{
  [[NSUserDefaults standardUserDefaults] setObject: kind forKey: @"DCBackend"];
  ASSIGN(backend, [DCBackend backendForKind: kind]);
  [hardware removeAllObjects];
  [self reload: nil];
}

- (void) chooseBackend: (id)sender
{
  [self setBackendKind: [sender representedObject]];
}

- (BOOL) dirty
{
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *o;
  if ([pending count] != [current count])
    return YES;
  while ((o = [e nextObject]) != nil)
    if ([o differsFrom: DCFindOutput(current, o->name)])
      return YES;
  return NO;
}

- (void) updateButtons
{
  BOOL d = [self dirty] && confirmPanel == nil;
  [applyButton setEnabled: d];
  [revertButton setEnabled: d];
  [window setDocumentEdited: d];
}

/* ================= inspector ================= */

- (void) refreshInspector
{
  DCOutput *o = [self selectedOutput], *p;
  NSEnumerator *e;
  BOOL on = o && o->enabled, wl = [backend usesScale];
  NSArray *sizes;
  NSUInteger i;

  if (window == nil)          /* command-line mode */
    return;
  [outputPopup removeAllItems];
  e = [pending objectEnumerator];
  while ((p = [e nextObject]) != nil)
    {
      [outputPopup addItemWithTitle: [p displayName]];
      [[outputPopup lastItem] setRepresentedObject: p->name];
    }
  if (o)
    [outputPopup selectItemAtIndex: [pending indexOfObjectIdenticalTo: o]];
  [outputPopup setEnabled: [pending count] > 0];

  [enabledCheck setEnabled: o != nil];
  [enabledCheck setState: on ? NSOnState : NSOffState];
  [primaryCheck setHidden: ![backend supportsPrimary]];
  [primaryCheck setEnabled: on];
  [primaryCheck setState: on && o->primary ? NSOnState : NSOffState];

  [modePopup removeAllItems];
  sizes = o ? [o sizes] : nil;
  for (i = 0; i < [sizes count]; i++)
    {
      DCMode *m = [sizes objectAtIndex: i];
      NSString *t = [m sizeString];
      {
        NSEnumerator *f = [[o modesWithSize: m] objectEnumerator];
        DCMode *n;
        while ((n = [f nextObject]) != nil)
          if (n->preferred)
            t = [t stringByAppendingString: @"  (native)"];
      }
      [modePopup addItemWithTitle: t];
      [[modePopup lastItem] setRepresentedObject: m];
      if ([m sameSizeAs: o->mode])
        [modePopup selectItem: [modePopup lastItem]];
    }
  if (o && [sizes count] == 0 && o->mode == nil)
    [modePopup addItemWithTitle: @"Automatic"];
  if (o && o->mode && ![sizes count])
    {
      [modePopup addItemWithTitle: [o->mode sizeString]];
      [[modePopup lastItem] setRepresentedObject: o->mode];
    }
  if (o && [backend usesScale])
    {
      /* wlroots compositors accept any mode (virtual/headless outputs,
       * or monitors that can do more than their EDID says) */
      [modePopup addItemWithTitle: @"Custom..."];
      [[modePopup lastItem] setTag: 1];
      if (o->mode && ![o->modes containsObject: o->mode] && [sizes count])
        {
          [modePopup insertItemWithTitle: [NSString stringWithFormat: @"%@  (custom)",
                                             [o->mode sizeString]]
                                 atIndex: [modePopup numberOfItems] - 1];
          [[modePopup itemAtIndex: [modePopup numberOfItems] - 2]
            setRepresentedObject: o->mode];
          [modePopup selectItemAtIndex: [modePopup numberOfItems] - 2];
        }
    }
  [modePopup setEnabled: on];

  [ratePopup removeAllItems];
  if (o && o->mode)
    {
      NSArray *rates = [o modesWithSize: o->mode];
      for (i = 0; i < [rates count]; i++)
        {
          DCMode *m = [rates objectAtIndex: i];
          NSString *t = [m refreshString];
          while ([ratePopup itemWithTitle: t])
            t = [t stringByAppendingString: @" "];
          [ratePopup addItemWithTitle: t];
          [[ratePopup lastItem] setRepresentedObject: m];
          if ([m isEqualToMode: o->mode])
            [ratePopup selectItem: [ratePopup lastItem]];
        }
    }
  [ratePopup setEnabled: on && [ratePopup numberOfItems] > 1];

  [vrrCheck setHidden: !(o && o->hasAdaptiveSync)];
  [vrrCheck setEnabled: on];
  [vrrCheck setState: on && o->adaptiveSync ? NSOnState : NSOffState];

  [rotationPopup selectItemWithTag: o ? o->rotation : 0];
  [rotationPopup setEnabled: on];
  [flipPopup removeAllItems];
  [flipPopup addItemWithTitle: @"No flip"];
  [flipPopup addItemWithTitle: @"Flip horizontal"];
  if ([backend supportsFlipY])
    {
      [flipPopup addItemWithTitle: @"Flip vertical"];
      [flipPopup addItemWithTitle: @"Flip both"];
    }
  if (o)
    [flipPopup selectItemAtIndex: (o->flipX ? 1 : 0) + (o->flipY ? 2 : 0)];
  [flipPopup setEnabled: on];

  [scaleLabel setHidden: !wl];
  [scaleBox setHidden: !wl];
  [scaleBox setEnabled: on];
  [scaleBox setStringValue: o ? [NSString stringWithFormat: @"%g", o->scale] : @""];

  [posX setIntValue: o ? o->x : 0];
  [posY setIntValue: o ? o->y : 0];
  [posX setEnabled: on && o && o->mirrorOf == nil];
  [posY setEnabled: on && o && o->mirrorOf == nil];

  [mirrorLabel setHidden: ![backend supportsMirror]];
  [mirrorPopup setHidden: ![backend supportsMirror]];
  [mirrorPopup removeAllItems];
  [mirrorPopup addItemWithTitle: @"None (extend)"];
  e = [pending objectEnumerator];
  while ((p = [e nextObject]) != nil)
    if (p != o && p->enabled && p->mirrorOf == nil)
      {
        [mirrorPopup addItemWithTitle: p->name];
        if (o && [o->mirrorOf isEqualToString: p->name])
          [mirrorPopup selectItem: [mirrorPopup lastItem]];
      }
  [mirrorPopup setEnabled: on];

  if (o)
    {
      NSMutableString *s = [NSMutableString string];
      NSSize ps = [o pixelSize];
      if (o->mmWidth > 0 && o->mmHeight > 0)
        {
          double diag = sqrt(o->mmWidth * o->mmWidth + o->mmHeight * o->mmHeight) / 25.4;
          double w = (o->rotation == 90 || o->rotation == 270) ? o->mmHeight : o->mmWidth;
          [s appendFormat: @"%d × %d mm, %.1f\"", o->mmWidth, o->mmHeight, diag];
          if (on)
            [s appendFormat: @", %.0f dpi", ps.width / (w / 25.4)];
        }
      if (wl && on && fabs(o->scale - 1) > 0.001)
        {
          NSSize ls = [o logicalSizeWithScale: YES];
          [s appendFormat: @"%@desktop %.0f × %.0f", [s length] ? @"\n" : @"",
             ls.width, ls.height];
        }
      if ([o->serial length])
        [s appendFormat: @"%@serial %@", [s length] ? (wl && on && fabs(o->scale - 1) > 0.001
                                                          ? @", " : @"\n") : @"", o->serial];
      [infoLabel setStringValue: s];
    }
  else
    [infoLabel setStringValue: @""];
  [self refreshColour];
  [self updateButtons];
  [layout setNeedsDisplay: YES];
}

- (void) changed
{
  [self refreshInspector];
}

- (void) chooseOutput: (id)sender
{
  DCOutput *o = DCFindOutput(pending, [[sender selectedItem] representedObject]);
  [layout setSelected: o];
  [self refreshInspector];
}

- (void) toggleEnabled: (id)sender
{
  DCOutput *o = [self selectedOutput];
  if (!o)
    return;
  o->enabled = [sender state] == NSOnState;
  if (o->enabled)
    {
      if (o->mode == nil)
        ASSIGN(o->mode, [o preferredMode]);
      DCPlaceRightmost(pending, o, [backend usesScale]);
    }
  else
    {
      NSEnumerator *e = [pending objectEnumerator];
      DCOutput *p;
      while ((p = [e nextObject]) != nil)
        if ([p->mirrorOf isEqualToString: o->name])
          DESTROY(p->mirrorOf);
      o->primary = NO;
    }
  DCNormalizePositions(pending, [backend usesScale]);
  [self changed];
}

- (void) togglePrimary: (id)sender
{
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *p, *o = [self selectedOutput];
  while ((p = [e nextObject]) != nil)
    p->primary = NO;
  if (o)
    o->primary = [sender state] == NSOnState;
  [self changed];
}

/* keep neighbours in place when a monitor changes size: anything that
 * started at or beyond o's old right/bottom edge moves with it */
- (void) resized: (DCOutput *)o from: (NSSize)old
{
  NSSize now = [o logicalSizeWithScale: [backend usesScale]];
  double dx = now.width - old.width, dy = now.height - old.height;
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *p;
  while ((p = [e nextObject]) != nil)
    {
      if (p == o || !p->enabled)
        continue;
      if ([p->mirrorOf isEqualToString: o->name])
        continue;
      if (p->x >= o->x + old.width - 1)
        p->x += (int)dx;
      if (p->y >= o->y + old.height - 1)
        p->y += (int)dy;
    }
  DCNormalizePositions(pending, [backend usesScale]);
}

- (void) setMode: (DCMode *)m for: (DCOutput *)o
{
  NSSize old = [o logicalSizeWithScale: [backend usesScale]];
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *p;
  ASSIGN(o->mode, m);
  [self resized: o from: old];
  /* X11 mirrors need the same size */
  while ((p = [e nextObject]) != nil)
    if ([p->mirrorOf isEqualToString: o->name])
      {
        NSArray *same = [p modesWithSize: m];
        if ([same count])
          ASSIGN(p->mode, [same objectAtIndex: 0]);
      }
}

- (void) chooseMode: (id)sender
{
  DCOutput *o = [self selectedOutput];
  DCMode *size = [[sender selectedItem] representedObject];
  NSArray *rates;
  DCMode *m = nil;
  NSEnumerator *e;
  DCMode *n;
  if (o && [[sender selectedItem] tag] == 1)
    {
      [self customMode: o];
      return;
    }
  if (!o || !size)
    return;
  if (![o->modes containsObject: size] && [[o modesWithSize: size] count] == 0)
    {
      [self setMode: size for: o];
      [self changed];
      return;
    }
  rates = [o modesWithSize: size];
  /* keep the refresh rate if possible, else the preferred, else the fastest */
  e = [rates objectEnumerator];
  while ((n = [e nextObject]) != nil)
    if (o->mode && fabs(n->refresh - o->mode->refresh) < 0.5)
      m = n;
  if (m == nil)
    {
      e = [rates objectEnumerator];
      while ((n = [e nextObject]) != nil)
        if (n->preferred)
          m = n;
    }
  if (m == nil && [rates count])
    m = [rates objectAtIndex: 0];
  [self setMode: m for: o];
  [self changed];
}

static NSString *askText(NSString *title, NSString *prompt, NSString *def);

- (void) customMode: (DCOutput *)o
{
  NSString *cur = o->mode ? [NSString stringWithFormat: @"%dx%d@%g", o->mode->width,
                               o->mode->height, o->mode->refresh] : @"1920x1080@60";
  NSString *t = askText(@"Custom Mode", @"Width x height [@ refresh Hz]:", cur);
  int w = 0, h = 0;
  double r = 0;
  if (t && sscanf([t UTF8String], "%dx%d@%lf", &w, &h, &r) >= 2 && w >= 320 && h >= 200
      && w <= 16384 && h <= 16384)
    {
      DCMode *m = [DCMode width: w height: h refresh: r];
      NSEnumerator *e = [o->modes objectEnumerator];
      DCMode *n;
      while ((n = [e nextObject]) != nil)
        if ([n sameSizeAs: m] && (r <= 0 || fabs(n->refresh - r) < 0.5))
          m = n;
      [self setMode: m for: o];
    }
  else if (t)
    [self alert: @"Custom Mode" text: @"Please enter a mode like 2560x1440@60."];
  [self changed];
}

- (void) chooseRate: (id)sender
{
  DCOutput *o = [self selectedOutput];
  DCMode *m = [[sender selectedItem] representedObject];
  if (o && m)
    ASSIGN(o->mode, m);
  [self changed];
}

- (void) toggleVRR: (id)sender
{
  DCOutput *o = [self selectedOutput];
  if (o)
    o->adaptiveSync = [sender state] == NSOnState;
  [self changed];
}

- (void) chooseRotation: (id)sender
{
  DCOutput *o = [self selectedOutput];
  NSSize old;
  if (!o)
    return;
  old = [o logicalSizeWithScale: [backend usesScale]];
  o->rotation = [[sender selectedItem] tag];
  [self resized: o from: old];
  [self changed];
}

- (void) chooseFlip: (id)sender
{
  DCOutput *o = [self selectedOutput];
  NSInteger i = [sender indexOfSelectedItem];
  if (!o)
    return;
  o->flipX = (i & 1) != 0;
  o->flipY = (i & 2) != 0;
  [self changed];
}

- (void) changeScale: (id)sender
{
  DCOutput *o = [self selectedOutput];
  double s = [[sender stringValue] doubleValue];
  NSSize old;
  if (!o)
    return;
  if (s < 0.25 || s > 8)
    {
      NSBeep();
      [self refreshInspector];
      return;
    }
  old = [o logicalSizeWithScale: YES];
  o->scale = s;
  [self resized: o from: old];
  [self changed];
}

- (void) comboBoxSelectionDidChange: (NSNotification *)n
{
  NSComboBox *cb = [n object];
  NSInteger i = [cb indexOfSelectedItem];
  if (i >= 0)
    {
      [cb setStringValue: [cb itemObjectValueAtIndex: i]];
      [self changeScale: cb];
    }
}

- (void) changePosition: (id)sender
{
  DCOutput *o = [self selectedOutput];
  if (!o)
    return;
  o->x = [posX intValue];
  o->y = [posY intValue];
  DCNormalizePositions(pending, [backend usesScale]);
  [self changed];
}

- (void) chooseMirror: (id)sender
{
  DCOutput *o = [self selectedOutput], *src;
  if (!o)
    return;
  if ([sender indexOfSelectedItem] <= 0)
    {
      DESTROY(o->mirrorOf);
      DCPlaceRightmost(pending, o, NO);
    }
  else
    {
      NSArray *same;
      src = DCFindOutput(pending, [sender titleOfSelectedItem]);
      if (!src)
        return;
      ASSIGN(o->mirrorOf, src->name);
      o->x = src->x;
      o->y = src->y;
      o->primary = NO;
      same = [o modesWithSize: src->mode];
      if ([same count])
        ASSIGN(o->mode, [same objectAtIndex: 0]);
    }
  DCNormalizePositions(pending, NO);
  [self changed];
}

/* ---- layout view delegate ---- */

- (void) layoutView: (DCLayoutView *)v didSelect: (DCOutput *)o
{
  [self refreshInspector];
}

- (void) layoutViewDidMove: (DCLayoutView *)v
{
  [self refreshInspector];
}

- (void) layoutView: (DCLayoutView *)v enable: (DCOutput *)o
{
  [layout setSelected: o];
  [enabledCheck setState: NSOnState];
  [self toggleEnabled: enabledCheck];
}

/* ---- arrange commands ---- */

- (void) arrangeRow: (id)sender
{
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *o;
  int x = 0;
  while ((o = [e nextObject]) != nil)
    if (o->enabled && o->mirrorOf == nil)
      {
        o->x = x;
        o->y = 0;
        x += (int)[o logicalSizeWithScale: [backend usesScale]].width;
      }
  [self changed];
}

- (void) mirrorAll: (id)sender
{
  DCOutput *src = [self selectedOutput], *o;
  NSEnumerator *e;
  if (![backend supportsMirror] || src == nil || !src->enabled)
    return;
  DESTROY(src->mirrorOf);
  e = [pending objectEnumerator];
  while ((o = [e nextObject]) != nil)
    if (o != src && o->connected)
      {
        NSArray *same = [o modesWithSize: src->mode];
        if ([same count] == 0)
          continue;
        o->enabled = YES;
        ASSIGN(o->mode, [same objectAtIndex: 0]);
        ASSIGN(o->mirrorOf, src->name);
        o->x = src->x;
        o->y = src->y;
        o->primary = NO;
      }
  [self changed];
}

- (void) preferredModes: (id)sender
{
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    if (o->enabled && [o preferredMode])
      {
        NSSize old = [o logicalSizeWithScale: [backend usesScale]];
        ASSIGN(o->mode, [o preferredMode]);
        [self resized: o from: old];
      }
  [self changed];
}

/* ================= apply / confirm ================= */

- (void) alert: (NSString *)title text: (NSString *)msg
{
  if (quiet || noAlerts)
    {
      NSLog(@"%@: %@", title, msg);
      return;
    }
  NSRunAlertPanel(title, @"%@", @"OK", nil, nil, msg);
}

- (BOOL) applyOutputs: (NSArray *)outs confirm: (BOOL)confirm
{
  NSString *err = nil;
  NSArray *before = [[current retain] autorelease];
  DCNormalizePositions(outs, [backend usesScale]);
  if (![backend applyOutputs: outs error: &err])
    {
      [self alert: @"Cannot apply" text: err];
      [self reload: nil];
      return NO;
    }
  /* compositors may adjust things; read back */
  [NSThread sleepForTimeInterval: 0.3];
  {
    NSArray *now = [self fillModes: [backend queryOutputs: NULL]];
    if (now)
      ASSIGN(current, now);
  }
  [self setPending: DCDeepCopy(current)];
  [[DCColor sharedColor] reapplyAllForBackend: [backend kind] outputs: current];
  if (confirm && !quiet)
    {
      ASSIGN(confirmSnapshot, before);
      [self showConfirm];
    }
  return YES;
}

- (void) apply: (id)sender
{
  if (![self dirty] || confirmPanel)
    return;
  {
    NSString *v = [backend validateOutputs: pending];
    if (v)
      {
        [self alert: @"Cannot apply" text: v];
        return;
      }
  }
  [self applyOutputs: pending confirm: YES];
}

- (void) revert: (id)sender
{
  [self setPending: DCDeepCopy(current)];
}

- (void) showConfirm
{
  NSView *cv;
  NSRect sf = [[NSScreen mainScreen] frame];
  confirmPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 380, 120)
                                            styleMask: NSTitledWindowMask
                                              backing: NSBackingStoreBuffered defer: NO];
  [confirmPanel setTitle: @"Keep Display Settings?"];
  [confirmPanel setLevel: NSModalPanelWindowLevel];
  [confirmPanel setReleasedWhenClosed: NO];
  cv = [confirmPanel contentView];
  label(cv, NSMakeRect(16, 80, 350, 20), @"Do you want to keep these display settings?");
  confirmLabel = label(cv, NSMakeRect(16, 56, 350, 20), @"");
  button(cv, NSMakeRect(170, 12, 96, 28), @"Revert", self, @selector(revertConfiguration:));
  [button(cv, NSMakeRect(272, 12, 96, 28), @"Keep", self, @selector(keepConfiguration:))
    setKeyEquivalent: @"\r"];
  /* centre on the (new) main screen */
  {
    NSRect f = [confirmPanel frame];
    f.origin.x = NSMidX(sf) - f.size.width / 2;
    f.origin.y = NSMidY(sf) - f.size.height / 2;
    [confirmPanel setFrame: f display: NO];
  }
  confirmLeft = CONFIRM_SECONDS;
  [confirmLabel setStringValue: [NSString stringWithFormat:
                                   @"Reverting in %d seconds.", confirmLeft]];
  [confirmPanel makeKeyAndOrderFront: nil];
  confirmTimer = [[NSTimer scheduledTimerWithTimeInterval: 1.0 target: self
                    selector: @selector(confirmTick:) userInfo: nil repeats: YES] retain];
  [self updateButtons];
}

- (void) closeConfirm
{
  [confirmTimer invalidate];
  DESTROY(confirmTimer);
  [confirmPanel orderOut: nil];
  DESTROY(confirmPanel);
  [self updateButtons];
}

- (void) confirmTick: (NSTimer *)t
{
  if (--confirmLeft <= 0)
    {
      [self revertConfiguration: nil];
      return;
    }
  [confirmLabel setStringValue: [NSString stringWithFormat:
                                   @"Reverting in %d second%@.", confirmLeft,
                                   confirmLeft == 1 ? @"" : @"s"]];
}

- (void) keepConfiguration: (id)sender
{
  DESTROY(confirmSnapshot);
  [self closeConfirm];
}

- (void) revertConfiguration: (id)sender
{
  NSArray *snap = [[confirmSnapshot retain] autorelease];
  NSString *err = nil;
  [self closeConfirm];
  DESTROY(confirmSnapshot);
  if (snap && ![backend applyOutputs: snap error: &err])
    [self alert: @"Cannot revert" text: err];
  [NSThread sleepForTimeInterval: 0.3];
  [self reload: nil];
  [[DCColor sharedColor] reapplyAllForBackend: [backend kind] outputs: current];
}

/* ================= identify ================= */

- (void) identify: (id)sender
{
  NSEnumerator *e = [current objectEnumerator];
  DCOutput *o;
  NSRect root = NSZeroRect;
  NSArray *screens = [NSScreen screens];
  NSUInteger i;
  for (i = 0; i < [screens count]; i++)
    root = NSUnionRect(root, [[screens objectAtIndex: i] frame]);
  [self closeIdentify: nil];
  while ((o = [e nextObject]) != nil)
    {
      NSSize s;
      NSRect r;
      NSWindow *w;
      NSTextField *t;
      if (!o->enabled || o->mirrorOf)
        continue;
      s = [o logicalSizeWithScale: [backend usesScale]];
      r = NSMakeRect(o->x + s.width / 2 - 160,
                     root.size.height - (o->y + s.height / 2) - 60, 320, 120);
      w = [[NSWindow alloc] initWithContentRect: r styleMask: NSBorderlessWindowMask
                                        backing: NSBackingStoreBuffered defer: NO];
      [w setLevel: NSStatusWindowLevel];
      [w setBackgroundColor: [NSColor colorWithCalibratedRed: 1 green: 0.85
                                                       blue: 0.3 alpha: 1]];
      t = label([w contentView], NSMakeRect(0, 30, 320, 60), o->name);
      [t setFont: [NSFont boldSystemFontOfSize: 40]];
      [t setAlignment: NSCenterTextAlignment];
      t = label([w contentView], NSMakeRect(0, 8, 320, 20), [o displayName]);
      [t setAlignment: NSCenterTextAlignment];
      [w orderFront: nil];
      [identifyWindows addObject: w];
      [w release];
    }
  [layout setFlash: [self selectedOutput] ? [self selectedOutput]->name : nil];
  [self performSelector: @selector(closeIdentify:) withObject: nil afterDelay: 3.0];
}

- (void) closeIdentify: (id)x
{
  NSEnumerator *e = [identifyWindows objectEnumerator];
  NSWindow *w;
  [NSObject cancelPreviousPerformRequestsWithTarget: self
                                           selector: @selector(closeIdentify:) object: nil];
  while ((w = [e nextObject]) != nil)
    [w orderOut: nil];
  [identifyWindows removeAllObjects];
  [layout setFlash: nil];
}

/* ================= brightness & colour ================= */

- (void) probeHardware
{
  [hwSource setStringValue: @"Detecting…"];
  [[DCColor sharedColor] probeOutputs: current target: self
                               action: @selector(hardwareProbed:)];
}

- (void) hardwareProbed: (NSDictionary *)d
{
  [hardware setDictionary: d];
  [self refreshColour];
}

static void setVal(NSTextField *f, NSString *fmt, double v)
{
  [f setStringValue: [NSString stringWithFormat: fmt, v]];
}

- (void) refreshColour
{
  DCOutput *o = [self selectedOutput];
  DCHardware *hw = o ? [hardware objectForKey: o->name] : nil;
  BOOL on = o && o->enabled;
  DCColor *col = [DCColor sharedColor];
  NSString *kind = [backend kind];
  BOOL full = [col softSupportsContrastAndGammaForBackend: kind];
  DCSoftColor sc;

  if (hw == nil)
    {
      if (![[hwSource stringValue] isEqualToString: @"Detecting…"] || o == nil)
        [hwSource setStringValue: @""];
      [hwBright setEnabled: NO];
      [hwContrast setEnabled: NO];
      [hwBrightVal setStringValue: @""];
      [hwContrastVal setStringValue: @""];
      [hwHint setStringValue: @""];
    }
  else
    {
      BOOL ddcMissing = hw->kind == DCHWNone && ![DCColor haveDDCUtil] && ![o isInternal];
      [hwSource setStringValue: hw->monitor
        ? [NSString stringWithFormat: @"%@ (%@)", [hw sourceDescription], hw->monitor]
        : [hw sourceDescription]];
      [hwBright setEnabled: on && hw->kind != DCHWNone && hw->maxBrightness > 0];
      [hwBright setMaxValue: hw->maxBrightness > 0 ? hw->maxBrightness : 100];
      [hwBright setIntValue: hw->brightness];
      [hwBrightVal setStringValue: hw->maxBrightness > 0
        ? [NSString stringWithFormat: @"%d%%", (int)floor(100.0 * hw->brightness
                                                            / hw->maxBrightness + 0.5)]
        : @""];
      [hwContrast setEnabled: on && hw->kind == DCHWDDC && hw->maxContrast > 0];
      [hwContrast setMaxValue: hw->maxContrast > 0 ? hw->maxContrast : 100];
      [hwContrast setIntValue: hw->contrast];
      [hwContrastVal setStringValue: hw->maxContrast > 0
        ? [NSString stringWithFormat: @"%d", hw->contrast] : @""];
      if (hw->error)
        [hwHint setStringValue: hw->error];
      else if (ddcMissing)
        [hwHint setStringValue: [NSString stringWithFormat:
          @"External monitors need DDC/CI: %@", [DCColor ddcInstallHint]]];
      else if (hw->kind == DCHWNone)
        [hwHint setStringValue: @"This monitor does not answer DDC/CI (check its OSD menu)."];
      else if (hw->kind == DCHWBacklight)
        [hwHint setStringValue: @"Laptop panels have no contrast control."];
      else
        [hwHint setStringValue: @""];
    }

  sc = o ? [col softColorFor: o->name] : DCSoftColorNeutral();
  [swMethod setStringValue: [col softMethodDescriptionForBackend: kind]];
  [swBright setDoubleValue: sc.brightness];
  [swContrast setDoubleValue: sc.contrast];
  [swGamma setDoubleValue: sc.gamma];
  [swTemp setDoubleValue: -sc.kelvin];
  [swBright setEnabled: on];
  [swContrast setEnabled: on && full];
  [swGamma setEnabled: on && full];
  [swTemp setEnabled: on];
  [swReset setEnabled: on && !DCSoftColorIsNeutral(sc)];
  setVal(swBrightVal, @"%.0f%%", sc.brightness * 100);
  setVal(swContrastVal, @"%.2f", sc.contrast);
  setVal(swGammaVal, @"%.2f", sc.gamma);
  [swTempVal setStringValue: sc.kelvin >= 6500 ? @"off"
             : [NSString stringWithFormat: @"%d K", sc.kelvin]];
}

- (void) hardwareDone: (DCHardware *)hw
{
  DCOutput *o = [self selectedOutput];
  if (hw->error && o && [o->name isEqualToString: hw->output])
    [hwHint setStringValue: hw->error];
}

- (void) changeHWBrightness: (id)sender
{
  DCOutput *o = [self selectedOutput];
  DCHardware *hw = o ? [hardware objectForKey: o->name] : nil;
  if (!hw)
    return;
  hw->brightness = [sender intValue];
  [hwBrightVal setStringValue: [NSString stringWithFormat: @"%d%%",
    (int)floor(100.0 * hw->brightness / (hw->maxBrightness ? hw->maxBrightness : 1) + 0.5)]];
  [[DCColor sharedColor] setHardware: hw brightness: [sender intValue]
                              target: self action: @selector(hardwareDone:)];
}

- (void) changeHWContrast: (id)sender
{
  DCOutput *o = [self selectedOutput];
  DCHardware *hw = o ? [hardware objectForKey: o->name] : nil;
  if (!hw)
    return;
  hw->contrast = [sender intValue];
  [hwContrastVal setStringValue: [NSString stringWithFormat: @"%d", hw->contrast]];
  [[DCColor sharedColor] setHardware: hw contrast: [sender intValue]
                              target: self action: @selector(hardwareDone:)];
}

- (void) softDone: (NSDictionary *)r
{
  NSString *m = [r objectForKey: @"message"];
  DCOutput *o = [self selectedOutput];
  if (o && [o->name isEqualToString: [r objectForKey: @"output"]])
    {
      if ([m length])
        [swMethod setStringValue: [@"Error: " stringByAppendingString: m]];
      else
        [swMethod setStringValue: [[DCColor sharedColor]
                                    softMethodDescriptionForBackend: [backend kind]]];
    }
}

- (void) changeSoft: (id)sender
{
  DCOutput *o = [self selectedOutput];
  DCSoftColor c;
  if (!o)
    return;
  c.brightness = floor([swBright doubleValue] * 100 + 0.5) / 100;
  c.contrast = floor([swContrast doubleValue] * 100 + 0.5) / 100;
  c.gamma = floor([swGamma doubleValue] * 100 + 0.5) / 100;
  c.kelvin = (int)(floor(-[swTemp doubleValue] / 100 + 0.5) * 100);
  if (c.kelvin > 6400)
    c.kelvin = 6500;
  if (fabs(c.contrast - 1) < 0.02) c.contrast = 1;
  if (fabs(c.gamma - 1) < 0.02) c.gamma = 1;
  if (c.brightness > 0.99) c.brightness = 1;
  [[DCColor sharedColor] setSoftColor: c for: o->name backend: [backend kind]
                               target: self action: @selector(softDone:)];
  setVal(swBrightVal, @"%.0f%%", c.brightness * 100);
  setVal(swContrastVal, @"%.2f", c.contrast);
  setVal(swGammaVal, @"%.2f", c.gamma);
  [swTempVal setStringValue: c.kelvin >= 6500 ? @"off"
             : [NSString stringWithFormat: @"%d K", c.kelvin]];
  [swReset setEnabled: !DCSoftColorIsNeutral(c)];
}

- (void) resetSoft: (id)sender
{
  DCOutput *o = [self selectedOutput];
  if (!o)
    return;
  [[DCColor sharedColor] setSoftColor: DCSoftColorNeutral() for: o->name
                              backend: [backend kind] target: self
                               action: @selector(softDone:)];
  [self refreshColour];
}

/* ================= profiles ================= */

- (NSDictionary *) profiles
{
  NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey: @"DCProfiles"];
  return d ? d : [NSDictionary dictionary];
}

- (void) rebuildProfilesMenu
{
  NSArray *names = [[[self profiles] allKeys] sortedArrayUsingSelector:
                      @selector(caseInsensitiveCompare:)];
  NSUInteger i;
  while ([profilesMenu numberOfItems])
    [profilesMenu removeItemAtIndex: 0];
  mitem(profilesMenu, @"Save Profile...", @selector(saveProfile:), nil, self);
  mitem(profilesMenu, @"Delete Profile...", @selector(deleteProfile:), nil, self);
  if ([names count])
    [profilesMenu addItem: [NSMenuItem separatorItem]];
  for (i = 0; i < [names count]; i++)
    {
      NSMenuItem *it = mitem(profilesMenu, [names objectAtIndex: i],
                             @selector(chooseProfile:), nil, self);
      [it setRepresentedObject: [names objectAtIndex: i]];
    }
}

- (void) saveProfileNamed: (NSString *)name
{
  NSMutableDictionary *all = [[[self profiles] mutableCopy] autorelease];
  NSMutableArray *outs = [NSMutableArray array];
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    [outs addObject: [o settingsDictionary]];
  [all setObject: [NSDictionary dictionaryWithObjectsAndKeys:
                     [backend kind], @"backend", outs, @"outputs", nil]
          forKey: name];
  [[NSUserDefaults standardUserDefaults] setObject: all forKey: @"DCProfiles"];
  [[NSUserDefaults standardUserDefaults] synchronize];
  [self rebuildProfilesMenu];
}

- (BOOL) loadProfileNamed: (NSString *)name
{
  NSDictionary *p = [[self profiles] objectForKey: name];
  NSArray *work;
  NSEnumerator *e;
  NSDictionary *d;
  int matched = 0;
  if (p == nil)
    return NO;
  work = DCDeepCopy(current);
  e = [[p objectForKey: @"outputs"] objectEnumerator];
  while ((d = [e nextObject]) != nil)
    {
      DCOutput *o = DCFindOutput(work, [d objectForKey: @"name"]);
      if (o)
        {
          [o applySettingsDictionary: d];
          matched++;
        }
    }
  if (matched == 0)
    return NO;
  [self setPending: work];
  return YES;
}

static NSString *askText(NSString *title, NSString *prompt, NSString *def);
static NSString *askName(NSString *title, NSString *def)
{
  return askText(title, @"Profile name:", def);
}

static NSString *askText(NSString *title, NSString *prompt, NSString *def)
{
  NSPanel *p = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 340, 110)
                                          styleMask: NSTitledWindowMask
                                            backing: NSBackingStoreBuffered defer: NO];
  NSView *cv = [p contentView];
  NSTextField *f;
  NSButton *ok;
  NSString *r = nil;
  [p setTitle: title];
  label(cv, NSMakeRect(14, 76, 300, 20), prompt);
  f = field(cv, NSMakeRect(14, 50, 312, 22), nil, NULL);
  [f setStringValue: def ? def : @""];
  button(cv, NSMakeRect(148, 10, 86, 28), @"Cancel", NSApp, @selector(abortModal));
  ok = button(cv, NSMakeRect(240, 10, 86, 28), @"OK", NSApp, @selector(stopModal));
  [ok setKeyEquivalent: @"\r"];
  [p center];
  [p makeFirstResponder: f];
  if ([NSApp runModalForWindow: p] == NSRunStoppedResponse)
    r = [[[f stringValue] stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceCharacterSet]] retain];
  [p orderOut: nil];
  [p release];
  return [r length] ? [r autorelease] : nil;
}

- (void) saveProfile: (id)sender
{
  NSString *n = askName(@"Save Profile", nil);
  if (n)
    [self saveProfileNamed: n];
}

- (void) deleteProfile: (id)sender
{
  NSString *n = askName(@"Delete Profile", nil);
  NSMutableDictionary *all;
  if (!n)
    return;
  all = [[[self profiles] mutableCopy] autorelease];
  if ([all objectForKey: n] == nil)
    {
      [self alert: @"Delete Profile" text: [NSString stringWithFormat:
                                              @"There is no profile \"%@\".", n]];
      return;
    }
  [all removeObjectForKey: n];
  [[NSUserDefaults standardUserDefaults] setObject: all forKey: @"DCProfiles"];
  [self rebuildProfilesMenu];
}

- (void) chooseProfile: (id)sender
{
  NSString *n = [sender representedObject];
  if (![self loadProfileNamed: n])
    {
      [self alert: @"Profile" text: [NSString stringWithFormat:
        @"None of the displays in \"%@\" are connected.", n]];
      return;
    }
  if ([self dirty])
    [self apply: nil];
}

/* ================= export ================= */

- (NSString *) softColorLines: (NSString *)prefix
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *o;
  NSMutableArray *args = [NSMutableArray array];
  DCColor *col = [DCColor sharedColor];
  while ((o = [e nextObject]) != nil)
    {
      DCSoftColor c = [col softColorFor: o->name];
      double g[3];
      if (!o->enabled || DCSoftColorIsNeutral(c))
        continue;
      DCKelvinToGains(c.kelvin, g);
      [args addObject: [NSString stringWithFormat: @"%@=%.3f,%.3f,%.3f,%.3f,%.3f,%.3f",
                          o->name, c.brightness, c.contrast, c.gamma, g[0], g[1], g[2]]];
    }
  if ([args count] && [col helperPath])
    [s appendFormat: @"%@%@\n", prefix, DCCommandLine([col helperPath], args)];
  return s;
}

- (NSString *) exportText: (NSString *)format
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [pending objectEnumerator];
  DCOutput *o;
  if ([format isEqualToString: @"kanshi"])
    {
      [s appendString: @"# ~/.config/kanshi/config\nprofile displayconfig {\n"];
      while ((o = [e nextObject]) != nil)
        {
          DCMode *m = o->mode;
          if (!o->enabled)
            {
              [s appendFormat: @"\toutput %@ disable\n", o->name];
              continue;
            }
          [s appendFormat: @"\toutput %@ enable", o->name];
          if (m && m->refresh > 0)
            [s appendFormat: @" mode %dx%d@%.3fHz", m->width, m->height, m->refresh];
          else if (m)
            [s appendFormat: @" mode %dx%d", m->width, m->height];
          [s appendFormat: @" position %d,%d scale %g transform %@", o->x, o->y,
             o->scale, [o wlTransform]];
          if (o->hasAdaptiveSync)
            [s appendFormat: @" adaptive_sync %@", o->adaptiveSync ? @"on" : @"off"];
          [s appendString: @"\n"];
        }
      {
        NSString *g = [self softColorLines: @"\texec "];
        [s appendString: g];
      }
      [s appendString: @"}\n"];
    }
  else if ([format isEqualToString: @"hyprland"])
    {
      [s appendString: @"# ~/.config/hypr/hyprland.conf\n"];
      while ((o = [e nextObject]) != nil)
        {
          DCMode *m = o->mode;
          int tr = o->rotation / 90 + (o->flipX ? 4 : 0);
          if (!o->enabled)
            {
              [s appendFormat: @"monitor = %@, disable\n", o->name];
              continue;
            }
          if (m && m->refresh > 0)
            [s appendFormat: @"monitor = %@, %dx%d@%.2f, %dx%d, %g", o->name,
               m->width, m->height, m->refresh, o->x, o->y, o->scale];
          else if (m)
            [s appendFormat: @"monitor = %@, %dx%d, %dx%d, %g", o->name,
               m->width, m->height, o->x, o->y, o->scale];
          else
            [s appendFormat: @"monitor = %@, preferred, %dx%d, %g", o->name,
               o->x, o->y, o->scale];
          if (tr)
            [s appendFormat: @", transform, %d", tr];
          if (o->hasAdaptiveSync && o->adaptiveSync)
            [s appendString: @", vrr, 1"];
          [s appendString: @"\n"];
        }
      [s appendString: [self softColorLines: @"exec-once = "]];
    }
  else
    {
      NSString *prog = [backend programName];
      [s appendFormat: @"#!/bin/sh\n# %@ – written by DisplayConfig\n", [backend title]];
      [s appendFormat: @"%@\n", [DCCommandLine(prog, [backend argumentsForOutputs: pending])
                                  stringByReplacingOccurrencesOfString: @" --output "
                                                            withString: @" \\\n  --output "]];
      [s appendString: [self softColorLines: @""]];
    }
  return s;
}

- (void) exportFormatChanged: (id)sender
{
  NSString *f = [[exportFormat selectedItem] representedObject];
  [exportText setString: [self exportText: f]];
}

- (void) showExport: (id)sender
{
  if (exportWindow == nil)
    {
      NSView *cv;
      NSScrollView *sv;
      exportWindow = [[NSWindow alloc] initWithContentRect: NSMakeRect(200, 200, 640, 360)
                        styleMask: NSTitledWindowMask | NSClosableWindowMask
                                 | NSResizableWindowMask
                        backing: NSBackingStoreBuffered defer: NO];
      [exportWindow setTitle: @"Export"];
      [exportWindow setReleasedWhenClosed: NO];
      cv = [exportWindow contentView];
      label(cv, NSMakeRect(12, 326, 60, 20), @"Format:");
      exportFormat = popup(cv, NSMakeRect(74, 322, 260, 24), self,
                           @selector(exportFormatChanged:));
      [exportFormat setAutoresizingMask: NSViewMinYMargin];
      [exportFormat addItemWithTitle: @"Shell script"];
      [[exportFormat lastItem] setRepresentedObject: @"shell"];
      sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(12, 48, 616, 266)] autorelease];
      [sv setHasVerticalScroller: YES];
      [sv setHasHorizontalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      exportText = [[[NSTextView alloc] initWithFrame:
                       NSMakeRect(0, 0, 600, 266)] autorelease];
      [exportText setFont: [NSFont userFixedPitchFontOfSize: 11]];
      [exportText setHorizontallyResizable: YES];
      [[exportText textContainer] setWidthTracksTextView: NO];
      [[exportText textContainer] setContainerSize: NSMakeSize(1e6, 1e6)];
      [sv setDocumentView: exportText];
      [cv addSubview: sv];
      [button(cv, NSMakeRect(536, 10, 92, 28), @"Save...", self, @selector(saveExport:))
        setAutoresizingMask: NSViewMinXMargin];
    }
  while ([exportFormat numberOfItems] > 1)
    [exportFormat removeItemAtIndex: 1];
  if ([backend usesScale])
    {
      [exportFormat addItemWithTitle: @"kanshi config"];
      [[exportFormat lastItem] setRepresentedObject: @"kanshi"];
      [exportFormat addItemWithTitle: @"Hyprland monitor lines"];
      [[exportFormat lastItem] setRepresentedObject: @"hyprland"];
      if ([[DCWlrBackend compositorName] isEqualToString: @"Hyprland"])
        [exportFormat selectItemAtIndex: 2];
    }
  [self exportFormatChanged: nil];
  [exportWindow makeKeyAndOrderFront: nil];
}

- (void) saveExport: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *f = [[exportFormat selectedItem] representedObject];
  NSString *def = [f isEqualToString: @"shell"] ? @"displays.sh"
    : [f isEqualToString: @"kanshi"] ? @"kanshi-config" : @"monitors.conf";
  if ([sp runModalForDirectory: NSHomeDirectory() file: def] == NSOKButton)
    {
      NSString *p = [sp filename];
      if (![[exportText string] writeToFile: p atomically: YES])
        [self alert: @"Export" text: @"Cannot write the file."];
      else if ([f isEqualToString: @"shell"])
        [[NSFileManager defaultManager] changeFileAttributes:
          [NSDictionary dictionaryWithObject: [NSNumber numberWithInt: 0755]
                                      forKey: NSFilePosixPermissions] atPath: p];
    }
}

- (void) showHelp: (id)sender
{
  [self alert: @"DisplayConfig" text:
    @"Drag the monitors to arrange them; edges snap together. Pick a monitor "
    @"to change its resolution, refresh rate, rotation and scale, then press "
    @"Apply. You have 15 seconds to keep the new settings, otherwise they are "
    @"reverted.\n\n"
    @"Monitor brightness/contrast change the monitor itself (DDC/CI via "
    @"ddcutil, or the laptop backlight). Software settings change the picture "
    @"and are kept until you reset them.\n\n"
    @"Settings applied here last until you log out (or the compositor reloads "
    @"its config). To make them permanent, save a profile and run\n"
    @"  DisplayConfig -DCApplyProfile NAME\nat login, or use Export."];
}
@end
