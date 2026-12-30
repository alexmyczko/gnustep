#import "DCColor.h"
#import "DCOutput.h"
#import "DCTask.h"
#import "DCBackend.h"
#include "DCXGamma.h"
#include <math.h>

/* ------------------------------------------------------------------ */

@implementation DCHardware
- (void) dealloc
{
  [output release];
  [device release];
  [monitor release];
  [error release];
  [super dealloc];
}

- (NSString *) sourceDescription
{
  switch (kind)
    {
    case DCHWBacklight:
      return [NSString stringWithFormat: @"Backlight %@", device];
    case DCHWDDC:
      return [NSString stringWithFormat: @"DDC/CI, /dev/i2c-%@", device];
    default:
      return @"No hardware control";
    }
}
@end

DCSoftColor DCSoftColorNeutral(void)
{
  DCSoftColor c = { 1.0, 1.0, 1.0, 6500 };
  return c;
}

BOOL DCSoftColorIsNeutral(DCSoftColor c)
{
  return fabs(c.brightness - 1) < 0.001 && fabs(c.contrast - 1) < 0.001
    && fabs(c.gamma - 1) < 0.001 && c.kelvin == 6500;
}

static void helland(double k, double rgb[3])
{
  double t = k / 100.0, r, g, b;
  if (t <= 66)
    {
      r = 255;
      g = 99.4708025861 * log(t) - 161.1195681661;
    }
  else
    {
      r = 329.698727446 * pow(t - 60, -0.1332047592);
      g = 288.1221695283 * pow(t - 60, -0.0755148492);
    }
  if (t >= 66)
    b = 255;
  else if (t <= 19)
    b = 0;
  else
    b = 138.5177312231 * log(t - 10) - 305.0447927307;
  rgb[0] = r < 0 ? 0 : r > 255 ? 255 : r;
  rgb[1] = g < 0 ? 0 : g > 255 ? 255 : g;
  rgb[2] = b < 0 ? 0 : b > 255 ? 255 : b;
}

void DCKelvinToGains(int kelvin, double gains[3])
{
  double ref[3], v[3];
  int i;
  if (kelvin >= 6500 || kelvin < 1000)
    {
      gains[0] = gains[1] = gains[2] = 1;
      return;
    }
  helland(6500, ref);
  helland(kelvin, v);
  for (i = 0; i < 3; i++)
    {
      gains[i] = ref[i] > 0 ? v[i] / ref[i] : 1;
      if (gains[i] > 1) gains[i] = 1;
    }
}

static void softValues(DCSoftColor c, double v[6])
{
  v[0] = c.brightness;
  v[1] = c.contrast;
  v[2] = c.gamma;
  DCKelvinToGains(c.kelvin, v + 3);
}

/* ------------------------------------------------------------------ */

@interface DCColor (Worker)
- (void) workerMain: (id)arg;
- (void) drain: (id)arg;
- (void) enqueue: (NSDictionary *)req key: (NSString *)key;
@end

@implementation DCColor

+ (DCColor *) sharedColor
{
  static DCColor *c = nil;
  if (c == nil)
    c = [DCColor new];
  return c;
}

- (id) init
{
  if ((self = [super init]))
    {
      NSDictionary *d = [[NSUserDefaults standardUserDefaults]
                          dictionaryForKey: @"DCSoftColor"];
      lock = [NSLock new];
      pending = [NSMutableDictionary new];
      soft = d ? [d mutableCopy] : [NSMutableDictionary new];
      worker = [[NSThread alloc] initWithTarget: self
                                       selector: @selector(workerMain:)
                                         object: nil];
      [worker start];
    }
  return self;
}

- (void) workerMain: (id)arg
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSRunLoop *rl = [NSRunLoop currentRunLoop];
  /* keep the run loop alive */
  [NSTimer scheduledTimerWithTimeInterval: 1e9 target: self
                                 selector: @selector(description)
                                 userInfo: nil repeats: YES];
  for (;;)
    {
      NSAutoreleasePool *p = [NSAutoreleasePool new];
      [rl runMode: NSDefaultRunLoopMode
       beforeDate: [NSDate dateWithTimeIntervalSinceNow: 60]];
      [p release];
    }
  [pool release];
}

- (void) enqueue: (NSDictionary *)req key: (NSString *)key
{
  BOOL go;
  [lock lock];
  [pending setObject: req forKey: key];
  go = !scheduled;
  scheduled = YES;
  [lock unlock];
  if (go)
    [self performSelector: @selector(drain:) onThread: worker
               withObject: nil waitUntilDone: NO];
}

