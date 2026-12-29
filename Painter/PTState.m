/* PTState.m */
#import "PTState.h"
#import "PTPaint.h"

NSString *PTStateChangedNotification = @"PTStateChangedNotification";
NSString *PTPaletteChangedNotification = @"PTPaletteChangedNotification";

NSString *PTToolName(int t)
{
  static NSString *n[] = { @"Pencil", @"Brush", @"Eraser", @"Airbrush",
    @"Line", @"Rectangle", @"Ellipse", @"Fill", @"Gradient",
    @"Color Picker", @"Select", @"Move", @"Hand", @"Zoom" };
  return (t >= 0 && t < PTToolCount) ? n[t] : @"";
}

NSString *PTToolKey(int t)
{
  static NSString *k[] = { @"n", @"b", @"e", @"a", @"l", @"r", @"o", @"f",
    @"g", @"i", @"s", @"v", @"h", @"z" };
  return (t >= 0 && t < PTToolCount) ? k[t] : @"";
}

NSColor *PTColorFromPixel(PTPixel p)
{
  return [NSColor colorWithCalibratedRed: PTR(p) / 255.0 green: PTG(p) / 255.0
                                    blue: PTB(p) / 255.0 alpha: PTA(p) / 255.0];
}

PTPixel PTPixelFromColor(NSColor *c)
{
  NSColor *rgb = [c colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  if (rgb == nil)
    rgb = [c colorUsingColorSpaceName: NSDeviceRGBColorSpace];
  if (rgb == nil)
    return 0xff000000u;
  return PTMakePixel((int)lround([rgb redComponent] * 255),
                     (int)lround([rgb greenComponent] * 255),
                     (int)lround([rgb blueComponent] * 255),
                     (int)lround([rgb alphaComponent] * 255));
}

PTPixel PTPixelFromHex(NSString *s)
{
  unsigned v = 0;
  NSScanner *sc;
  s = [s stringByTrimmingCharactersInSet:
           [NSCharacterSet whitespaceCharacterSet]];
  if ([s hasPrefix: @"#"])
    s = [s substringFromIndex: 1];
  sc = [NSScanner scannerWithString: s];
  if (![sc scanHexInt: &v])
    return 0xff000000u;
  if ([s length] <= 6)
    return PTMakePixel(v >> 16, v >> 8, v, 255);
  return PTMakePixel(v >> 24, v >> 16, v >> 8, v);
}

static void hsl(double h, double s, double l, int *r, int *g, int *b)
{
  double c = (1 - fabs(2 * l - 1)) * s, hp = h * 6, x = c * (1 - fabs(fmod(hp, 2) - 1));
  double m = l - c / 2, rr = 0, gg = 0, bb = 0;
  if (hp < 1)      { rr = c; gg = x; }
  else if (hp < 2) { rr = x; gg = c; }
  else if (hp < 3) { gg = c; bb = x; }
  else if (hp < 4) { gg = x; bb = c; }
  else if (hp < 5) { rr = x; bb = c; }
  else             { rr = c; bb = x; }
  *r = (int)lround((rr + m) * 255);
  *g = (int)lround((gg + m) * 255);
  *b = (int)lround((bb + m) * 255);
}

static const unsigned ega[16] = {
  0x000000, 0x0000AA, 0x00AA00, 0x00AAAA, 0xAA0000, 0xAA00AA, 0xAA5500, 0xAAAAAA,
  0x555555, 0x5555FF, 0x55FF55, 0x55FFFF, 0xFF5555, 0xFF55FF, 0xFFFF55, 0xFFFFFF
};

static PTState *sharedState = nil;

@implementation PTState

+ (PTState *) shared
{
  if (sharedState == nil)
    sharedState = [PTState new];
  return sharedState;
}

- (id) init
{
  if ((self = [super init]))
    {
      NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
      NSArray *pal = [d arrayForKey: @"PTPalette"];
      tool = PTToolPencil;
      fg = 0xff000000u;
      bg = 0xffffffffu;
      size = 1;
      shape = PTShapeRound;
      opacity = 100;
      tolerance = 0;
      contiguous = YES;
      sprayDensity = 12;
      paletteMark = -1;
      if ([d objectForKey: @"PTTool"])
        {
          tool = [d integerForKey: @"PTTool"];
          if (tool < 0 || tool >= PTToolCount) tool = PTToolPencil;
          size = MAX(1, MIN(64, [d integerForKey: @"PTSize"]));
          shape = [d integerForKey: @"PTShape"];
          if (shape == PTShapeCustom) shape = PTShapeRound;
          opacity = MAX(1, MIN(100, [d integerForKey: @"PTOpacity"]));
          fade = MAX(0, MIN(100, [d integerForKey: @"PTFade"]));
          filled = [d boolForKey: @"PTFilled"];
          tolerance = [d integerForKey: @"PTTolerance"];
          contiguous = [d boolForKey: @"PTContiguous"];
          sampleMerged = [d boolForKey: @"PTSampleMerged"];
          mirror = [d integerForKey: @"PTMirror"] & 3;
          sprayDensity = MAX(1, [d integerForKey: @"PTSprayDensity"]);
          gradientDithered = [d boolForKey: @"PTGradientDithered"];
          gradientRadial = [d boolForKey: @"PTGradientRadial"];
          if ([d stringForKey: @"PTFG"]) fg = PTPixelFromHex([d stringForKey: @"PTFG"]);
          if ([d stringForKey: @"PTBG"]) bg = PTPixelFromHex([d stringForKey: @"PTBG"]);
        }
      if ([pal count] > 0)
        {
          int i;
          paletteCount = MIN(256, (int)[pal count]);
          for (i = 0; i < paletteCount; i++)
            palette[i] = PTPixelFromHex([pal objectAtIndex: i]);
        }
      else
        [self loadPreset: @"Painter 256"];
    }
  return self;
}

- (void) save
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableArray *pal = [NSMutableArray array];
  int i;
  [d setInteger: tool forKey: @"PTTool"];
  [d setInteger: size forKey: @"PTSize"];
  [d setInteger: shape forKey: @"PTShape"];
  [d setInteger: opacity forKey: @"PTOpacity"];
  [d setInteger: fade forKey: @"PTFade"];
  [d setBool: filled forKey: @"PTFilled"];
  [d setInteger: tolerance forKey: @"PTTolerance"];
  [d setBool: contiguous forKey: @"PTContiguous"];
  [d setBool: sampleMerged forKey: @"PTSampleMerged"];
  [d setInteger: mirror forKey: @"PTMirror"];
  [d setInteger: sprayDensity forKey: @"PTSprayDensity"];
  [d setBool: gradientDithered forKey: @"PTGradientDithered"];
  [d setBool: gradientRadial forKey: @"PTGradientRadial"];
  [d setObject: PTHexForPixel(fg) forKey: @"PTFG"];
  [d setObject: PTHexForPixel(bg) forKey: @"PTBG"];
  for (i = 0; i < paletteCount; i++)
    [pal addObject: PTHexForPixel(palette[i])];
  [d setObject: pal forKey: @"PTPalette"];
}

