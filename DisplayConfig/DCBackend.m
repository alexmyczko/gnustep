#import "DCBackend.h"
#import "DCOutput.h"
#import "DCTask.h"
#include <math.h>

static NSString *str(id v)
{
  return [v isKindOfClass: [NSString class]] ? v : nil;
}

/* JSON numbers; null (NSNull) and missing keys give the default */
static double num(id v, double def)
{
  return [v isKindOfClass: [NSNumber class]] ? [v doubleValue] : def;
}

@implementation DCBackend

+ (BOOL) waylandSession
{
  NSDictionary *env = [[NSProcessInfo processInfo] environment];
  return [[env objectForKey: @"WAYLAND_DISPLAY"] length] > 0;
}

+ (DCBackend *) backendForKind: (NSString *)kind
{
  if ([kind isEqualToString: @"wayland"])
    return [[DCWlrBackend new] autorelease];
  if ([kind isEqualToString: @"x11"])
    return [[DCXrandrBackend new] autorelease];
  /* auto: under Wayland, xrandr only sees Xwayland's virtual outputs */
  if ([self waylandSession])
    return [[DCWlrBackend new] autorelease];
  return [[DCXrandrBackend new] autorelease];
}

- (NSString *) kind { return @"?"; }
- (NSString *) title { return [self kind]; }
- (NSString *) programName { return @"true"; }
- (NSString *) programPath { return DCFindProgram([self programName]); }
- (NSString *) installHint
{
  return [NSString stringWithFormat: @"sudo apt install %@", [self programName]];
}
- (NSArray *) parse: (NSString *)text { return [NSArray array]; }
- (NSArray *) argumentsForOutputs: (NSArray *)o { return [NSArray array]; }
- (BOOL) usesScale { return NO; }
- (BOOL) supportsPrimary { return NO; }
- (BOOL) supportsMirror { return NO; }
- (BOOL) supportsFlipY { return NO; }
- (BOOL) supportsAdaptiveSync { return NO; }
- (NSArray *) queryArguments { return [NSArray array]; }

- (NSArray *) queryOutputs: (NSString **)error
{
  NSString *p = [self programPath], *outp;
  NSArray *r;
  int st;
  if (p == nil)
    {
      if (error)
        *error = [NSString stringWithFormat: @"%@ is not installed (%@).",
                    [self programName], [self installHint]];
      return nil;
    }
  outp = DCRun(p, [self queryArguments], &st, 10);
  if (st != 0)
    {
      if (error)
        *error = [NSString stringWithFormat: @"%@ failed (status %d): %@",
                    [self programName], st,
                    [outp stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]]];
      return nil;
    }
  r = [self parse: outp];
  if (r == nil && error)
    *error = [NSString stringWithFormat: @"Cannot understand the output of %@.",
                [self programName]];
  return r;
}

- (NSString *) validateOutputs: (NSArray *)outputs
{
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  int on = 0;
  while ((o = [e nextObject]) != nil)
    if (o->enabled)
      {
        on++;
        if ([self usesScale] && (o->scale < 0.25 || o->scale > 8))
          return [NSString stringWithFormat:
                    @"The scale of %@ must be between 0.25 and 8.", o->name];
      }
  if (on == 0)
    return @"At least one display must stay on.";
  return nil;
}

- (BOOL) applyOutputs: (NSArray *)outputs error: (NSString **)error
{
  NSString *p = [self programPath], *v = [self validateOutputs: outputs], *res;
  int st;
  if (v)
    {
      if (error) *error = v;
      return NO;
    }
  if (p == nil)
    {
      if (error)
        *error = [NSString stringWithFormat: @"%@ is not installed.",
                    [self programName]];
      return NO;
    }
  res = DCRun(p, [self argumentsForOutputs: outputs], &st, 20);
  if (st != 0)
    {
      if (error)
        *error = [NSString stringWithFormat: @"%@ failed (status %d):\n%@",
                    [self programName], st,
                    [res length] ? res : @"(no message)"];
      return NO;
    }
  return YES;
}
@end

/* ------------------------------------------------------------------ */

@implementation DCWlrBackend

