/* DCSelfTest - scripted test.  Build with  make selftest=yes  and run
 * from the source directory (fixtures in tests/):
 *   ./DisplayConfig.app/DisplayConfig -DCSelfTest YES
 * Live tests use whatever the backend finds: run it against a headless
 * sway (see README, "Testing") -- never against your real desktop.
 */
#import <AppKit/AppKit.h>
#import "DCAppController.h"
#import "DCBackend.h"
#import "DCOutput.h"
#import "DCColor.h"
#import "DCTask.h"
#import "DCLayoutView.h"
#include "DCXGamma.h"
#include <math.h>
#include <unistd.h>

static int failures = 0, passes = 0;

static void check(BOOL ok, NSString *name)
{
  if (ok) passes++; else failures++;
  NSLog(@"SELFTEST %@ %@", ok ? @"ok  " : @"FAIL", name);
}

static NSString *fixture(NSString *n)
{
  NSString *p = [[[NSFileManager defaultManager] currentDirectoryPath]
                  stringByAppendingPathComponent: [@"tests" stringByAppendingPathComponent: n]];
  NSString *s = [NSString stringWithContentsOfFile: p];
  return s ? s : @"";
}

static void spin(NSTimeInterval t)
{
  [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: t]];
}

static NSString *joined(NSArray *a)
{
  return [a componentsJoinedByString: @" "];
}

/* worker replies */
static NSDictionary *lastSoft = nil;
@interface DCTestSink : NSObject
@end
@implementation DCTestSink
- (void) soft: (NSDictionary *)d { ASSIGN(lastSoft, d); }
@end