- (void) changed
{
  [[NSNotificationCenter defaultCenter]
    postNotificationName: PTStateChangedNotification object: self];
  [self save];
}

- (void) paletteChanged
{
  [[NSNotificationCenter defaultCenter]
    postNotificationName: PTPaletteChangedNotification object: self];
  [self changed];
}

- (void) setTool: (int)t
{
  if (t < 0 || t >= PTToolCount)
    return;
  tool = t;
  [self changed];
}

- (void) setFG: (PTPixel)p { fg = p; [self changed]; }
- (void) setBG: (PTPixel)p { bg = p; [self changed]; }

- (void) swapColors
{
  PTPixel t = fg;
  fg = bg;
  bg = t;
  [self changed];
}

- (void) setCustomBrush: (PTLayer *)l
{
  ASSIGN(customBrush, l);
  shape = l ? PTShapeCustom : PTShapeRound;
  [self changed];
}

- (int) nearestPaletteIndex: (PTPixel)p
{
  int i, best = 0, bd = INT_MAX;
  for (i = 0; i < paletteCount; i++)
    {
      PTPixel q = palette[i];
      int dr = PTR(p) - PTR(q), dg = PTG(p) - PTG(q), db = PTB(p) - PTB(q);
      int d = 3 * dr * dr + 4 * dg * dg + 2 * db * db;
      if (d < bd)
        {
          bd = d;
          best = i;
          if (d == 0) break;
        }
    }
  return best;
}

- (void) setPalette: (const PTPixel *)p count: (int)n
{
  paletteCount = MAX(1, MIN(256, n));
  memcpy(palette, p, sizeof(PTPixel) * paletteCount);
  paletteMark = -1;
  [self paletteChanged];
}