+ (NSString *) compositorName
{
  NSDictionary *env = [[NSProcessInfo processInfo] environment];
  NSString *d;
  if ([env objectForKey: @"HYPRLAND_INSTANCE_SIGNATURE"])
    return @"Hyprland";
  if ([env objectForKey: @"SWAYSOCK"])
    return @"sway";
  if ([env objectForKey: @"NIRI_SOCKET"])
    return @"niri";
  d = [env objectForKey: @"XDG_CURRENT_DESKTOP"];
  return [d length] ? d : nil;
}

- (NSString *) kind { return @"wayland"; }
- (NSString *) programName { return @"wlr-randr"; }
- (NSString *) title
{
  NSString *c = [[self class] compositorName];
  return c ? [NSString stringWithFormat: @"Wayland (%@) · wlr-randr", c]
           : @"Wayland · wlr-randr";
}
- (NSArray *) queryArguments { return [NSArray arrayWithObject: @"--json"]; }
- (BOOL) usesScale { return YES; }
- (BOOL) supportsAdaptiveSync { return YES; }

- (NSArray *) parseJSON: (NSString *)text
{
  NSData *d = [text dataUsingEncoding: NSUTF8StringEncoding];
  id root;
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e;
  NSDictionary *od;
  NS_DURING
    root = [NSJSONSerialization JSONObjectWithData: d options: 0 error: NULL];
  NS_HANDLER
    root = nil;
  NS_ENDHANDLER
  if (![root isKindOfClass: [NSArray class]])
    return nil;
  e = [root objectEnumerator];
  while ((od = [e nextObject]) != nil)
    {
      DCOutput *o;
      NSEnumerator *me;
      NSDictionary *md;
      id v;
      if (![od isKindOfClass: [NSDictionary class]] || !str([od objectForKey: @"name"]))
        continue;
      o = [[DCOutput new] autorelease];
      o->name = [str([od objectForKey: @"name"]) copy];
      o->desc = [str([od objectForKey: @"description"]) copy];
      o->make = [str([od objectForKey: @"make"]) copy];
      o->model = [str([od objectForKey: @"model"]) copy];
      o->serial = [str([od objectForKey: @"serial"]) copy];
      v = [od objectForKey: @"physical_size"];
      if ([v isKindOfClass: [NSDictionary class]])
        {
          o->mmWidth = (int)num([v objectForKey: @"width"], 0);
          o->mmHeight = (int)num([v objectForKey: @"height"], 0);
        }
      o->enabled = num([od objectForKey: @"enabled"], 0) != 0;
      me = [[od objectForKey: @"modes"] objectEnumerator];
      while ((md = [me nextObject]) != nil)
        {
          DCMode *m;
          if (![md isKindOfClass: [NSDictionary class]])
            continue;
          m = [DCMode width: (int)num([md objectForKey: @"width"], 0)
                     height: (int)num([md objectForKey: @"height"], 0)
                    refresh: num([md objectForKey: @"refresh"], 0)];
          m->preferred = num([md objectForKey: @"preferred"], 0) != 0;
          m->current = num([md objectForKey: @"current"], 0) != 0;
          [o->modes addObject: m];
          if (m->current)
            ASSIGN(o->mode, m);
        }
      v = [od objectForKey: @"position"];
      if ([v isKindOfClass: [NSDictionary class]])
        {
          o->x = (int)num([v objectForKey: @"x"], 0);
          o->y = (int)num([v objectForKey: @"y"], 0);
        }
      if (str([od objectForKey: @"transform"]))
        [o setWlTransform: [od objectForKey: @"transform"]];
      if (num([od objectForKey: @"scale"], 0) > 0)
        o->scale = num([od objectForKey: @"scale"], 1);
      if ([(v = [od objectForKey: @"adaptive_sync"]) isKindOfClass: [NSNumber class]])
        {
          o->hasAdaptiveSync = YES;
          o->adaptiveSync = [v boolValue];
        }
      if (o->mode == nil && !o->enabled)
        ASSIGN(o->mode, [o preferredMode]);
      [r addObject: o];
    }
  return r;
}

