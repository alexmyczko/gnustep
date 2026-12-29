/* PTFilterInspector.m */
#import "PTFilterInspector.h"
#import "PTFilters.h"
#import "PTState.h"
#import "PTDocument.h"

enum { KNone = 0, KSlider, KCheck, KPopup };

typedef struct {
  int kind;
  const char *name;
  int min, max, def;
  const char *items;   /* popup items, comma separated */
} PTParamSpec;

typedef struct {
  const char *name;
  PTParamSpec p[3];
  int demo[3];         /* parameters used for the thumbnail */
} PTFilterSpec;

static const PTFilterSpec specs[PTFilterCountID] = {
  { "Invert", {{0}}, {0} },
  { "Desaturate", {{0}}, {0} },
  { "Brightness / Contrast",
    {{KSlider, "Brightness", -100, 100, 0, 0}, {KSlider, "Contrast", -100, 100, 0, 0}},
    {35, 45, 0} },
  { "Hue / Saturation",
    {{KSlider, "Hue", -180, 180, 0, 0}, {KSlider, "Saturation", -100, 100, 0, 0},
     {KSlider, "Lightness", -100, 100, 0, 0}},
    {120, 20, 0} },
  { "Posterize", {{KSlider, "Levels", 2, 64, 4, 0}}, {3, 0, 0} },
  { "Threshold", {{KSlider, "Level", 0, 255, 128, 0}}, {128, 0, 0} },
  { "Blur", {{KSlider, "Radius", 1, 20, 1, 0}}, {2, 0, 0} },
  { "Sharpen", {{KSlider, "Amount %", 1, 300, 50, 0}}, {200, 0, 0} },
  { "Pixelate", {{KSlider, "Block size", 2, 64, 4, 0}}, {7, 0, 0} },
  { "Outline (foreground colour)", {{KCheck, "Include diagonals", 0, 1, 0, 0}}, {1, 0, 0} },
  { "Add Noise",
    {{KSlider, "Amount", 1, 255, 24, 0}, {KCheck, "Monochrome", 0, 1, 0, 0}},
    {70, 0, 0} },
  { "Reduce to Palette",
    {{KPopup, "Dithering", 0, 2, 0, "None,Floyd-Steinberg,Ordered (Bayer)"}},
    {1, 0, 0} },
  { "Replace Foreground with Background",
    {{KSlider, "Tolerance", 0, 255, 0, 0}}, {40, 0, 0} },
};

NSString *PTFilterName(int f)
{
  return (f >= 0 && f < PTFilterCountID)
    ? [NSString stringWithUTF8String: specs[f].name] : @"";
}

void PTRunFilter(int f, const int *p, PTLayer *l, PTRect r)
{
  PTState *st = [PTState shared];
  switch (f)
    {
    case PTFilterInvertID: PTFilterInvert(l, r); break;
    case PTFilterDesaturateID: PTFilterDesaturate(l, r); break;
    case PTFilterBrightnessID: PTFilterBrightnessContrast(l, r, p[0], p[1]); break;
    case PTFilterHueID: PTFilterHueSaturation(l, r, p[0], p[1], p[2]); break;
    case PTFilterPosterizeID: PTFilterPosterize(l, r, p[0]); break;
    case PTFilterThresholdID: PTFilterThreshold(l, r, p[0], st->fg, st->bg); break;
    case PTFilterBlurID: PTFilterBlur(l, r, p[0]); break;
    case PTFilterSharpenID: PTFilterSharpen(l, r, p[0]); break;
    case PTFilterPixelateID: PTFilterPixelate(l, r, p[0]); break;
    case PTFilterOutlineID: PTFilterOutline(l, r, st->fg, p[0]); break;
    case PTFilterNoiseID: PTFilterNoise(l, r, p[0], p[1]); break;
    case PTFilterReduceID:
      PTFilterReduceToPalette(l, r, st->palette, st->paletteCount, p[0]);
      break;
    case PTFilterReplaceID: PTFilterReplaceColor(l, r, st->fg, st->bg, p[0]); break;
    }
}

/* a colourful swatch with a transparent margin and a dark disc */
static PTLayer *sampleLayer(int n)
{
  PTLayer *l = [[[PTLayer alloc] initWithWidth: n height: n] autorelease];
  PTPixel *p = [l pixels];
  int x, y, m = 6;
  for (y = m; y < n - m; y++)
    for (x = m; x < n - m; x++)
      {
        double h = (double)(x - m) / (n - 2 * m), v = (double)(y - m) / (n - 2 * m);
        double dx = x - n / 2.0, dy = y - n / 2.0;
        int r = (int)(255 * fabs(sin(h * M_PI)));
        int g = (int)(255 * fabs(sin(h * M_PI + 2.1)));
        int b = (int)(255 * fabs(sin(h * M_PI + 4.2)));
        r = r * (1 - v * 0.6); g = g * (1 - v * 0.6); b = b * (1 - v * 0.6);
        if (dx * dx + dy * dy < (n / 6.0) * (n / 6.0))
          r = 40, g = 30, b = 60;
        p[y * n + x] = PTMakePixel(r, g, b, 255);
      }
  return l;
}