- (NSArray *) presetNames
{
  return [NSArray arrayWithObjects: @"Painter 256", @"EGA 16", @"Greyscale 16",
                  @"Greyscale 256", @"Web-safe 216", @"RGB 3-3-2",
                  @"Green LCD 4", @"Black & White", nil];
}

- (void) loadPreset: (NSString *)name
{
  PTPixel p[256];
  int n = 0, i, j, k, r, g, b;

  if ([name isEqual: @"EGA 16"])
    for (i = 0; i < 16; i++)
      p[n++] = PTMakePixel(ega[i] >> 16, ega[i] >> 8, ega[i], 255);
  else if ([name isEqual: @"Greyscale 16"])
    for (i = 0; i < 16; i++)
      p[n++] = PTMakePixel(i * 17, i * 17, i * 17, 255);
  else if ([name isEqual: @"Greyscale 256"])
    for (i = 0; i < 256; i++)
      p[n++] = PTMakePixel(i, i, i, 255);
  else if ([name isEqual: @"Web-safe 216"])
    {
      for (i = 0; i < 6; i++)
        for (j = 0; j < 6; j++)
          for (k = 0; k < 6; k++)
            p[n++] = PTMakePixel(i * 51, j * 51, k * 51, 255);
    }
  else if ([name isEqual: @"RGB 3-3-2"])
    for (i = 0; i < 256; i++)
      p[n++] = PTMakePixel(((i >> 5) & 7) * 255 / 7, ((i >> 2) & 7) * 255 / 7,
                           (i & 3) * 85, 255);
  else if ([name isEqual: @"Green LCD 4"])
    {
      p[n++] = PTMakePixel(0x14, 0x2b, 0x14, 255);
      p[n++] = PTMakePixel(0x3c, 0x6b, 0x34, 255);
      p[n++] = PTMakePixel(0x86, 0xa8, 0x4a, 255);
      p[n++] = PTMakePixel(0xc8, 0xd8, 0x8c, 255);
    }
  else if ([name isEqual: @"Black & White"])
    {
      p[n++] = 0xff000000u;
      p[n++] = 0xffffffffu;
    }
  else
    {
      /* Painter 256: EGA, a grey ramp, then 14 hue ramps of 16 shades,
       * one ramp per row of the 16-wide palette grid */
      for (i = 0; i < 16; i++)
        p[n++] = PTMakePixel(ega[i] >> 16, ega[i] >> 8, ega[i], 255);
      for (i = 0; i < 16; i++)
        p[n++] = PTMakePixel(i * 17, i * 17, i * 17, 255);
      for (j = 0; j < 14; j++)
        for (i = 0; i < 16; i++)
          {
            double h = j / 14.0, l = 0.06 + i * (0.88 / 15.0);
            double s = (j % 2) ? 0.55 : 0.8;
            hsl(h, s, l, &r, &g, &b);
            p[n++] = PTMakePixel(r, g, b, 255);
          }
    }
  [self setPalette: p count: n];
}

- (NSString *) gplString: (NSString *)name
{
  NSMutableString *s = [NSMutableString stringWithFormat:
    @"GIMP Palette\nName: %@\nColumns: 16\n#\n", name];
  int i;
  for (i = 0; i < paletteCount; i++)
    [s appendFormat: @"%3d %3d %3d\tIndex %d\n", PTR(palette[i]),
       PTG(palette[i]), PTB(palette[i]), i];
  return s;
}

- (BOOL) loadGPLString: (NSString *)s
{
  NSArray *lines = [s componentsSeparatedByString: @"\n"];
  NSEnumerator *e = [lines objectEnumerator];
  NSString *l;
  PTPixel p[256];
  int n = 0;
  BOOL hex = ![s hasPrefix: @"GIMP Palette"];
  while ((l = [e nextObject]) && n < 256)
    {
      int r, g, b;
      l = [l stringByTrimmingCharactersInSet:
               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
      if ([l length] == 0 || ([l hasPrefix: @"#"] && !hex))
        continue;
      if (hex)
        {
          /* plain list of hex colours (one per line) */
          if ([l hasPrefix: @";"]) continue;
          p[n++] = PTPixelFromHex(l) | 0xff000000u;
          continue;
        }
      if (sscanf([l UTF8String], "%d %d %d", &r, &g, &b) == 3)
        p[n++] = PTMakePixel(r, g, b, 255);
    }
  if (n == 0)
    return NO;
  [self setPalette: p count: n];
  return YES;
}

@end