- (void) reply: (NSDictionary *)req result: (id)res
{
  id t = [req objectForKey: @"target"];
  NSString *a = [req objectForKey: @"action"];
  if (t && a)
    [t performSelectorOnMainThread: NSSelectorFromString(a)
                        withObject: res waitUntilDone: NO];
}

/* ---------------- hardware ---------------- */

+ (BOOL) haveDDCUtil
{
  return DCFindProgram(@"ddcutil") != nil;
}

+ (NSString *) ddcInstallHint
{
  return @"sudo apt install ddcutil";
}

+ (NSArray *) parseDDCDetect: (NSString *)text
{
  NSMutableArray *r = [NSMutableArray array];
  NSMutableDictionary *cur = nil;
  NSEnumerator *e = [[text componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]) != nil)
    {
      NSString *t = [line stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]];
      NSRange c = [t rangeOfString: @":"];
      NSString *k, *v;
      if ([t hasPrefix: @"Display "])
        {
          cur = [NSMutableDictionary dictionary];
          [r addObject: cur];
          continue;
        }
      if ([t hasPrefix: @"Invalid display"] || [t hasPrefix: @"Phantom display"])
        {
          cur = nil;
          continue;
        }
      if (cur == nil || c.location == NSNotFound)
        continue;
      k = [t substringToIndex: c.location];
      v = [[t substringFromIndex: c.location + 1] stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
      if ([k isEqualToString: @"I2C bus"])
        {
          NSRange d = [v rangeOfString: @"i2c-"];
          if (d.location != NSNotFound)
            [cur setObject: [NSString stringWithFormat: @"%d",
                               [[v substringFromIndex: NSMaxRange(d)] intValue]]
                    forKey: @"bus"];
        }
      else if ([k isEqualToString: @"DRM connector"] || [k isEqualToString: @"DRM_connector"])
        {
          /* card1-HDMI-A-1 -> HDMI-A-1 */
          NSRange d = [v rangeOfString: @"-"];
          if ([v hasPrefix: @"card"] && d.location != NSNotFound)
            v = [v substringFromIndex: d.location + 1];
          [cur setObject: v forKey: @"connector"];
        }
      else if ([k isEqualToString: @"Monitor"])
        [cur setObject: v forKey: @"monitor"];
    }
  {
    NSMutableArray *ok = [NSMutableArray array];
    NSEnumerator *f = [r objectEnumerator];
    NSDictionary *d;
    while ((d = [f nextObject]) != nil)
      if ([d objectForKey: @"bus"])
        [ok addObject: d];
    return ok;
  }
}