static void parserTests(void)
{
  DCWlrBackend *wl = [[DCWlrBackend new] autorelease];
  DCXrandrBackend *xr = [[DCXrandrBackend new] autorelease];
  NSArray *o;
  DCOutput *a, *b;
  NSString *args;

  /* wlr-randr --json, captured on Hyprland */
  o = [wl parse: fixture(@"wlr-hyprland.json")];
  check([o count] == 2, @"wlr json: two outputs");
  a = DCFindOutput(o, @"eDP-1");
  b = DCFindOutput(o, @"HDMI-A-1");
  check(a && a->enabled && a->mode && a->mode->width == 1920 && a->mode->height == 1200,
        @"wlr json: eDP-1 current mode 1920x1200");
  check(a && fabs(a->scale - 1.5) < 1e-6 && a->x == 2560 && a->mmWidth == 340,
        @"wlr json: scale, position, physical size");
  check(a && a->hasAdaptiveSync && !a->adaptiveSync, @"wlr json: adaptive sync flag");
  check(b && [[b sizes] count] > 3 && [[b modesWithSize: [DCMode width: 3840 height: 2160 refresh: 0]] count] >= 2,
        @"wlr json: HDMI sizes and rates grouped");
  check(b && [[b displayName] hasPrefix: @"HDMI-A-1 – HannStar"], @"wlr json: display name");
  check(a && NSEqualSizes([a logicalSizeWithScale: YES], NSMakeSize(1280, 800)),
        @"logical size 1920x1200 @1.5 = 1280x800");

  /* a disabled output: sway reports null scale/transform/position */
  {
    NSArray *n = [wl parse: @"[{\"name\":\"X-1\",\"enabled\":false,\"modes\":[],"
                            @"\"scale\":null,\"transform\":null,\"position\":null,"
                            @"\"adaptive_sync\":null,\"physical_size\":null}]"];
    DCOutput *x = [n lastObject];
    check([n count] == 1 && !x->enabled && x->scale == 1.0 && x->x == 0 && !x->hasAdaptiveSync,
          @"wlr json: nulls of a disabled output");
  }

  /* the same, human readable (wlr-randr < 0.4) */
  {
    NSArray *t = [wl parse: fixture(@"wlr-hyprland.txt")];
    DCOutput *ta = DCFindOutput(t, @"eDP-1"), *tb = DCFindOutput(t, @"HDMI-A-1");
    check([t count] == 2 && ta && tb, @"wlr text: two outputs");
    check(ta && ta->mode && [ta->mode isEqualToMode: a->mode] && ta->x == a->x
          && fabs(ta->scale - a->scale) < 1e-6, @"wlr text agrees with json (eDP-1)");
    check(tb && [tb->modes count] == [b->modes count], @"wlr text: same mode count");
  }

  args = joined([wl argumentsForOutputs: o]);
  check([args rangeOfString: @"--output eDP-1 --on --mode 1920x1200@60.000Hz --pos 2560,0 "
                             @"--transform normal --scale 1.5 --adaptive-sync disabled"].location
        != NSNotFound, @"wlr args for eDP-1");
  a->rotation = 270; a->flipX = YES; b->enabled = NO;
  args = joined([wl argumentsForOutputs: o]);
  check([args hasPrefix: @"--output HDMI-A-1 --off"], @"wlr args: --off first");
  check([args rangeOfString: @"--transform flipped-270"].location != NSNotFound,
        @"wlr args: flipped-270");
  check([wl validateOutputs: o] == nil, @"validate: one on is fine");
  a->enabled = NO;
  check([wl validateOutputs: o] != nil, @"validate: refuses all off");
  a->enabled = YES;
  a->mode = [[DCMode width: 1600 height: 900 refresh: 0] retain];
  check([joined([wl argumentsForOutputs: o]) rangeOfString: @"--custom-mode 1600x900 "].location
        != NSNotFound, @"wlr args: unknown mode -> --custom-mode");

  /* xrandr --verbose: Xwayland capture */
  o = [xr parse: fixture(@"xrandr-xwayland.txt")];
  check([o count] == 2 && [xr isXwayland], @"xrandr xwayland: two outputs, Xwayland detected");
  a = [o count] ? [o objectAtIndex: 0] : nil;
  check(a && a->enabled && a->x == 1920 && a->mode && a->mode->width == 1280
        && fabs(a->mode->refresh - 59.89) < 0.01, @"xrandr xwayland: geometry, mode, rate");

  /* xrandr --verbose: native fixture */
  o = [xr parse: fixture(@"xrandr-native.txt")];
  check([o count] == 3 && ![xr isXwayland], @"xrandr native: 3 outputs (disconnected DP-1 hidden)");
  a = DCFindOutput(o, @"eDP-1");
  b = DCFindOutput(o, @"HDMI-1");
  check(a && a->y == 240 && [[a sizes] count] == 2 && [[a modesWithSize: a->mode] count] == 2,
        @"xrandr native: eDP-1 modes/rates");
  check(b && b->primary && b->rotation == 90 && b->flipX && !b->flipY,
        @"xrandr native: primary, left, X axis");
  check(b && [b->model isEqualToString: @"LG ULTRAFINE"] && [b->make isEqualToString: @"GSM"],
        @"xrandr native: EDID name and maker");
  check(b && fabs(b->xBrightness - 0.8) < 1e-6 && fabs(b->xGamma[2] - 0.8) < 1e-6,
        @"xrandr native: brightness/gamma");
  check(b && NSEqualSizes([b pixelSize], NSMakeSize(1440, 2560)), @"rotated pixel size");
  {
    DCOutput *c = DCFindOutput(o, @"DP-2");
    check(c && c->connected && !c->enabled && c->mode && c->mode->width == 1920,
          @"xrandr native: connected-but-off output with preferred mode");
    args = joined([xr argumentsForOutputs: o]);
    check([args hasPrefix: @"--output DP-2 --off"], @"xrandr args: off first");
    check([args rangeOfString: @"--output HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 "
                               @"--rotate left --reflect x --primary"].location != NSNotFound,
          @"xrandr args: HDMI-1");
    c->enabled = YES;
    c->mirrorOf = [@"eDP-1" retain];
    args = joined([xr argumentsForOutputs: o]);
    check([args rangeOfString: @"--output DP-2 --mode 1920x1080 --rate 60.00 --same-as eDP-1"].location
          != NSNotFound, @"xrandr args: mirror via --same-as");
    b->primary = NO;
    check([[xr argumentsForOutputs: o] containsObject: @"--noprimary"], @"xrandr args: --noprimary");
  }

  /* ddcutil */
  {
    NSArray *d = [DCColor parseDDCDetect: fixture(@"ddcutil-detect.txt")];
    NSDictionary *m;
    int v = 0, mx = 0;
    check([d count] == 2 && [[[d objectAtIndex: 0] objectForKey: @"connector"]
                               isEqualToString: @"HDMI-A-1"]
          && [[[d objectAtIndex: 1] objectForKey: @"bus"] isEqualToString: @"9"],
          @"ddcutil detect: valid displays, connector, bus");
    m = [DCColor matchDDC: d toOutputs: [wl parse: fixture(@"wlr-hyprland.json")]];
    check([[[m objectForKey: @"HDMI-A-1"] objectForKey: @"bus"] isEqualToString: @"4"]
          && [m objectForKey: @"eDP-1"] == nil, @"ddc match by DRM connector (Wayland)");
    m = [DCColor matchDDC: d toOutputs: o];
    check([[[m objectForKey: @"HDMI-1"] objectForKey: @"bus"] isEqualToString: @"9"],
          @"ddc match by EDID model (X11 names)");
    check([DCColor parseVCP: @"VCP 10 C 37 100\n" value: &v max: &mx] && v == 37 && mx == 100,
          @"ddcutil --brief getvcp");
    check(![DCColor parseVCP: @"VCP 12 ERR\n" value: &v max: &mx], @"ddcutil VCP error");
  }
}