/* wlr-randr < 0.4 has no --json; parse the human-readable listing */
- (NSArray *) parseText: (NSString *)text
{
  NSMutableArray *r = [NSMutableArray array];
  NSEnumerator *e = [[text componentsSeparatedByString: @"\n"] objectEnumerator];
  NSString *line;
  DCOutput *o = nil;
  BOOL inModes = NO;
  while ((line = [e nextObject]) != nil)
    {
      NSString *t = [line stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]];
      if ([t length] == 0)
        continue;
      if (![line hasPrefix: @" "])
        {
          NSRange q = [line rangeOfString: @" \""];
          o = [[DCOutput new] autorelease];
          o->name = [(q.location != NSNotFound ? [line substringToIndex: q.location]
                                               : t) copy];
          if (q.location != NSNotFound)
            {
              NSString *d = [line substringFromIndex: q.location + 2];
              if ([d hasSuffix: @"\""])
                d = [d substringToIndex: [d length] - 1];
              o->desc = [d copy];
            }
          [r addObject: o];
          inModes = NO;
          continue;
        }
      if (o == nil)
        continue;
      if ([t isEqualToString: @"Modes:"])
        {
          inModes = YES;
          continue;
        }
      if (inModes && [t rangeOfString: @" px"].location != NSNotFound)
        {
          int w = 0, h = 0;
          double hz = 0;
          DCMode *m;
          if (sscanf([t UTF8String], "%dx%d px, %lf Hz", &w, &h, &hz) < 2)
            continue;
          m = [DCMode width: w height: h refresh: hz];
          m->preferred = [t rangeOfString: @"preferred"].location != NSNotFound;
          m->current = [t rangeOfString: @"current"].location != NSNotFound;
          [o->modes addObject: m];
          if (m->current)
            ASSIGN(o->mode, m);
          continue;
        }
      inModes = NO;
      if ([t hasPrefix: @"Enabled:"])
        o->enabled = [t hasSuffix: @"yes"];
      else if ([t hasPrefix: @"Make:"])
        o->make = [[[t substringFromIndex: 5] stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceCharacterSet]] copy];
      else if ([t hasPrefix: @"Model:"])
        o->model = [[[t substringFromIndex: 6] stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]] copy];
      else if ([t hasPrefix: @"Position:"])
        sscanf([t UTF8String], "Position: %d,%d", &o->x, &o->y);
      else if ([t hasPrefix: @"Transform:"])
        [o setWlTransform: [[t substringFromIndex: 10] stringByTrimmingCharactersInSet:
                             [NSCharacterSet whitespaceCharacterSet]]];
      else if ([t hasPrefix: @"Scale:"])
        o->scale = [[t substringFromIndex: 6] doubleValue];
      else if ([t hasPrefix: @"Adaptive Sync:"])
        {
          o->hasAdaptiveSync = YES;
          o->adaptiveSync = [t hasSuffix: @"enabled"];
        }
    }
  {
    NSEnumerator *f = [r objectEnumerator];
    DCOutput *p;
    while ((p = [f nextObject]) != nil)
      {
        if ([p->make isEqualToString: @"(null)"]) DESTROY(p->make);
        if ([p->model isEqualToString: @"(null)"]) DESTROY(p->model);
        if (p->mode == nil)
          ASSIGN(p->mode, [p preferredMode]);
      }
  }
  return r;
}