/* "VCP 10 C 50 100" (ddcutil --brief) */
+ (BOOL) parseVCP: (NSString *)text value: (int *)v max: (int *)m
{
  NSEnumerator *e = [[text componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  while ((line = [e nextObject]) != nil)
    {
      char code[8], type[8];
      int a, b;
      if (sscanf([line UTF8String], "VCP %7s %7s %d %d", code, type, &a, &b) == 4
          && type[0] == 'C')
        {
          *v = a;
          *m = b;
          return YES;
        }
    }
  return NO;
}

static NSString *family(NSString *n)
{
  NSString *l = [n lowercaseString];
  if ([l hasPrefix: @"edp"]) return @"edp";
  if ([l hasPrefix: @"hdmi"]) return @"hdmi";
  if ([l hasPrefix: @"dp"] || [l hasPrefix: @"displayport"]) return @"dp";
  if ([l hasPrefix: @"dvi"]) return @"dvi";
  if ([l hasPrefix: @"vga"]) return @"vga";
  return l;
}

+ (NSDictionary *) matchDDC: (NSArray *)displays toOutputs: (NSArray *)outputs
{
  NSMutableDictionary *r = [NSMutableDictionary dictionary];
  NSMutableArray *left = [[displays mutableCopy] autorelease];
  NSEnumerator *e;
  DCOutput *o;
  NSDictionary *d;
  int pass;
  for (pass = 0; pass < 3; pass++)
    {
      e = [outputs objectEnumerator];
      while ((o = [e nextObject]) != nil)
        {
          NSEnumerator *f;
          NSDictionary *hit = nil;
          int n = 0;
          if ([r objectForKey: o->name] || !o->connected)
            continue;
          f = [left objectEnumerator];
          while ((d = [f nextObject]) != nil)
            {
              NSString *con = [d objectForKey: @"connector"];
              NSArray *mon = [[d objectForKey: @"monitor"] componentsSeparatedByString: @":"];
              NSString *model = [mon count] > 1 ? [mon objectAtIndex: 1] : nil;
              NSString *om = [[o->model stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceCharacterSet]] lowercaseString];
              BOOL bothModels = [model length] && [om length];
              BOOL sameModel = bothModels && [[model lowercaseString] isEqualToString: om];
              /* the EDID model is the most reliable key: X11 and DRM
               * name connectors differently (HDMI-1 vs HDMI-A-1) */
              if (pass == 0 && sameModel)
                hit = d, n++;
              else if (pass == 1 && [con isEqualToString: o->name]
                       && (!bothModels || sameModel))
                hit = d, n = 1;
              else if (pass == 2 && con && !bothModels
                       && [family(con) isEqualToString: family(o->name)])
                hit = d, n++;
            }
          if (hit && n == 1)
            {
              [r setObject: hit forKey: o->name];
              [left removeObject: hit];
            }
        }
    }
  return r;
}

static NSString *sysRead(NSString *path)
{
  NSString *s = [NSString stringWithContentsOfFile: path];
  return [s stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSString *bestBacklight(void)
{
  NSArray *l = [[NSFileManager defaultManager]
                 directoryContentsAtPath: @"/sys/class/backlight"];
  NSEnumerator *e = [l objectEnumerator];
  NSString *n, *best = nil;
  int bestRank = -1;
  while ((n = [e nextObject]) != nil)
    {
      NSString *type = sysRead([NSString stringWithFormat:
                                 @"/sys/class/backlight/%@/type", n]);
      int rank = [type isEqualToString: @"firmware"] ? 3
        : [type isEqualToString: @"platform"] ? 2 : 1;
      if (rank > bestRank)
        {
          bestRank = rank;
          best = n;
        }
    }
  return best;
}

- (void) doProbe: (NSDictionary *)req
{
  NSArray *outputs = [req objectForKey: @"outputs"];
  NSMutableDictionary *res = [NSMutableDictionary dictionary];
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  NSString *bl = bestBacklight(), *ddc = DCFindProgram(@"ddcutil");
  BOOL blUsed = NO;
  NSDictionary *match = nil;

  if (ddc)
    {
      int st;
      NSString *t = DCRun(ddc, [NSArray arrayWithObjects: @"detect", @"--terse", nil],
                          &st, 30);
      match = [DCColor matchDDC: [DCColor parseDDCDetect: t] toOutputs: outputs];
    }
  while ((o = [e nextObject]) != nil)
    {
      DCHardware *hw = [[DCHardware new] autorelease];
      NSDictionary *d = [match objectForKey: o->name];
      hw->output = [o->name copy];
      if ([o isInternal] && bl && !blUsed)
        {
          NSString *base = [@"/sys/class/backlight" stringByAppendingPathComponent: bl];
          blUsed = YES;
          hw->kind = DCHWBacklight;
          hw->device = [bl copy];
          hw->brightness = [sysRead([base stringByAppendingPathComponent:
                                      @"brightness"]) intValue];
          hw->maxBrightness = [sysRead([base stringByAppendingPathComponent:
                                         @"max_brightness"]) intValue];
        }
      else if (d)
        {
          int st, v = 0, m = 0;
          NSString *bus = [d objectForKey: @"bus"], *t;
          hw->kind = DCHWDDC;
          hw->device = [bus copy];
          hw->monitor = [[d objectForKey: @"monitor"] copy];
          t = DCRun(ddc, [NSArray arrayWithObjects: @"--bus", bus, @"--brief",
                                  @"getvcp", @"10", nil], &st, 15);
          if ([DCColor parseVCP: t value: &v max: &m])
            {
              hw->brightness = v;
              hw->maxBrightness = m;
            }
          else
            hw->error = [[t stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceAndNewlineCharacterSet]] copy];
          t = DCRun(ddc, [NSArray arrayWithObjects: @"--bus", bus, @"--brief",
                                  @"getvcp", @"12", nil], &st, 15);
          if ([DCColor parseVCP: t value: &v max: &m])
            {
              hw->contrast = v;
              hw->maxContrast = m;
            }
        }
      [res setObject: hw forKey: o->name];
    }
  [self reply: req result: res];
}

- (void) probeOutputs: (NSArray *)outputs target: (id)t action: (SEL)a
{
  [self enqueue: [NSDictionary dictionaryWithObjectsAndKeys:
                    @"probe", @"op", DCDeepCopy(outputs), @"outputs",
                    t, @"target", NSStringFromSelector(a), @"action", nil]
            key: @"probe"];
}

- (void) doHardware: (NSDictionary *)req
{
  DCHardware *hw = [req objectForKey: @"hw"];
  BOOL contrast = [[req objectForKey: @"op"] isEqualToString: @"contrast"];
  int v = [[req objectForKey: @"value"] intValue], st = -1;
  NSString *res = @"";
  DESTROY(hw->error);
  if (hw->kind == DCHWBacklight)
    {
      NSString *busctl = DCFindProgram(@"busctl"), *bc = DCFindProgram(@"brightnessctl");
      if (busctl)
        res = DCRun(busctl, [NSArray arrayWithObjects: @"call",
                               @"org.freedesktop.login1",
                               @"/org/freedesktop/login1/session/auto",
                               @"org.freedesktop.login1.Session", @"SetBrightness",
                               @"ssu", @"backlight", hw->device,
                               [NSString stringWithFormat: @"%d", v], nil], &st, 5);
      if (st != 0 && bc)
        res = DCRun(bc, [NSArray arrayWithObjects: @"-q", @"-d", hw->device, @"set",
                           [NSString stringWithFormat: @"%d", v], nil], &st, 5);
      if (st != 0)
        {
          NSString *p = [NSString stringWithFormat:
                           @"/sys/class/backlight/%@/brightness", hw->device];
          if ([[NSString stringWithFormat: @"%d\n", v] writeToFile: p atomically: NO])
            st = 0;
        }
      if (st == 0)
        hw->brightness = v;
    }
  else if (hw->kind == DCHWDDC)
    {
      res = DCRun(DCFindProgram(@"ddcutil"),
                  [NSArray arrayWithObjects: @"--bus", hw->device, @"--noverify",
                           @"setvcp", contrast ? @"12" : @"10",
                           [NSString stringWithFormat: @"%d", v], nil], &st, 15);
      if (st == 0)
        {
          if (contrast)
            hw->contrast = v;
          else
            hw->brightness = v;
        }
    }
  if (st != 0)
    hw->error = [([res length] ? [res stringByTrimmingCharactersInSet:
                    [NSCharacterSet whitespaceAndNewlineCharacterSet]]
                  : @"failed") copy];
  [self reply: req result: hw];
}

- (void) setHardware: (DCHardware *)hw brightness: (int)v target: (id)t action: (SEL)a
{
  [self enqueue: [NSDictionary dictionaryWithObjectsAndKeys:
                    @"brightness", @"op", hw, @"hw", [NSNumber numberWithInt: v], @"value",
                    t, @"target", NSStringFromSelector(a), @"action", nil]
            key: [NSString stringWithFormat: @"b-%@", hw->output]];
}

- (void) setHardware: (DCHardware *)hw contrast: (int)v target: (id)t action: (SEL)a
{
  [self enqueue: [NSDictionary dictionaryWithObjectsAndKeys:
                    @"contrast", @"op", hw, @"hw", [NSNumber numberWithInt: v], @"value",
                    t, @"target", NSStringFromSelector(a), @"action", nil]
            key: [NSString stringWithFormat: @"c-%@", hw->output]];
}

/* ---------------- software ---------------- */

- (NSString *) helperPath
{
  if (helperPath == nil)
    {
      NSString *p = [[NSBundle mainBundle] pathForResource: @"dc-gamma" ofType: nil];
      if (p == nil || ![[NSFileManager defaultManager] isExecutableFileAtPath: p])
        p = DCFindProgram(@"dc-gamma");
      helperPath = [p copy];
    }
  return helperPath;
}

- (BOOL) softSupportsContrastAndGammaForBackend: (NSString *)kind
{
  if ([kind isEqualToString: @"x11"])
    return YES;
  return ![[DCWlrBackend compositorName] isEqualToString: @"Hyprland"];
}

- (NSString *) softMethodDescriptionForBackend: (NSString *)kind
{
  if ([kind isEqualToString: @"x11"])
    return @"X11 gamma ramps";
  if ([self helperPath] == nil)
    return @"dc-gamma helper missing";
  if (![self softSupportsContrastAndGammaForBackend: kind])
    return @"Hyprland colour matrix: brightness and temperature only";
  return @"wlr-gamma-control ramps";
}

- (DCSoftColor) softColorFor: (NSString *)output
{
  NSDictionary *d = [soft objectForKey: output];
  DCSoftColor c = DCSoftColorNeutral();
  if (d)
    {
      c.brightness = [[d objectForKey: @"brightness"] doubleValue];
      c.contrast = [[d objectForKey: @"contrast"] doubleValue];
      c.gamma = [[d objectForKey: @"gamma"] doubleValue];
      c.kelvin = [[d objectForKey: @"kelvin"] intValue];
      if (c.brightness < 0.05 || c.brightness > 2) c.brightness = 1;
      if (c.contrast < 0.2 || c.contrast > 3) c.contrast = 1;
      if (c.gamma < 0.2 || c.gamma > 5) c.gamma = 1;
      if (c.kelvin < 1000 || c.kelvin > 6500) c.kelvin = 6500;
    }
  return c;
}

- (void) doSoft: (NSDictionary *)req
{
  NSString *name = [req objectForKey: @"output"], *kind = [req objectForKey: @"kind"];
  DCSoftColor c = [self softColorFor: name];
  double v[6];
  NSString *msg = @"", *method = @"";
  softValues(c, v);
  if (![self softSupportsContrastAndGammaForBackend: kind])
    v[1] = v[2] = 1;
  if ([kind isEqualToString: @"x11"])
    {
      char err[256];
      if (dc_x11_set_gamma([name UTF8String], v, err, sizeof err) < 0)
        msg = [NSString stringWithUTF8String: err];
      else
        method = @"ramp";
    }
  else if ([self helperPath] == nil)
    msg = @"The dc-gamma helper is missing.";
  else
    {
      int st;
      NSString *arg = [NSString stringWithFormat: @"%@=%.4f,%.4f,%.4f,%.4f,%.4f,%.4f",
                         name, v[0], v[1], v[2], v[3], v[4], v[5]];
      NSString *res = DCRun([self helperPath], [NSArray arrayWithObject: arg], &st, 10);
      NSEnumerator *e = [[res componentsSeparatedByString: @"\n"] objectEnumerator];
      NSString *l;
      NSString *okp = [NSString stringWithFormat: @"ok %@ ", name];
      while ((l = [e nextObject]) != nil)
        {
          if ([l hasPrefix: @"error: "])
            msg = [l substringFromIndex: 7];
          else if ([l hasPrefix: okp])
            {
              method = [l substringFromIndex: [okp length]];
              if ([method rangeOfString: @" "].location != NSNotFound)
                method = [method substringToIndex: [method rangeOfString: @" "].location];
            }
        }
      if (st == -1)
        msg = @"cannot run dc-gamma";
    }
  [self reply: req result: [NSDictionary dictionaryWithObjectsAndKeys:
                              name, @"output", msg, @"message", method, @"method", nil]];
}

- (void) setSoftColor: (DCSoftColor)c for: (NSString *)output
              backend: (NSString *)kind target: (id)t action: (SEL)a
{
  NSMutableDictionary *req;
  if (DCSoftColorIsNeutral(c))
    [soft removeObjectForKey: output];
  else
    [soft setObject: [NSDictionary dictionaryWithObjectsAndKeys:
                        [NSNumber numberWithDouble: c.brightness], @"brightness",
                        [NSNumber numberWithDouble: c.contrast], @"contrast",
                        [NSNumber numberWithDouble: c.gamma], @"gamma",
                        [NSNumber numberWithInt: c.kelvin], @"kelvin", nil]
             forKey: output];
  [[NSUserDefaults standardUserDefaults] setObject: soft forKey: @"DCSoftColor"];
  req = [NSMutableDictionary dictionaryWithObjectsAndKeys:
           @"soft", @"op", output, @"output", kind, @"kind", nil];
  if (t)
    {
      [req setObject: t forKey: @"target"];
      [req setObject: NSStringFromSelector(a) forKey: @"action"];
    }
  [self enqueue: req key: [NSString stringWithFormat: @"s-%@", output]];
}

- (void) reapplyAllForBackend: (NSString *)kind outputs: (NSArray *)outputs
{
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  while ((o = [e nextObject]) != nil)
    if (o->enabled && [soft objectForKey: o->name])
      [self enqueue: [NSDictionary dictionaryWithObjectsAndKeys:
                        @"soft", @"op", o->name, @"output", kind, @"kind", nil]
                key: [NSString stringWithFormat: @"s-%@", o->name]];
}

- (void) drain: (id)arg
{
  for (;;)
    {
      NSAutoreleasePool *pool = [NSAutoreleasePool new];
      NSDictionary *batch;
      NSEnumerator *e;
      NSDictionary *req;
      [lock lock];
      if ([pending count] == 0)
        {
          scheduled = NO;
          [lock unlock];
          [pool release];
          return;
        }
      batch = [[pending copy] autorelease];
      [pending removeAllObjects];
      [lock unlock];
      e = [batch objectEnumerator];
      while ((req = [e nextObject]) != nil)
        {
          NSString *op = [req objectForKey: @"op"];
          if ([op isEqualToString: @"probe"])
            [self doProbe: req];
          else if ([op isEqualToString: @"soft"])
            [self doSoft: req];
          else
            [self doHardware: req];
        }
      [pool release];
    }
}
@end