static void mathTests(void)
{
  double g[3], v[6] = { 1, 1, 1, 1, 1, 1 };
  NSMutableArray *outs = [NSMutableArray array];
  DCOutput *a = [[DCOutput new] autorelease], *b = [[DCOutput new] autorelease];
  DCKelvinToGains(6500, g);
  check(g[0] == 1 && g[1] == 1 && g[2] == 1, @"6500 K is neutral");
  DCKelvinToGains(3000, g);
  check(g[0] > 0.99 && g[1] < 0.9 && g[2] < g[1], @"3000 K is warm (R > G > B)");
  check(fabs(dc_ramp_value(0.5, v, 0) - 0.5) < 1e-9 && dc_ramp_value(1, v, 2) == 1,
        @"neutral ramp is identity");
  v[0] = 0.5;
  check(fabs(dc_ramp_value(1, v, 1) - 0.5) < 1e-9, @"brightness halves the ramp");
  v[0] = 1; v[1] = 1.5;
  check(dc_ramp_value(0.1, v, 0) == 0 && dc_ramp_value(0.9, v, 0) == 1, @"contrast clips");
  check(DCSoftColorIsNeutral(DCSoftColorNeutral()), @"neutral soft colour");

  /* layout */
  a->name = [@"A" copy]; b->name = [@"B" copy];
  a->enabled = b->enabled = YES;
  ASSIGN(a->mode, [DCMode width: 1920 height: 1080 refresh: 60]);
  ASSIGN(b->mode, [DCMode width: 1280 height: 1024 refresh: 60]);
  [outs addObject: a]; [outs addObject: b];
  b->x = 2500; b->y = 300;                 /* floating to the right */
  [DCLayoutView glue: b among: outs useScale: NO];
  check(b->x == 1920 && b->y == 300, @"glue: gap closed to the right edge");
  b->x = 100; b->y = 1500;                 /* below, with a gap */
  [DCLayoutView glue: b among: outs useScale: NO];
  check(b->x == 100 && b->y == 1080, @"glue: gap closed below");
  b->x = 154; b->y = 636;                  /* dropped half on top of A */
  [DCLayoutView glue: b among: outs useScale: NO];
  check(b->x == 154 && b->y == 1080, @"glue: overlap pushed out (shortest way: below)");
  b->x = 1700; b->y = 100;                 /* overlapping A's right edge */
  [DCLayoutView glue: b among: outs useScale: NO];
  check(b->x == 1920 && b->y == 100, @"glue: overlap pushed out to the right");
  b->x = 1920; b->y = 500;                 /* touching, no overlap: unchanged */
  [DCLayoutView glue: b among: outs useScale: NO];
  check(b->x == 1920 && b->y == 500, @"glue: touching layout left alone");
  b->x = -1280; b->y = -50;
  DCNormalizePositions(outs, NO);
  check(a->x == 1280 && a->y == 50 && b->x == 0 && b->y == 0, @"normalize to 0,0");
  DCPlaceRightmost(outs, b, NO);
  check(b->x == 3200, @"place rightmost");
  {
    DCOutput *c = [[a copy] autorelease];
    check(![c differsFrom: a] && c->mode != a->mode && [c->mode isEqualToMode: a->mode],
          @"deep copy");
    c->rotation = 90;
    check([c differsFrom: a], @"differsFrom sees rotation");
    [c applySettingsDictionary: [a settingsDictionary]];
    check(![c differsFrom: a], @"settings dictionary round trip");
  }
}