- (NSArray *) parse: (NSString *)text
{
  NSString *t = [text stringByTrimmingCharactersInSet:
                  [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([t hasPrefix: @"["])
    return [self parseJSON: t];
  return [self parseText: text];
}

- (NSArray *) queryOutputs: (NSString **)error
{
  NSArray *r = [super queryOutputs: error];
  if (r == nil && [self programPath])
    {
      /* old wlr-randr without --json */
      int st;
      NSString *t = DCRun([self programPath], [NSArray array], &st, 10);
      if (st == 0 && (r = [self parseText: t]) != nil && error)
        *error = nil;
    }
  return r;
}

static NSString *fmtScale(double s)
{
  NSString *r = [NSString stringWithFormat: @"%.6f", s];
  while ([r hasSuffix: @"0"])
    r = [r substringToIndex: [r length] - 1];
  if ([r hasSuffix: @"."])
    r = [r substringToIndex: [r length] - 1];
  return r;
}

- (NSArray *) argumentsForOutputs: (NSArray *)outputs
{
  return [self argumentsForOutputs: outputs listedIn: nil];
}

/* the compositor only takes --mode for modes it lists right now (a saved
 * layout may name a mode that has since gone); anything else is sent as
 * --custom-mode.  fresh = a current query, nil = trust the outputs' lists */
- (BOOL) applyOutputs: (NSArray *)outputs error: (NSString **)error
{
  NSString *p = [self programPath], *v = [self validateOutputs: outputs], *res;
  NSArray *fresh;
  int st;
  if (v || p == nil)
    return [super applyOutputs: outputs error: error];
  fresh = [self queryOutputs: NULL];
  res = DCRun(p, [self argumentsForOutputs: outputs listedIn: fresh], &st, 20);
  if (st != 0)
    {
      if (error)
        *error = [NSString stringWithFormat: @"wlr-randr failed (status %d):\n%@", st,
                    [res length] ? res : @"(no message)"];
      return NO;
    }
  return YES;
}

- (NSArray *) argumentsForOutputs: (NSArray *)outputs listedIn: (NSArray *)fresh
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  /* disable first, then enable: frees CRTCs/bandwidth */
  while ((o = [e nextObject]) != nil)
    if (!o->enabled)
      [a addObjectsFromArray: [NSArray arrayWithObjects:
                                 @"--output", o->name, @"--off", nil]];
  e = [outputs objectEnumerator];
  while ((o = [e nextObject]) != nil)
    {
      DCMode *m;
      BOOL listed = NO;
      NSEnumerator *f;
      DCMode *n;
      if (!o->enabled)
        continue;
      m = o->mode ? o->mode : [o preferredMode];
      [a addObject: @"--output"];
      [a addObject: o->name];
      [a addObject: @"--on"];
      if (m)
        {
          {
            DCOutput *now = fresh ? DCFindOutput(fresh, o->name) : o;
            f = [now->modes objectEnumerator];
          }
          while ((n = [f nextObject]) != nil)
            if ([n isEqualToMode: m] && !n->remembered)
              listed = YES;
          [a addObject: listed ? @"--mode" : @"--custom-mode"];
          if (m->refresh > 0)
            [a addObject: [NSString stringWithFormat: @"%dx%d@%.3fHz",
                             m->width, m->height, m->refresh]];
          else
            [a addObject: [NSString stringWithFormat: @"%dx%d",
                             m->width, m->height]];
        }
      [a addObject: @"--pos"];
      [a addObject: [NSString stringWithFormat: @"%d,%d", o->x, o->y]];
      [a addObject: @"--transform"];
      [a addObject: [o wlTransform]];
      [a addObject: @"--scale"];
      [a addObject: fmtScale(o->scale)];
      if (o->hasAdaptiveSync)
        {
          [a addObject: @"--adaptive-sync"];
          [a addObject: o->adaptiveSync ? @"enabled" : @"disabled"];
        }
    }
  return a;
}
@end

/* ------------------------------------------------------------------ */

@implementation DCXrandrBackend

- (NSString *) kind { return @"x11"; }
- (NSString *) programName { return @"xrandr"; }
- (NSString *) installHint { return @"sudo apt install x11-xserver-utils"; }
- (NSString *) title
{
  NSString *d = [[[NSProcessInfo processInfo] environment] objectForKey: @"DISPLAY"];
  if (xwayland)
    return [NSString stringWithFormat:
              @"X11 %@ · xrandr (Xwayland: changes are not passed to the "
              @"compositor, use the Wayland backend)", d ? d : @""];
  return [NSString stringWithFormat: @"X11 %@ · xrandr", d ? d : @""];
}
- (NSArray *) queryArguments { return [NSArray arrayWithObject: @"--verbose"]; }
- (BOOL) isXwayland { return xwayland; }
- (BOOL) supportsPrimary { return YES; }
- (BOOL) supportsMirror { return YES; }
- (BOOL) supportsFlipY { return YES; }

static NSData *hexData(NSString *hex)
{
  NSMutableData *d = [NSMutableData data];
  const char *s = [hex UTF8String];
  while (s[0] && s[1])
    {
      unsigned v;
      char b[3] = { s[0], s[1], 0 };
      unsigned char c;
      if (sscanf(b, "%2x", &v) != 1)
        break;
      c = v;
      [d appendBytes: &c length: 1];
      s += 2;
    }
  return d;
}

static NSString *edidDescriptor(NSString *hex, unsigned char tag)
{
  NSData *d = hexData(hex);
  const unsigned char *b = [d bytes];
  int i;
  if ([d length] < 128)
    return nil;
  for (i = 54; i <= 108; i += 18)
    if (b[i] == 0 && b[i + 1] == 0 && b[i + 3] == tag)
      {
        char txt[14];
        int j;
        memcpy(txt, b + i + 5, 13);
        txt[13] = 0;
        for (j = 0; j < 13; j++)
          if (txt[j] == '\n' || txt[j] == 0)
            {
              txt[j] = 0;
              break;
            }
        return [[NSString stringWithCString: txt encoding: NSISOLatin1StringEncoding]
                 stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
      }
  return nil;
}

+ (NSString *) edidMonitorName: (NSString *)hex
{
  return edidDescriptor(hex, 0xFC);
}

+ (NSString *) edidManufacturer: (NSString *)hex
{
  NSData *d = hexData(hex);
  const unsigned char *b = [d bytes];
  unsigned v;
  if ([d length] < 10)
    return nil;
  v = (b[8] << 8) | b[9];
  return [NSString stringWithFormat: @"%c%c%c", '@' + ((v >> 10) & 31),
            '@' + ((v >> 5) & 31), '@' + (v & 31)];
}

- (NSArray *) parse: (NSString *)text
{
  NSMutableArray *r = [NSMutableArray array];
  NSArray *lines = [text componentsSeparatedByString: @"\n"];
  NSEnumerator *e = [lines objectEnumerator];
  NSString *line;
  DCOutput *o = nil;
  DCMode *m = nil;
  NSMutableString *edid = nil;
  NSString *curXid = nil;
  BOOL sawScreen = NO;

  xwayland = [text rangeOfString: @"RANDR Emulation"].location != NSNotFound;
  while ((line = [e nextObject]) != nil)
    {
      NSString *t = [line stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]];
      if ([line hasPrefix: @"Screen "])
        {
          sawScreen = YES;
          continue;
        }
      if ([line length] && ![line hasPrefix: @" "] && ![line hasPrefix: @"\t"])
        {
          /* NAME connected|disconnected [primary] [WxH+X+Y [(0xID)]] [rot] [refl] (...) [mmW x mmH] */
          NSArray *w = [line componentsSeparatedByString: @" "];
          NSScanner *sc;
          NSString *rest;
          int i;
          if ([w count] < 2)
            continue;
          if (edid && o)
            {
              o->model = [[DCXrandrBackend edidMonitorName: edid] copy];
              o->make = [[DCXrandrBackend edidManufacturer: edid] copy];
            }
          DESTROY(edid);
          m = nil;
          o = [[DCOutput new] autorelease];
          o->name = [[w objectAtIndex: 0] copy];
          o->connected = [[w objectAtIndex: 1] isEqualToString: @"connected"];
          o->enabled = NO;
          curXid = nil;
          for (i = 2; i < (int)[w count]; i++)
            {
              NSString *tok = [w objectAtIndex: i];
              int gw, gh, gx, gy;
              if ([tok isEqualToString: @"primary"])
                o->primary = YES;
              else if (sscanf([tok UTF8String], "%dx%d+%d+%d", &gw, &gh, &gx, &gy) == 4)
                {
                  o->enabled = YES;
                  o->x = gx;
                  o->y = gy;
                }
              else if ([tok hasPrefix: @"(0x"] && [tok hasSuffix: @")"])
                curXid = [tok substringWithRange: NSMakeRange(1, [tok length] - 2)];
              else if ([tok hasPrefix: @"("])
                break;
              else if ([tok isEqualToString: @"left"])
                o->rotation = 90;
              else if ([tok isEqualToString: @"inverted"])
                o->rotation = 180;
              else if ([tok isEqualToString: @"right"])
                o->rotation = 270;
              else if ([tok isEqualToString: @"X"])
                o->flipX = YES;
              else if ([tok isEqualToString: @"Y"])
                o->flipY = YES;
            }
          /* physical size after the capability list */
          rest = [line substringFromIndex: [line rangeOfString: @")" options:
                    NSBackwardsSearch].location == NSNotFound ? 0 :
                    [line rangeOfString: @")" options: NSBackwardsSearch].location + 1];
          sc = [NSScanner scannerWithString: rest];
          [sc scanInt: &o->mmWidth];
          [sc scanString: @"mm" intoString: NULL];
          [sc scanString: @"x" intoString: NULL];
          [sc scanInt: &o->mmHeight];
          if (curXid)
            {
              /* placeholder: marks the current mode until the mode list */
              DCMode *ph = [DCMode width: 0 height: 0 refresh: 0];
              ph->xid = [curXid copy];
              [o->modes addObject: ph];
            }
          [r addObject: o];
          continue;
        }
      if (o == nil)
        continue;
      if (edid)
        {
          if ([t length] && [[t stringByTrimmingCharactersInSet:
                [NSCharacterSet characterSetWithCharactersInString:
                  @"0123456789abcdefABCDEF"]] length] == 0)
            {
              [edid appendString: t];
              continue;
            }
          o->model = [[DCXrandrBackend edidMonitorName: edid] copy];
          o->make = [[DCXrandrBackend edidManufacturer: edid] copy];
          DESTROY(edid);
        }
      if ([t hasPrefix: @"EDID:"])
        {
          edid = [NSMutableString new];
          continue;
        }
      if ([t hasPrefix: @"Gamma:"])
        {
          sscanf([t UTF8String], "Gamma: %lf:%lf:%lf",
                 &o->xGamma[0], &o->xGamma[1], &o->xGamma[2]);
          continue;
        }
      if ([t hasPrefix: @"Brightness:"])
        {
          o->xBrightness = [[t substringFromIndex: 11] doubleValue];
          continue;
        }
      if ([t hasPrefix: @"h:"] && m)
        {
          sscanf([t UTF8String], "h: width %d", &m->width);
          continue;
        }
      if ([t hasPrefix: @"v:"] && m)
        {
          NSRange c = [t rangeOfString: @"clock" options: NSBackwardsSearch];
          sscanf([t UTF8String], "v: height %d", &m->height);
          if (c.location != NSNotFound)
            m->refresh = [[t substringFromIndex: NSMaxRange(c)] doubleValue];
          continue;
        }
      /* mode line: "  1920x1080 (0x46) 138.700MHz +HSync -VSync *current +preferred" */
      {
        NSRange p = [t rangeOfString: @" (0x"];
        if (p.location != NSNotFound && [line hasPrefix: @"  "]
            && [t rangeOfString: @"MHz"].location != NSNotFound)
          {
            NSRange q = [t rangeOfString: @")" options: 0
                                   range: NSMakeRange(p.location, [t length] - p.location)];
            NSString *xid = [t substringWithRange:
                              NSMakeRange(p.location + 2, q.location - p.location - 2)];
            DCMode *placeholder = nil;
            NSEnumerator *f = [o->modes objectEnumerator];
            DCMode *n;
            m = [[DCMode new] autorelease];
            m->name = [[t substringToIndex: p.location] copy];
            m->xid = [xid copy];
            sscanf([m->name UTF8String], "%dx%d", &m->width, &m->height);
            m->current = [t rangeOfString: @"*current"].location != NSNotFound;
            m->preferred = [t rangeOfString: @"+preferred"].location != NSNotFound;
            while ((n = [f nextObject]) != nil)
              if (n->width == 0 && [n->xid isEqualToString: xid])
                placeholder = n;
            if (placeholder)
              {
                [o->modes removeObject: placeholder];
                m->current = YES;
              }
            [o->modes addObject: m];
            if (m->current && o->enabled)
              ASSIGN(o->mode, m);
          }
      }
    }
  if (edid && o)
    {
      o->model = [[DCXrandrBackend edidMonitorName: edid] copy];
      o->make = [[DCXrandrBackend edidManufacturer: edid] copy];
      DESTROY(edid);
    }
  if (!sawScreen)
    return nil;

  /* drop placeholders, pick defaults, hide disconnected outputs without modes */
  {
    NSMutableArray *keep = [NSMutableArray array];
    NSEnumerator *f = [r objectEnumerator];
    DCOutput *p;
    while ((p = [f nextObject]) != nil)
      {
        NSEnumerator *g = [[[p->modes copy] autorelease] objectEnumerator];
        DCMode *n;
        while ((n = [g nextObject]) != nil)
          if (n->width == 0)
            [p->modes removeObject: n];
        if (p->mode == nil)
          ASSIGN(p->mode, [p preferredMode]);
        if (!p->connected && !p->enabled)
          continue;
        [keep addObject: p];
      }
    r = keep;
  }
  /* detect mirrors: same position and size as an earlier enabled output */
  {
    int i, j;
    for (i = 0; i < (int)[r count]; i++)
      {
        DCOutput *a = [r objectAtIndex: i];
        if (!a->enabled)
          continue;
        for (j = 0; j < i; j++)
          {
            DCOutput *b = [r objectAtIndex: j];
            if (b->enabled && b->mirrorOf == nil && b->x == a->x && b->y == a->y
                && NSEqualSizes([a pixelSize], [b pixelSize]))
              {
                a->mirrorOf = [b->name copy];
                break;
              }
          }
      }
  }
  return r;
}

static NSString *xrandrRotation(int r)
{
  switch (r)
    {
    case 90: return @"left";
    case 180: return @"inverted";
    case 270: return @"right";
    default: return @"normal";
    }
}

- (NSArray *) argumentsForOutputs: (NSArray *)outputs
{
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [outputs objectEnumerator];
  DCOutput *o;
  BOOL anyPrimary = NO;
  while ((o = [e nextObject]) != nil)
    if (!o->enabled)
      [a addObjectsFromArray: [NSArray arrayWithObjects:
                                 @"--output", o->name, @"--off", nil]];
    else if (o->primary)
      anyPrimary = YES;
  e = [outputs objectEnumerator];
  while ((o = [e nextObject]) != nil)
    {
      DCMode *m;
      DCOutput *src;
      if (!o->enabled)
        continue;
      m = o->mode ? o->mode : [o preferredMode];
      [a addObject: @"--output"];
      [a addObject: o->name];
      if (m)
        {
          [a addObject: @"--mode"];
          [a addObject: m->name ? m->name
                     : [NSString stringWithFormat: @"%dx%d", m->width, m->height]];
          if (m->refresh > 0)
            {
              [a addObject: @"--rate"];
              [a addObject: [NSString stringWithFormat: @"%.2f", m->refresh]];
            }
        }
      else
        [a addObject: @"--auto"];
      src = o->mirrorOf ? DCFindOutput(outputs, o->mirrorOf) : nil;
      if (src && src->enabled)
        {
          [a addObject: @"--same-as"];
          [a addObject: src->name];
        }
      else
        {
          [a addObject: @"--pos"];
          [a addObject: [NSString stringWithFormat: @"%dx%d", o->x, o->y]];
        }
      [a addObject: @"--rotate"];
      [a addObject: xrandrRotation(o->rotation)];
      [a addObject: @"--reflect"];
      [a addObject: o->flipX ? (o->flipY ? @"xy" : @"x") : (o->flipY ? @"y" : @"normal")];
      if (o->primary)
        [a addObject: @"--primary"];
    }
  if (!anyPrimary)
    [a addObject: @"--noprimary"];
  return a;
}

- (NSString *) validateOutputs: (NSArray *)outputs
{
  NSString *v = [super validateOutputs: outputs];
  NSEnumerator *e;
  DCOutput *o;
  if (v)
    return v;
  e = [outputs objectEnumerator];
  while ((o = [e nextObject]) != nil)
    if (o->enabled && (o->x < 0 || o->y < 0) && o->mirrorOf == nil)
      return @"X11 positions cannot be negative.";
  return nil;
}
@end