static NSImage *imageForLayer(PTLayer *l)
{
  int w = [l width], h = [l height], i;
  NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
    initWithBitmapDataPlanes: NULL pixelsWide: w pixelsHigh: h bitsPerSample: 8
             samplesPerPixel: 3 hasAlpha: NO isPlanar: NO
              colorSpaceName: NSDeviceRGBColorSpace bytesPerRow: w * 3
                bitsPerPixel: 24] autorelease];
  unsigned char *o = [rep bitmapData];
  PTPixel *p = [l pixels];
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(w, h)] autorelease];
  for (i = 0; i < w * h; i++)
    {
      PTPixel q = PTBlendOver(PTMakePixel(170, 170, 170, 255), p[i], 255);
      o[i * 3] = PTR(q); o[i * 3 + 1] = PTG(q); o[i * 3 + 2] = PTB(q);
    }
  [img addRepresentation: rep];
  return img;
}

static PTFilterInspector *shared = nil;

@implementation PTFilterInspector

+ (PTFilterInspector *) shared
{
  if (shared == nil)
    shared = [PTFilterInspector new];
  return shared;
}

- (NSPanel *) panel { return panel; }
- (int) currentFilter { return current < 0 ? PTFilterBrightnessID : current; }

static NSTextField *mkLabel(NSView *v, NSRect f, NSString *s)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: f] autorelease];
  [t setStringValue: s];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: 11]];
  [v addSubview: t];
  return t;
}