static NSArray *liveQuery(DCAppController *c)
{
  return [c->backend queryOutputs: NULL];
}

static void liveWaylandTests(DCAppController *c)
{
  DCOutput *h1, *h2, *p2;
  NSArray *now;
  DCTestSink *sink = [[DCTestSink new] autorelease];

  /* start from a known layout (a previous run may have left changes) */
  DCRun([c->backend programPath], [NSArray arrayWithObjects:
          @"--output", @"HEADLESS-1", @"--on", @"--custom-mode", @"1920x1080", @"--pos", @"0,0",
          @"--transform", @"normal", @"--scale", @"1",
          @"--output", @"HEADLESS-2", @"--on", @"--custom-mode", @"1280x1024",
          @"--pos", @"1920,0", @"--transform", @"normal", @"--scale", @"1", nil], NULL, 10);
  [c reload: nil];
  check([c->current count] == 2, @"live: headless sway has 2 outputs");
  {
    DCOutput *r = [[DCFindOutput(c->current, @"HEADLESS-2") copy] autorelease];
    if (r && r->mode)
      {
        r->mode->remembered = YES;
        check([joined([c->backend argumentsForOutputs: [NSArray arrayWithObject: r]])
                rangeOfString: @"--custom-mode 1280x1024"].location != NSNotFound,
              @"remembered mode is sent as --custom-mode");
      }
  }
  h1 = DCFindOutput(c->current, @"HEADLESS-1");
  h2 = DCFindOutput(c->current, @"HEADLESS-2");
  if (!h1 || !h2)
    return;

  /* 1. move HEADLESS-2 below HEADLESS-1, scale 1.25, rotate: apply directly */
  p2 = DCFindOutput(c->pending, @"HEADLESS-2");
  p2->x = 0; p2->y = 1080; p2->scale = 1.25; p2->rotation = 90;
  check([c applyOutputs: c->pending confirm: NO], @"live: apply move/scale/rotate");
  now = liveQuery(c);
  p2 = DCFindOutput(now, @"HEADLESS-2");
  check(p2 && p2->x == 0 && p2->y == 1080 && fabs(p2->scale - 1.25) < 0.001
        && p2->rotation == 90, @"live: compositor reports the new layout");

  /* 2. custom mode */
  p2 = DCFindOutput(c->pending, @"HEADLESS-2");
  ASSIGN(p2->mode, [DCMode width: 1600 height: 900 refresh: 0]);
  p2->rotation = 0; p2->scale = 1;
  check([c applyOutputs: c->pending confirm: NO], @"live: apply custom mode");
  p2 = DCFindOutput(liveQuery(c), @"HEADLESS-2");
  check(p2 && p2->mode && p2->mode->width == 1600 && p2->mode->height == 900,
        @"live: custom mode 1600x900 active");

  /* 3. off and on again */
  p2 = DCFindOutput(c->pending, @"HEADLESS-2");
  p2->enabled = NO;
  check([c applyOutputs: c->pending confirm: NO], @"live: turn HEADLESS-2 off");
  p2 = DCFindOutput(liveQuery(c), @"HEADLESS-2");
  check(p2 && !p2->enabled, @"live: HEADLESS-2 reported off");
  p2 = DCFindOutput(c->current, @"HEADLESS-2");
  check(p2 && [p2->modes count] > 0 && p2->mode != nil,
        @"live: modes of an off output remembered");

  /* 4. through the UI: select, enable, rotate with the popups; Apply with
   * confirmation, then let it revert */
  {
    NSArray *before = DCDeepCopy(c->current);
    DCOutput *s;
    NSInteger i;
    for (i = 0; i < [c->outputPopup numberOfItems]; i++)
      if ([[[c->outputPopup itemAtIndex: i] representedObject] isEqual: @"HEADLESS-2"])
        [c->outputPopup selectItemAtIndex: i];
    [c->outputPopup sendAction: [c->outputPopup action] to: [c->outputPopup target]];
    s = [c selectedOutput];
    check(s && [s->name isEqualToString: @"HEADLESS-2"], @"ui: output popup selects");
    [c->enabledCheck setState: NSOnState];
    [c->enabledCheck sendAction: [c->enabledCheck action] to: [c->enabledCheck target]];
    check(s->enabled && s->x == 1920 && s->y == 0, @"ui: enabling places it to the right");
    [c->rotationPopup selectItemWithTag: 270];
    [c->rotationPopup sendAction: [c->rotationPopup action] to: [c->rotationPopup target]];
    check(s->rotation == 270 && [c->applyButton isEnabled], @"ui: rotation edits, Apply enabled");
    [c->scaleBox setStringValue: @"2"];
    [c->scaleBox sendAction: [c->scaleBox action] to: [c->scaleBox target]];
    check(fabs(s->scale - 2) < 1e-6, @"ui: scale field");
    c->quiet = NO;
    [c->applyButton performClick: nil];
    c->quiet = YES;
    check(c->confirmPanel != nil && [c->confirmPanel isVisible], @"ui: confirmation shown");
    p2 = DCFindOutput(liveQuery(c), @"HEADLESS-2");
    check(p2 && p2->enabled && p2->rotation == 270 && fabs(p2->scale - 2) < 0.001,
          @"ui: applied while confirming");
    check(![c->applyButton isEnabled], @"ui: Apply disabled while confirming");
    c->confirmLeft = 2;               /* shorten the countdown */
    spin(2.6);
    check(c->confirmPanel == nil, @"ui: countdown expired, panel closed");
    p2 = DCFindOutput(liveQuery(c), @"HEADLESS-2");
    check(p2 && !p2->enabled, @"ui: timeout reverted to the previous layout");
    check(![DCFindOutput(c->current, @"HEADLESS-2") differsFrom:
             DCFindOutput(before, @"HEADLESS-2")], @"ui: model matches the old layout");
  }

  /* 5. keep */
  {
    DCOutput *s = DCFindOutput(c->pending, @"HEADLESS-2");
    [c->layout setSelected: s];
    [c refreshInspector];
    [c->enabledCheck setState: NSOnState];
    [c->enabledCheck sendAction: [c->enabledCheck action] to: [c->enabledCheck target]];
    c->quiet = NO;
    [c apply: nil];
    c->quiet = YES;
    check(c->confirmPanel != nil, @"keep: confirmation shown");
    [c keepConfiguration: nil];
    spin(0.3);
    p2 = DCFindOutput(liveQuery(c), @"HEADLESS-2");
    check(c->confirmPanel == nil && p2 && p2->enabled, @"keep: layout stays");
  }

  /* 6. profiles */
  {
    DCOutput *s;
    [c saveProfileNamed: @"selftest-row"];
    s = DCFindOutput(c->pending, @"HEADLESS-2");
    s->x = 0; s->y = 1080;
    [c saveProfileNamed: @"selftest-stack"];
    check([c loadProfileNamed: @"selftest-row"], @"profile: load");
    s = DCFindOutput(c->pending, @"HEADLESS-2");
    check(s->x == 1920 && s->y == 0, @"profile: restores positions");
    check([c loadProfileNamed: @"selftest-stack"]
          && [c applyOutputs: c->pending confirm: NO], @"profile: apply other");
    p2 = DCFindOutput(liveQuery(c), @"HEADLESS-2");
    check(p2 && p2->x == 0 && p2->y == 1080, @"profile: compositor follows");
    check(![c loadProfileNamed: @"no-such-profile"], @"profile: unknown name");
  }

  /* 7. export */
  {
    NSString *sh = [c exportText: @"shell"], *k = [c exportText: @"kanshi"],
      *hy = [c exportText: @"hyprland"];
    check([sh hasPrefix: @"#!/bin/sh"] && [sh rangeOfString: @"wlr-randr \\\n  --output HEADLESS-"].location
          != NSNotFound, @"export: shell script");
    check([k rangeOfString: @"output HEADLESS-2 enable mode 1600x900 position 0,1080 scale 1"].location
          != NSNotFound && [k rangeOfString: @"@0.000"].location == NSNotFound, @"export: kanshi");
    check([hy rangeOfString: @"monitor = HEADLESS-2, 1600x900, 0x1080, 1\n"].location
          != NSNotFound, @"export: Hyprland");
  }

  /* 8. software colour: headless outputs have no gamma table */
  {
    DCSoftColor sc = DCSoftColorNeutral();
    sc.brightness = 0.7;
    [[DCColor sharedColor] setSoftColor: sc for: @"HEADLESS-1" backend: @"wayland"
                                 target: sink action: @selector(soft:)];
    {
      int n;
      for (n = 0; n < 50 && lastSoft == nil; n++)
        spin(0.1);
    }
    check(lastSoft != nil, @"soft colour: worker replied");
    check([[lastSoft objectForKey: @"message"] length] > 0,
          @"soft colour: refusal reported, not hidden");
    NSLog(@"SELFTEST info: dc-gamma said: %@", [lastSoft objectForKey: @"message"]);
    check(fabs([[DCColor sharedColor] softColorFor: @"HEADLESS-1"].brightness - 0.7) < 1e-6,
          @"soft colour: stored");
    [[DCColor sharedColor] setSoftColor: DCSoftColorNeutral() for: @"HEADLESS-1"
                                backend: @"wayland" target: nil action: NULL];
    spin(0.5);
  }

  /* restore the starting layout */
  {
    NSMutableArray *orig = [NSMutableArray array];
    DCOutput *x = [[h1 copy] autorelease], *y = [[h2 copy] autorelease];
    [orig addObject: x]; [orig addObject: y];
    NSString *err = nil;
    BOOL ok = [c->backend applyOutputs: orig error: &err];
    if (!ok) NSLog(@"SELFTEST info: restore: %@", err);
    check(ok, @"live: restore start layout");
  }
}

void DCRunSelfTest(DCAppController *c)
{
  NSString *shotDir = [[NSUserDefaults standardUserDefaults] stringForKey: @"DCSelfTestShots"];
  c->quiet = YES;
  c->noAlerts = YES;
  NSLog(@"SELFTEST backend: %@", [c->backend title]);
  parserTests();
  mathTests();
  if ([[c->backend kind] isEqualToString: @"wayland"] && [c->current count])
    liveWaylandTests(c);
  else
    NSLog(@"SELFTEST info: no Wayland session, live tests skipped");

  [c reload: nil];
  if (shotDir)
    {
      /* leave a state worth a screenshot: selection + export window */
      [c showExport: nil];
      spin(0.5);
    }

  /* X11 backend against the X server the app runs on */
  if ([[c->backend kind] isEqualToString: @"wayland"] && !shotDir)
    {
      NSArray *x;
      [c setBackendKind: @"x11"];
      x = c->current;
      check([x count] >= 1 && ((DCOutput *)[x objectAtIndex: 0])->enabled,
            @"live x11: xrandr query of this X server");
      check(c->layout != nil && [[c->statusLabel stringValue] hasPrefix: @"X11"],
            @"live x11: status line");
      check([c->backend applyOutputs: c->current error: NULL], @"live x11: xrandr apply");
      if ([x count])
        {
          DCOutput *o = [x objectAtIndex: 0];
          DCSoftColor sc = DCSoftColorNeutral();
          DCTestSink *sink = [[DCTestSink new] autorelease];
          int n;
          sc.brightness = 0.5;
          DESTROY(lastSoft);
          [[DCColor sharedColor] setSoftColor: sc for: o->name backend: @"x11"
                                       target: sink action: @selector(soft:)];
          for (n = 0; n < 50 && lastSoft == nil; n++)
            spin(0.1);
          check(lastSoft != nil, @"live x11: gamma worker replied");
          if ([[lastSoft objectForKey: @"message"] length] == 0)
            {
              NSArray *after = [c->backend queryOutputs: NULL];
              DCOutput *a = [after count] ? [after objectAtIndex: 0] : nil;
              check(a && fabs(a->xBrightness - 0.5) < 0.05,
                    @"live x11: xrandr reports brightness 0.5 from our ramp");
            }
          else
            NSLog(@"SELFTEST info: x11 gamma: %@", [lastSoft objectForKey: @"message"]);
          [[DCColor sharedColor] setSoftColor: DCSoftColorNeutral() for: o->name
                                      backend: @"x11" target: nil action: NULL];
          spin(0.5);
        }
      [c setBackendKind: @"auto"];
    }

  NSLog(@"SELFTEST done: %d passed, %d failed", passes, failures);
  [[NSUserDefaults standardUserDefaults] removeObjectForKey: @"DCProfiles"];
  [[NSUserDefaults standardUserDefaults] synchronize];
  if (![[NSUserDefaults standardUserDefaults] boolForKey: @"DCSelfTestStay"])
    _exit(failures ? 1 : 0);
}