- (id) init
{
  if ((self = [super init]))
    {
      NSRect scr = [[NSScreen mainScreen] visibleFrame];
      int W = 470, H = 312, i, y;
      NSView *cv;
      NSScrollView *sv;
      NSButtonCell *proto = [[[NSButtonCell alloc] init] autorelease];
      NSButton *b;
      NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
      PTLayer *sample = sampleLayer(56);

      panel = [[NSPanel alloc] initWithContentRect:
                 NSMakeRect(NSMidX(scr) - W / 2 + 100, scr.origin.y + 30, W, H)
                                         styleMask: NSTitledWindowMask
                                                    | NSClosableWindowMask
                                                    | NSUtilityWindowMask
                                           backing: NSBackingStoreBuffered defer: NO];
      [panel setTitle: @"Filter Inspector"];
      [panel setFloatingPanel: YES];
      [panel setBecomesKeyOnlyIfNeeded: YES];
      [panel setFrameAutosaveName: @"PainterFilterInspector"];
      [panel setDelegate: self];
      cv = [panel contentView];

      [proto setButtonType: NSPushOnPushOffButton];
      [proto setImagePosition: NSImageOnly];
      [proto setTitle: @""];
      sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(4, H - 92, W - 8, 88)]
             autorelease];
      [sv setHasHorizontalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      strip = [[[NSMatrix alloc] initWithFrame: NSMakeRect(0, 0, PTFilterCountID * 66, 64)
                                          mode: NSRadioModeMatrix prototype: proto
                                  numberOfRows: 1 numberOfColumns: PTFilterCountID]
                autorelease];
      [strip setCellSize: NSMakeSize(64, 64)];
      [strip setIntercellSpacing: NSMakeSize(2, 0)];
      for (i = 0; i < PTFilterCountID; i++)
        {
          NSButtonCell *c = [strip cellAtRow: 0 column: i];
          PTLayer *t = [[sample copy] autorelease];
          if (i == PTFilterReplaceID)
            PTFilterReplaceColor(t, PTMakeRect(0, 0, 56, 56), PTMakePixel(40, 30, 60, 255),
                                 PTMakePixel(250, 230, 40, 255), 0);
          else if (i == PTFilterThresholdID)
            PTFilterThreshold(t, PTMakeRect(0, 0, 56, 56), 128, 0xff000000u, 0xffffffffu);
          else if (i == PTFilterOutlineID)
            PTFilterOutline(t, PTMakeRect(0, 0, 56, 56), 0xff0000ffu, YES);
          else
            PTRunFilter(i, specs[i].demo, t, PTMakeRect(0, 0, 56, 56));
          [c setImage: imageForLayer(t)];
          [c setTag: i];
          [strip setToolTip: PTFilterName(i) forCell: c];
        }
      [strip sizeToCells];
      [strip setTarget: self];
      [strip setAction: @selector(filterClicked:)];
      [sv setDocumentView: strip];
      [cv addSubview: sv];

      y = H - 118;
      title = mkLabel(cv, NSMakeRect(10, y, 290, 20), @"");
      [title setFont: [NSFont boldSystemFontOfSize: 13]];
      scope = mkLabel(cv, NSMakeRect(300, y, W - 310, 20), @"");
      [scope setAlignment: NSRightTextAlignment];
      [scope setTextColor: [NSColor darkGrayColor]];
      for (i = 0; i < 3; i++)
        {
          y -= 28;
          labels[i] = mkLabel(cv, NSMakeRect(10, y, 100, 18), @"");
          [labels[i] setAlignment: NSRightTextAlignment];
          sliders[i] = [[[NSSlider alloc] initWithFrame: NSMakeRect(116, y, 260, 18)]
                         autorelease];
          [sliders[i] setContinuous: YES];
          [sliders[i] setTarget: self];
          [sliders[i] setAction: @selector(paramChanged:)];
          [cv addSubview: sliders[i]];
          fields[i] = [[[NSTextField alloc] initWithFrame: NSMakeRect(384, y - 1, 56, 20)]
                        autorelease];
          [fields[i] setTarget: self];
          [fields[i] setAction: @selector(fieldChanged:)];
          [cv addSubview: fields[i]];
        }
      y -= 28;
      check = [[[NSButton alloc] initWithFrame: NSMakeRect(114, y, 200, 20)] autorelease];
      [check setButtonType: NSSwitchButton];
      [check setTarget: self];
      [check setAction: @selector(paramChanged:)];
      [cv addSubview: check];
      popup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(114, y - 2, 200, 24)
                                          pullsDown: NO] autorelease];
      [popup setTarget: self];
      [popup setAction: @selector(paramChanged:)];
      [cv addSubview: popup];

      previewBox = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 10, 120, 24)] autorelease];
      [previewBox setButtonType: NSSwitchButton];
      [previewBox setTitle: @"Preview"];
      [previewBox setTarget: self];
      [previewBox setAction: @selector(previewToggled:)];
      [cv addSubview: previewBox];
      b = [[[NSButton alloc] initWithFrame: NSMakeRect(W - 196, 8, 90, 26)] autorelease];
      [b setTitle: @"Reset"];
      [b setTarget: self];
      [b setAction: @selector(reset:)];
      [cv addSubview: b];
      b = [[[NSButton alloc] initWithFrame: NSMakeRect(W - 100, 8, 90, 26)] autorelease];
      [b setTitle: @"Apply"];
      [b setTarget: self];
      [b setAction: @selector(apply:)];
      [b setKeyEquivalent: @"\r"];
      [cv addSubview: b];

      [nc addObserver: self selector: @selector(docWillChange:)
                 name: PTDocumentWillChangeNotification object: nil];
      [nc addObserver: self selector: @selector(mainChanged:)
                 name: NSWindowDidBecomeMainNotification object: nil];
      current = -1;
      [self showFilter: PTFilterBrightnessID];
    }
  return self;
}

/* ------------------------------------------------------------------ */

- (void) updateScope
{
  PTDocument *d = [PTDocument currentDocument];
  PTRect s = d ? [d selection] : PTMakeRect(0, 0, 0, 0);
  if (!d)
    [scope setStringValue: @"no image"];
  else if (PTRectIsEmpty(s))
    [scope setStringValue: [NSString stringWithFormat: @"layer \"%@\"",
                                     [[[d image] activeLayer] name]]];
  else
    [scope setStringValue: [NSString stringWithFormat: @"selection %dx%d", s.w, s.h]];
}

- (void) showFilter: (int)f
{
  int i;
  BOOL hasCheck = NO, hasPopup = NO;
  if (f < 0 || f >= PTFilterCountID)
    return;
  [self revertPreview];
  current = f;
  [strip selectCellWithTag: f];
  [strip scrollCellToVisibleAtRow: 0 column: f];
  [title setStringValue: PTFilterName(f)];
  for (i = 0; i < 3; i++)
    {
      const PTParamSpec *ps = &specs[f].p[i];
      BOOL slider = ps->kind == KSlider;
      params[i] = ps->def;
      [labels[i] setHidden: !slider];
      [sliders[i] setHidden: !slider];
      [fields[i] setHidden: !slider];
      if (slider)
        {
          [labels[i] setStringValue: [NSString stringWithUTF8String: ps->name]];
          [sliders[i] setMinValue: ps->min];
          [sliders[i] setMaxValue: ps->max];
          [sliders[i] setIntValue: ps->def];
          [fields[i] setIntValue: ps->def];
        }
      else if (ps->kind == KCheck)
        {
          hasCheck = YES;
          [check setTitle: [NSString stringWithUTF8String: ps->name]];
          [check setState: ps->def];
          [check setTag: i];
        }
      else if (ps->kind == KPopup)
        {
          hasPopup = YES;
          [popup removeAllItems];
          [popup addItemsWithTitles: [[NSString stringWithUTF8String: ps->items]
                                       componentsSeparatedByString: @","]];
          [popup selectItemAtIndex: ps->def];
          [popup setTag: i];
        }
    }
  [check setHidden: !hasCheck];
  [popup setHidden: !hasPopup];
  [self updateScope];
  [panel orderFront: nil];
  [self updatePreview];
}

- (void) filterClicked: (id)sender
{
  [self showFilter: [[sender selectedCell] tag]];
}

- (void) readControls
{
  int i;
  for (i = 0; i < 3; i++)
    {
      const PTParamSpec *ps = &specs[current].p[i];
      if (ps->kind == KSlider)
        params[i] = [sliders[i] intValue];
      else if (ps->kind == KCheck)
        params[i] = [check state] == NSOnState;
      else if (ps->kind == KPopup)
        params[i] = [popup indexOfSelectedItem];
    }
}

- (void) paramChanged: (id)sender
{
  int i;
  [self readControls];
  for (i = 0; i < 3; i++)
    if (sender == sliders[i])
      [fields[i] setIntValue: params[i]];
  [self updatePreview];
}

- (void) fieldChanged: (id)sender
{
  int i;
  for (i = 0; i < 3; i++)
    if (sender == fields[i])
      {
        const PTParamSpec *ps = &specs[current].p[i];
        int v = MAX(ps->min, MIN(ps->max, [sender intValue]));
        [sliders[i] setIntValue: v];
        [fields[i] setIntValue: v];
      }
  [self readControls];
  [self updatePreview];
}

- (void) reset: (id)sender
{
  [self showFilter: current];
}

/* ------------------------------------------------------------------ */
/* preview: the filter is shown on the real layer; the original pixels  */
/* are kept and put back before anything else touches the document     */

- (void) revertPreview
{
  PTLayer *l;
  if (!previewBase)
    return;
  if (previewDoc && previewLayer < [[previewDoc image] layerCount])
    {
      l = [[previewDoc image] layerAtIndex: previewLayer];
      if ([[l data] length] == [previewBase length])
        {
          memcpy([l pixels], [previewBase bytes], [previewBase length]);
          [previewDoc imageChanged: [[previewDoc image] bounds]];
        }
    }
  DESTROY(previewBase);
  previewDoc = nil;
}

- (void) updatePreview
{
  PTDocument *d = [PTDocument currentDocument];
  PTLayer *l;
  PTRect r;
  [self updateScope];
  if ([previewBox state] != NSOnState || d == nil || current < 0)
    {
      [self revertPreview];
      return;
    }
  if (previewBase && (previewDoc != d || previewLayer != [[d image] activeIndex]))
    [self revertPreview];
  [d anchorFloat];
  l = [[d image] activeLayer];
  if (!previewBase)
    {
      previewBase = [[l data] mutableCopy];
      previewDoc = d;
      previewLayer = [[d image] activeIndex];
    }
  else
    memcpy([l pixels], [previewBase bytes], [previewBase length]);
  r = [d paintClip];
  PTRunFilter(current, params, l, r);
  [d imageChanged: [[d image] bounds]];
}

- (void) previewToggled: (id)sender
{
  [self updatePreview];
}

- (void) apply: (id)sender
{
  PTDocument *d = [PTDocument currentDocument];
  PTRect r;
  if (d == nil || current < 0)
    {
      NSBeep();
      return;
    }
  applying = YES;
  [self revertPreview];
  [d pushUndo: PTFilterName(current)];
  r = [d paintClip];
  PTRunFilter(current, params, [[d image] activeLayer], r);
  [d imageChanged: r];
  applying = NO;
  /* the layer now holds the result; previewing again would stack it */
  [previewBox setState: NSOffState];
}

- (void) docWillChange: (NSNotification *)n
{
  if (!applying && previewBase && [n object] == previewDoc)
    {
      [previewBox setState: NSOffState];
      [self revertPreview];
    }
}

- (void) mainChanged: (NSNotification *)n
{
  [self updateScope];
  if (previewBase && previewDoc != [PTDocument currentDocument])
    {
      [previewBox setState: NSOffState];
      [self revertPreview];
    }
}

- (void) windowWillClose: (NSNotification *)n
{
  [previewBox setState: NSOffState];
  [self revertPreview];
}

@end
