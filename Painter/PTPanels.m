/* PTPanels.m - Tool Box, Palette and Layers panels */
#import "PTPanels.h"
#import "PTState.h"
#import "PTPaint.h"
#import "PTDocument.h"
#import "PTCanvasView.h"

static NSTextField *label(NSView *parent, NSRect f, NSString *s)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: f] autorelease];
  [t setStringValue: s];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: 11]];
  [parent addSubview: t];
  return t;
}

static NSButton *checkbox(NSView *parent, NSRect f, NSString *title, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: f] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: title];
  [b setFont: [NSFont systemFontOfSize: 11]];
  [b setTarget: target];
  [b setAction: a];
  [parent addSubview: b];
  return b;
}

static NSButton *button(NSView *parent, NSRect f, NSString *title, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: f] autorelease];
  [b setTitle: title];
  [b setFont: [NSFont systemFontOfSize: 11]];
  [b setTarget: target];
  [b setAction: a];
  [parent addSubview: b];
  return b;
}

static NSPanel *makePanel(NSRect f, NSString *title)
{
  NSPanel *p = [[NSPanel alloc] initWithContentRect: f
                                          styleMask: NSTitledWindowMask
                                                     | NSClosableWindowMask
                                                     | NSUtilityWindowMask
                                            backing: NSBackingStoreBuffered
                                              defer: NO];
  [p setTitle: title];
  [p setFloatingPanel: YES];
  [p setBecomesKeyOnlyIfNeeded: YES];
  [p setHidesOnDeactivate: NO];
  return p;
}

/* ------------------------------------------------------------------ */
/* tool icons, drawn with NSBezierPath                                  */

static void line(float x0, float y0, float x1, float y1, float w)
{
  NSBezierPath *p = [NSBezierPath bezierPath];
  [p setLineWidth: w];
  [p setLineCapStyle: NSRoundLineCapStyle];
  [p moveToPoint: NSMakePoint(x0, y0)];
  [p lineToPoint: NSMakePoint(x1, y1)];
  [p stroke];
}

NSImage *PTToolIcon(int tool)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(24, 24)] autorelease];
  NSColor *ink = [NSColor colorWithCalibratedWhite: 0.1 alpha: 1];
  NSBezierPath *p;
  int i;

  [img lockFocus];
  [[NSColor clearColor] set];
  NSRectFill(NSMakeRect(0, 0, 24, 24));
  [ink set];
  switch (tool)
    {
    case PTToolPencil:
      [[NSColor colorWithCalibratedRed: 0.95 green: 0.75 blue: 0.2 alpha: 1] set];
      line(7, 7, 18, 18, 5);
      [ink set];
      line(4, 4, 7, 7, 2);
      line(18, 18, 20, 20, 5);
      break;
    case PTToolBrush:
      [[NSColor colorWithCalibratedRed: 0.55 green: 0.35 blue: 0.2 alpha: 1] set];
      line(11, 11, 20, 20, 3);
      [[NSColor colorWithCalibratedRed: 0.8 green: 0.1 blue: 0.1 alpha: 1] set];
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(3, 3, 9, 9)];
      [p fill];
      break;
    case PTToolEraser:
      p = [NSBezierPath bezierPath];
      [p moveToPoint: NSMakePoint(4, 10)];
      [p lineToPoint: NSMakePoint(12, 18)];
      [p lineToPoint: NSMakePoint(20, 10)];
      [p lineToPoint: NSMakePoint(12, 2)];
      [p closePath];
      [[NSColor colorWithCalibratedRed: 1 green: 0.6 blue: 0.7 alpha: 1] set];
      [p fill];
      [ink set];
      [p setLineWidth: 1];
      [p stroke];
      line(8, 14, 16, 6, 1);
      break;
    case PTToolSpray:
      srandom(7);
      for (i = 0; i < 40; i++)
        {
          float a = (random() % 628) / 100.0, r = (random() % 90) / 10.0;
          NSRectFill(NSMakeRect(12 + r * cos(a), 12 + r * sin(a), 1.5, 1.5));
        }
      break;
    case PTToolLine:
      line(4, 4, 20, 20, 2);
      break;
    case PTToolRect:
      p = [NSBezierPath bezierPathWithRect: NSMakeRect(4.5, 6.5, 15, 11)];
      [p setLineWidth: 2];
      [p stroke];
      break;
    case PTToolEllipse:
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(3.5, 6.5, 17, 11)];
      [p setLineWidth: 2];
      [p stroke];
      break;
    case PTToolFill:
      p = [NSBezierPath bezierPath];
      [p moveToPoint: NSMakePoint(5, 12)];
      [p lineToPoint: NSMakePoint(12, 19)];
      [p lineToPoint: NSMakePoint(19, 12)];
      [p lineToPoint: NSMakePoint(12, 5)];
      [p closePath];
      [[NSColor whiteColor] set];
      [p fill];
      [ink set];
      [p setLineWidth: 1.5];
      [p stroke];
      [[NSColor colorWithCalibratedRed: 0.1 green: 0.4 blue: 0.9 alpha: 1] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(17, 3, 5, 7)] fill];
      break;
    case PTToolGradient:
      for (i = 0; i < 8; i++)
        {
          [[NSColor colorWithCalibratedWhite: i / 7.0 alpha: 1] set];
          NSRectFill(NSMakeRect(4 + i * 2, 6, 2, 12));
        }
      [ink set];
      p = [NSBezierPath bezierPathWithRect: NSMakeRect(3.5, 5.5, 17, 13)];
      [p stroke];
      break;
    case PTToolPicker:
      line(5, 5, 14, 14, 2);
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(13, 13, 7, 7)];
      [p fill];
      break;
    case PTToolSelect:
      {
        CGFloat dash[2] = { 2, 2 };
        p = [NSBezierPath bezierPathWithRect: NSMakeRect(4.5, 5.5, 15, 13)];
        [p setLineDash: dash count: 2 phase: 0];
        [p stroke];
      }
      break;
    case PTToolMove:
      line(12, 3, 12, 21, 2);
      line(3, 12, 21, 12, 2);
      line(12, 21, 9, 18, 2); line(12, 21, 15, 18, 2);
      line(12, 3, 9, 6, 2);   line(12, 3, 15, 6, 2);
      line(3, 12, 6, 9, 2);   line(3, 12, 6, 15, 2);
      line(21, 12, 18, 9, 2); line(21, 12, 18, 15, 2);
      break;
    case PTToolHand:
      [[NSColor colorWithCalibratedRed: 1 green: 0.85 blue: 0.7 alpha: 1] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(6, 3, 12, 12)] fill];
      for (i = 0; i < 4; i++)
        line(8 + i * 2.7, 12, 8 + i * 2.7, 20 - abs(i - 1.5) * 2, 2.2);
      line(6, 9, 3, 13, 2.2);
      [ink set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(6, 3, 12, 12)] stroke];
      break;
    case PTToolZoom:
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(4, 9, 11, 11)];
      [p setLineWidth: 2];
      [p stroke];
      line(14, 10, 20, 4, 3);
      break;
    }
  [img unlockFocus];
  return img;
}

/* ------------------------------------------------------------------ */
/* colour well: FG square over BG square; corners swap / reset          */

static BOOL editingFG = YES;
static int editingPaletteIndex = -1;

@implementation PTColorWell

- (BOOL) isFlipped { return YES; }

- (NSRect) fgRect { return NSMakeRect(2, 2, 36, 28); }
- (NSRect) bgRect { return NSMakeRect(22, 18, 36, 28); }
- (NSRect) swapRect { return NSMakeRect(44, 0, 16, 16); }
- (NSRect) resetRect { return NSMakeRect(0, 34, 14, 14); }

static void drawSwatch(NSRect r, PTPixel p)
{
  NSRect in = NSInsetRect(r, 2, 2);
  [[NSColor whiteColor] set];
  NSRectFill(r);
  if (PTA(p) < 255)
    {
      [[NSColor lightGrayColor] set];
      NSRectFill(NSMakeRect(in.origin.x, in.origin.y, in.size.width / 2, in.size.height / 2));
      NSRectFill(NSMakeRect(NSMidX(in), NSMidY(in), in.size.width / 2, in.size.height / 2));
    }
  [PTColorFromPixel(p) set];
  NSRectFillUsingOperation(in, NSCompositeSourceOver);
  [[NSColor blackColor] set];
  NSFrameRect(r);
}

- (void) drawRect: (NSRect)r
{
  PTState *st = [PTState shared];
  drawSwatch([self bgRect], st->bg);
  drawSwatch([self fgRect], st->fg);
  [[NSColor blackColor] set];
  /* swap arrows */
  line(47, 4, 56, 4, 1); line(56, 4, 56, 13, 1);
  line(47, 4, 50, 1, 1); line(47, 4, 50, 7, 1);
  line(56, 13, 53, 10, 1); line(56, 13, 59, 10, 1);
  /* reset: small black/white */
  [[NSColor whiteColor] set];
  NSRectFill(NSMakeRect(5, 39, 8, 8));
  [[NSColor blackColor] set];
  NSFrameRect(NSMakeRect(5, 39, 8, 8));
  NSRectFill(NSMakeRect(1, 35, 8, 8));
}

- (void) mouseDown: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  PTState *st = [PTState shared];
  NSColorPanel *cp;
  if (NSPointInRect(p, [self swapRect]))
    {
      [st swapColors];
      return;
    }
  if (NSPointInRect(p, [self resetRect]))
    {
      st->fg = 0xff000000u;
      st->bg = 0xffffffffu;
      [st changed];
      return;
    }
  editingFG = NSPointInRect(p, [self fgRect]);
  editingPaletteIndex = -1;
  cp = [NSColorPanel sharedColorPanel];
  [cp setShowsAlpha: YES];
  [cp setTarget: self];
  [cp setAction: @selector(colorPanelChanged:)];
  [cp setColor: PTColorFromPixel(editingFG ? st->fg : st->bg)];
  [cp setTitle: editingFG ? @"Foreground Colour" : @"Background Colour"];
  [cp orderFront: nil];
}

- (void) colorPanelChanged: (id)sender
{
  PTState *st = [PTState shared];
  PTPixel p = PTPixelFromColor([sender color]);
  if (editingPaletteIndex >= 0 && editingPaletteIndex < st->paletteCount)
    {
      st->palette[editingPaletteIndex] = p | 0xff000000u;
      st->fg = p | 0xff000000u;
      [st paletteChanged];
      return;
    }
  if (editingFG)
    st->fg = p;
  else
    st->bg = p;
  [st changed];
}

@end

/* ------------------------------------------------------------------ */
/* Tool Palette: a slim strip of tool icons with the colour well        */

static PTToolPalette *sharedPalette2 = nil;

@implementation PTToolPalette

+ (PTToolPalette *) shared
{
  if (sharedPalette2 == nil)
    sharedPalette2 = [PTToolPalette new];
  return sharedPalette2;
}

- (NSPanel *) panel { return panel; }
- (id) well { return well; }

- (id) init
{
  if ((self = [super init]))
    {
      NSRect scr = [[NSScreen mainScreen] visibleFrame];
      int rows = (PTToolCount + 1) / 2, W = 86, H = rows * 34 + 8 + 58, t;
      NSView *cv;
      NSButtonCell *proto = [[[NSButtonCell alloc] init] autorelease];

      panel = makePanel(NSMakeRect(scr.origin.x + 112, NSMaxY(scr) - H - 24, W, H),
                        @"Tools");
      [panel setFrameAutosaveName: @"PainterToolPalette"];
      cv = [panel contentView];
      [proto setButtonType: NSPushOnPushOffButton];
      [proto setImagePosition: NSImageOnly];
      [proto setTitle: @""];
      tools = [[[NSMatrix alloc] initWithFrame: NSMakeRect(4, H - 4 - rows * 34, 78, rows * 34)
                                          mode: NSRadioModeMatrix
                                     prototype: proto
                                  numberOfRows: rows numberOfColumns: 2] autorelease];
      [tools setCellSize: NSMakeSize(38, 33)];
      [tools setIntercellSpacing: NSMakeSize(1, 1)];
      for (t = 0; t < rows * 2; t++)
        {
          NSButtonCell *c = [tools cellAtRow: t / 2 column: t % 2];
          if (t < PTToolCount)
            {
              [c setImage: PTToolIcon(t)];
              [c setTag: t];
              [tools setToolTip: [NSString stringWithFormat: @"%@ (%@)",
                                           PTToolName(t), PTToolKey(t)]
                        forCell: c];
            }
          else
            {
              [c setEnabled: NO];
              [c setTransparent: YES];
              [c setTag: -1];
            }
        }
      [tools setTarget: self];
      [tools setAction: @selector(toolClicked:)];
      [cv addSubview: tools];
      well = [[[PTColorWell alloc] initWithFrame: NSMakeRect(12, 4, 62, 50)] autorelease];
      [cv addSubview: well];
      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(stateChanged:)
               name: PTStateChangedNotification object: nil];
      [self sync];
    }
  return self;
}

- (void) stateChanged: (NSNotification *)n { [self sync]; }

- (void) sync
{
  [tools selectCellWithTag: [PTState shared]->tool];
  [well setNeedsDisplay: YES];
}

- (void) toolClicked: (id)sender
{
  int t = [[sender selectedCell] tag];
  if (t >= 0)
    {
      [[PTState shared] setTool: t];
      if (![[[PTToolInspector shared] panel] isVisible]
          && [[NSApp currentEvent] clickCount] >= 2)
        [[[PTToolInspector shared] panel] orderFront: nil];
    }
}

@end

/* ------------------------------------------------------------------ */
/* brush preview: renders a dab / shape with the real paint code,        */
/* magnified so individual pixels are visible                          */

@implementation PTBrushPreview

- (BOOL) isFlipped { return YES; }

- (void) drawRect: (NSRect)r
{
  PTState *st = [PTState shared];
  NSRect b = [self bounds];
  int t = st->tool, N, W = (int)b.size.width, H = (int)b.size.height, x, y, cell;
  PTLayer *l;
  PTPaintCtx c;
  unsigned char *mask;
  NSBitmapImageRep *rep;
  unsigned char *out;
  BOOL custom = (st->shape == PTShapeCustom && st->customBrush);

  if (custom)
    N = MAX([st->customBrush width], [st->customBrush height]) + 4;
  else if (t == PTToolSpray)
    N = (st->size < 3 ? 8 : st->size) * 2 + 5;
  else if (t == PTToolLine || t == PTToolRect || t == PTToolEllipse
           || t == PTToolGradient || t == PTToolFill)
    N = MAX(16, st->size * 3 + 8);
  else
    N = MAX(st->size + 4, 9);
  N = MIN(N, 96);
  l = [[[PTLayer alloc] initWithWidth: N height: N] autorelease];
  mask = calloc(N * N, 1);
  memset(&c, 0, sizeof(c));
  c.px = [l pixels];
  c.mask = mask;
  c.w = c.h = N;
  c.clip = PTMakeRect(0, 0, N, N);
  c.color = st->fg;
  c.opacity = st->opacity * 255 / 100;
  c.size = (t == PTToolPencil) ? 1 : st->size;
  c.shape = (t == PTToolPencil) ? PTShapeSquare : st->shape;
  if (c.shape == PTShapeCustom && !st->customBrush)
    c.shape = PTShapeRound;
  c.fade = (t == PTToolPencil) ? 0 : st->fade;
  c.custom = st->customBrush;
  c.customUseColor = st->customUseColor;
  if (t == PTToolEraser)
    {
      /* show what is removed: a grey dab */
      c.color = PTMakePixel(128, 128, 128, 255);
    }
  switch (t)
    {
    case PTToolSpray:
      srandom(42);
      PTPaintSpray(&c, N / 2, N / 2, st->size < 3 ? 8 : st->size, st->sprayDensity * 6);
      break;
    case PTToolLine:
      PTPaintLine(&c, 3, N - 4, N - 4, 3);
      break;
    case PTToolRect:
      PTPaintRect(&c, 3, 4, N - 4, N - 5, st->filled);
      break;
    case PTToolEllipse:
      PTPaintEllipse(&c, 2, 3, N - 3, N - 4, st->filled);
      break;
    case PTToolGradient:
      PTPaintGradient(&c, st->fg, st->bg, 0, 0, st->gradientRadial ? N / 2 : N - 1,
                      st->gradientRadial ? N / 2 : 0, st->gradientDithered,
                      st->gradientRadial);
      if (st->gradientRadial)
        {
          memset(mask, 0, N * N);
          memset(c.px, 0, N * N * 4);
          PTPaintGradient(&c, st->fg, st->bg, N / 2, N / 2, N - 1, N / 2,
                          st->gradientDithered, YES);
        }
      break;
    case PTToolFill:
      PTPaintRect(&c, 0, 0, N - 1, N - 1, YES);
      break;
    case PTToolPicker: case PTToolSelect: case PTToolMove:
    case PTToolHand: case PTToolZoom:
      break;
    default:
      PTPaintStamp(&c, N / 2, N / 2);
    }
  free(mask);

  cell = MAX(1, MIN(W, H) / N);
  rep = [[NSBitmapImageRep alloc]
          initWithBitmapDataPlanes: NULL pixelsWide: W pixelsHigh: H
                     bitsPerSample: 8 samplesPerPixel: 3 hasAlpha: NO
                          isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
                       bytesPerRow: W * 3 bitsPerPixel: 24];
  out = [rep bitmapData];
  {
    int ox = (W - N * cell) / 2, oy = (H - N * cell) / 2;
    PTPixel *p = [l pixels];
    for (y = 0; y < H; y++)
      for (x = 0; x < W; x++)
        {
          int ix = (x - ox) / cell, iy = (y - oy) / cell;
          int bg = ((x >> 3) + (y >> 3)) & 1 ? 236 : 255;
          /* flipped view: GNUstep draws the bitmap rows bottom-up */
          unsigned char *o = out + ((H - 1 - y) * W + x) * 3;
          PTPixel q = 0;
          if (x >= ox && y >= oy && ix < N && iy < N)
            q = p[iy * N + ix];
          o[0] = (PTR(q) * PTA(q) + bg * (255 - PTA(q))) / 255;
          o[1] = (PTG(q) * PTA(q) + bg * (255 - PTA(q))) / 255;
          o[2] = (PTB(q) * PTA(q) + bg * (255 - PTA(q))) / 255;
        }
  }
  [rep drawInRect: b];
  [rep release];
  if (t >= PTToolPicker && t <= PTToolZoom)
    {
      NSImage *ic = PTToolIcon(t);
      [ic drawInRect: NSMakeRect(NSMidX(b) - 24, NSMidY(b) - 24, 48, 48)
            fromRect: NSZeroRect operation: NSCompositeSourceOver fraction: 1];
    }
  [[NSColor darkGrayColor] set];
  NSFrameRect(b);
}

@end

/* ------------------------------------------------------------------ */
/* Tool Inspector: per-tool settings and common attributes              */

static PTToolInspector *sharedInspector = nil;

enum { OptSize = 1, OptFade = 2, OptOpacity = 4, OptDensity = 8, OptTol = 16,
       OptShape = 32, OptFilled = 64, OptFill = 128, OptMerged = 256,
       OptGradient = 512, OptMirror = 1024 };

static int toolOptions(int t)
{
  switch (t)
    {
    case PTToolPencil:   return OptOpacity | OptMirror;
    case PTToolBrush:
    case PTToolEraser:   return OptSize | OptFade | OptOpacity | OptShape | OptMirror;
    case PTToolSpray:    return OptSize | OptOpacity | OptDensity | OptMirror;
    case PTToolLine:     return OptSize | OptFade | OptOpacity | OptShape | OptMirror;
    case PTToolRect:
    case PTToolEllipse:  return OptSize | OptFade | OptOpacity | OptShape | OptFilled | OptMirror;
    case PTToolFill:     return OptOpacity | OptTol | OptFill | OptMerged;
    case PTToolGradient: return OptOpacity | OptGradient;
    case PTToolPicker:   return OptMerged;
    default:             return 0;
    }
}

@implementation PTToolInspector

+ (PTToolInspector *) shared
{
  if (sharedInspector == nil)
    sharedInspector = [PTToolInspector new];
  return sharedInspector;
}

- (NSPanel *) panel { return panel; }

/* label + slider + value field row */
- (NSSlider *) row: (NSView *)v y: (int)y title: (NSString *)rowTitle
               min: (int)mn max: (int)mx field: (NSTextField **)f
             label: (NSTextField **)lbl
{
  NSSlider *s = [[[NSSlider alloc] initWithFrame: NSMakeRect(66, y, 104, 18)] autorelease];
  NSTextField *l = label(v, NSMakeRect(4, y, 60, 18), rowTitle);
  [l setAlignment: NSRightTextAlignment];
  [s setMinValue: mn];
  [s setMaxValue: mx];
  [s setContinuous: YES];
  [s setTarget: self];
  [s setAction: @selector(sliderChanged:)];
  [v addSubview: s];
  *f = [[[NSTextField alloc] initWithFrame: NSMakeRect(174, y - 1, 36, 20)] autorelease];
  [*f setFont: [NSFont systemFontOfSize: 11]];
  [*f setTarget: self];
  [*f setAction: @selector(fieldChanged:)];
  [v addSubview: *f];
  if (lbl)
    *lbl = l;
  return s;
}

- (NSBox *) box: (NSView *)cv frame: (NSRect)f title: (NSString *)t
{
  NSBox *b = [[[NSBox alloc] initWithFrame: f] autorelease];
  [b setTitle: t];
  [b setTitlePosition: NSAtTop];
  [b setBorderType: NSGrooveBorder];
  [b setTitleFont: [NSFont boldSystemFontOfSize: 11]];
  [cv addSubview: b];
  return b;
}

- (id) init
{
  if ((self = [super init]))
    {
      NSRect scr = [[NSScreen mainScreen] visibleFrame];
      int W = 236, H = 500, y;
      NSView *cv, *bv;
      NSBox *box;

      panel = makePanel(NSMakeRect(NSMaxX(scr) - W - 8, NSMaxY(scr) - H - 24 - 360, W, H),
                        @"Tool Inspector");
      [panel setFrameAutosaveName: @"PainterToolInspector"];
      cv = [panel contentView];

      title = label(cv, NSMakeRect(4, H - 24, W - 8, 18), @"");
      [title setAlignment: NSCenterTextAlignment];
      [title setFont: [NSFont boldSystemFontOfSize: 13]];
      preview = [[[PTBrushPreview alloc] initWithFrame:
                    NSMakeRect((W - 128) / 2, H - 24 - 112, 128, 106)] autorelease];
      [cv addSubview: preview];

      box = [self box: cv frame: NSMakeRect(4, H - 24 - 112 - 196, W - 8, 192) title: @"Brush"];
      bv = [box contentView];
      y = 148;
      sizeSlider = [self row: bv y: y title: @"Size" min: 1 max: 64 field: &sizeField label: NULL];
      y -= 24;
      fadeSlider = [self row: bv y: y title: @"Fade" min: 0 max: 100 field: &fadeField label: NULL];
      y -= 24;
      opacitySlider = [self row: bv y: y title: @"Opacity" min: 1 max: 100
                          field: &opacityField label: NULL];
      y -= 24;
      densitySlider = [self row: bv y: y title: @"Density" min: 1 max: 100
                          field: &densityField label: NULL];
      y -= 24;
      tolSlider = [self row: bv y: y title: @"Tolerance" min: 0 max: 255
                      field: &tolField label: NULL];
      y -= 28;
      label(bv, NSMakeRect(4, y + 2, 60, 18), @"Shape");
      shapePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(66, y, 144, 22)
                                               pullsDown: NO] autorelease];
      [shapePopup addItemsWithTitles: [NSArray arrayWithObjects: @"Round", @"Square",
                                               @"Grabbed brush", nil]];
      [shapePopup setTarget: self];
      [shapePopup setAction: @selector(optionChanged:)];
      [bv addSubview: shapePopup];
      y -= 22;
      brushColorBox = checkbox(bv, NSMakeRect(64, y, 150, 20), @"Grabbed brush in FG",
                               self, @selector(optionChanged:));

      box = [self box: cv frame: NSMakeRect(4, 4, W - 8, H - 24 - 112 - 200) title: @"Common Attributes"];
      bv = [box contentView];
      y = (int)[bv frame].size.height - 56;
      well = [[[PTColorWell alloc] initWithFrame: NSMakeRect(6, y, 62, 50)] autorelease];
      [bv addSubview: well];
      label(bv, NSMakeRect(72, y + 30, 150, 16), @"Left: foreground");
      label(bv, NSMakeRect(72, y + 14, 150, 16), @"Right: background");
      y -= 24;
      filledBox = checkbox(bv, NSMakeRect(4, y, 104, 20), @"Filled objects", self, @selector(optionChanged:));
      contiguousBox = checkbox(bv, NSMakeRect(110, y, 106, 20), @"Contiguous fill", self, @selector(optionChanged:));
      y -= 22;
      mergedBox = checkbox(bv, NSMakeRect(4, y, 210, 20), @"Sample all layers", self, @selector(optionChanged:));
      y -= 22;
      ditherBox = checkbox(bv, NSMakeRect(4, y, 104, 20), @"Dithered", self, @selector(optionChanged:));
      radialBox = checkbox(bv, NSMakeRect(110, y, 104, 20), @"Radial", self, @selector(optionChanged:));
      y -= 22;
      label(bv, NSMakeRect(4, y, 50, 18), @"Mirror");
      mirrorXBox = checkbox(bv, NSMakeRect(56, y, 50, 20), @"X", self, @selector(optionChanged:));
      mirrorYBox = checkbox(bv, NSMakeRect(110, y, 50, 20), @"Y", self, @selector(optionChanged:));

      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(stateChanged:)
               name: PTStateChangedNotification object: nil];
      [self sync];
    }
  return self;
}

- (void) stateChanged: (NSNotification *)n { [self sync]; }

static void enable(id c, int on) { [c setEnabled: on != 0]; }

- (void) sync
{
  PTState *st = [PTState shared];
  int o = toolOptions(st->tool);
  [title setStringValue: [NSString stringWithFormat: @"%@  (%@)", PTToolName(st->tool),
                                   PTToolKey(st->tool)]];
  [sizeSlider setIntValue: st->size];       [sizeField setIntValue: st->size];
  [fadeSlider setIntValue: st->fade];       [fadeField setIntValue: st->fade];
  [opacitySlider setIntValue: st->opacity]; [opacityField setIntValue: st->opacity];
  [densitySlider setIntValue: st->sprayDensity]; [densityField setIntValue: st->sprayDensity];
  [tolSlider setIntValue: st->tolerance];   [tolField setIntValue: st->tolerance];
  [shapePopup selectItemAtIndex: st->shape];
  [[shapePopup itemAtIndex: 2] setEnabled: st->customBrush != nil];
  [brushColorBox setState: st->customUseColor];
  [filledBox setState: st->filled];
  [contiguousBox setState: st->contiguous];
  [mergedBox setState: st->sampleMerged];
  [ditherBox setState: st->gradientDithered];
  [radialBox setState: st->gradientRadial];
  [mirrorXBox setState: (st->mirror & 1) != 0];
  [mirrorYBox setState: (st->mirror & 2) != 0];

  enable(sizeSlider, o & OptSize);       enable(sizeField, o & OptSize);
  enable(fadeSlider, o & OptFade);       enable(fadeField, o & OptFade);
  enable(opacitySlider, o & OptOpacity); enable(opacityField, o & OptOpacity);
  enable(densitySlider, o & OptDensity); enable(densityField, o & OptDensity);
  enable(tolSlider, o & OptTol);         enable(tolField, o & OptTol);
  enable(shapePopup, o & OptShape);
  enable(brushColorBox, (o & OptShape) && st->customBrush);
  enable(filledBox, o & OptFilled);
  enable(contiguousBox, o & OptFill);
  enable(mergedBox, o & OptMerged);
  enable(ditherBox, o & OptGradient);
  enable(radialBox, o & OptGradient);
  enable(mirrorXBox, o & OptMirror);
  enable(mirrorYBox, o & OptMirror);
  [preview setNeedsDisplay: YES];
  [well setNeedsDisplay: YES];
}

- (void) sliderChanged: (id)sender
{
  PTState *st = [PTState shared];
  int v = [sender intValue];
  if (sender == sizeSlider)
    {
      st->size = v;
      if (st->shape == PTShapeCustom)
        st->shape = PTShapeRound;
    }
  else if (sender == fadeSlider) st->fade = v;
  else if (sender == opacitySlider) st->opacity = MAX(1, v);
  else if (sender == densitySlider) st->sprayDensity = MAX(1, v);
  else if (sender == tolSlider) st->tolerance = v;
  [st changed];
}

- (void) fieldChanged: (id)sender
{
  PTState *st = [PTState shared];
  int v = [sender intValue];
  if (sender == sizeField) st->size = MAX(1, MIN(64, v));
  else if (sender == fadeField) st->fade = MAX(0, MIN(100, v));
  else if (sender == opacityField) st->opacity = MAX(1, MIN(100, v));
  else if (sender == densityField) st->sprayDensity = MAX(1, MIN(500, v));
  else if (sender == tolField) st->tolerance = MAX(0, MIN(255, v));
  [st changed];
}

- (void) optionChanged: (id)sender
{
  PTState *st = [PTState shared];
  int s = [shapePopup indexOfSelectedItem];
  st->shape = (s == PTShapeCustom && !st->customBrush) ? PTShapeRound : s;
  st->customUseColor = [brushColorBox state] == NSOnState;
  st->filled = [filledBox state] == NSOnState;
  st->contiguous = [contiguousBox state] == NSOnState;
  st->sampleMerged = [mergedBox state] == NSOnState;
  st->gradientDithered = [ditherBox state] == NSOnState;
  st->gradientRadial = [radialBox state] == NSOnState;
  st->mirror = ([mirrorXBox state] == NSOnState ? 1 : 0)
    | ([mirrorYBox state] == NSOnState ? 2 : 0);
  [st changed];
}

@end

/* ------------------------------------------------------------------ */
/* Palette                                                              */

#define PCOLS 16

@implementation PTPaletteView

- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)e { return YES; }
- (int) rangeStart { return rangeStart; }

- (int) cellSize
{
  return (int)floor(([self bounds].size.width - 1) / PCOLS);
}

- (int) indexAt: (NSPoint)p
{
  int c = [self cellSize], col = (int)(p.x / c), row = (int)(p.y / c);
  int i = row * PCOLS + col;
  if (col < 0 || col >= PCOLS || row < 0 || i >= [PTState shared]->paletteCount)
    return -1;
  return i;
}

- (void) drawRect: (NSRect)r
{
  PTState *st = [PTState shared];
  int c = [self cellSize], i;
  [[NSColor colorWithCalibratedWhite: 0.35 alpha: 1] set];
  NSRectFill(r);
  for (i = 0; i < st->paletteCount; i++)
    {
      NSRect cr = NSMakeRect((i % PCOLS) * c, (i / PCOLS) * c, c, c);
      if (!NSIntersectsRect(cr, r))
        continue;
      [PTColorFromPixel(st->palette[i] | 0xff000000u) set];
      NSRectFill(NSInsetRect(cr, 0.5, 0.5));
    }
  for (i = 0; i < st->paletteCount; i++)
    {
      NSRect cr = NSMakeRect((i % PCOLS) * c, (i / PCOLS) * c, c, c);
      if (i == st->paletteMark)
        {
          [[NSColor whiteColor] set];
          NSFrameRectWithWidth(NSInsetRect(cr, -1, -1), 2);
          [[NSColor blackColor] set];
          NSFrameRect(NSInsetRect(cr, 1, 1));
        }
    }
}

- (void) pick: (NSEvent *)e right: (BOOL)right
{
  PTState *st = [PTState shared];
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  int i = [self indexAt: p];
  if (i < 0)
    return;
  if ([e clickCount] >= 2 && !right)
    {
      NSColorPanel *cp = [NSColorPanel sharedColorPanel];
      editingPaletteIndex = i;
      [cp setShowsAlpha: NO];
      [cp setTarget: [[PTToolPalette shared] well]];
      [cp setAction: @selector(colorPanelChanged:)];
      [cp setColor: PTColorFromPixel(st->palette[i])];
      [cp setTitle: [NSString stringWithFormat: @"Palette Entry %d", i]];
      [cp orderFront: nil];
      return;
    }
  if (!([e modifierFlags] & NSShiftKeyMask))
    rangeStart = i;
  if (right)
    st->bg = st->palette[i];
  else
    st->fg = st->palette[i];
  st->paletteMark = i;
  [st changed];
  [self setNeedsDisplay: YES];
}

- (void) mouseDown: (NSEvent *)e { [self pick: e right: NO]; }
- (void) rightMouseDown: (NSEvent *)e { [self pick: e right: YES]; }

@end

static PTPalettePanel *sharedPalette = nil;

@implementation PTPalettePanel

+ (PTPalettePanel *) shared
{
  if (sharedPalette == nil)
    sharedPalette = [PTPalettePanel new];
  return sharedPalette;
}

- (NSPanel *) panel { return panel; }

- (id) init
{
  if ((self = [super init]))
    {
      NSRect scr = [[NSScreen mainScreen] visibleFrame];
      int W = 248, H = 380, y;
      NSView *cv;
      NSArray *names = [[PTState shared] presetNames];

      panel = makePanel(NSMakeRect(scr.origin.x + 120, MAX(scr.origin.y + 4, NSMaxY(scr) - 560 - 24 - H - 30), W, H), @"Palette");
      [panel setFrameAutosaveName: @"PainterPalette"];
      cv = [panel contentView];
      view = [[[PTPaletteView alloc] initWithFrame:
                 NSMakeRect(4, H - 4 - 241, 241, 241)] autorelease];
      [cv addSubview: view];
      y = H - 4 - 241 - 22;
      info = label(cv, NSMakeRect(6, y, 236, 18), @"");
      [info setFont: [NSFont userFixedPitchFontOfSize: 11]];
      y -= 28;
      presets = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(4, y, 160, 24)
                                            pullsDown: YES] autorelease];
      [presets addItemWithTitle: @"Presets"];
      [presets addItemsWithTitles: names];
      [presets setTarget: self];
      [presets setAction: @selector(presetChosen:)];
      [cv addSubview: presets];
      button(cv, NSMakeRect(168, y, 76, 24), @"Spread", self, @selector(spread:));
      y -= 28;
      button(cv, NSMakeRect(4, y, 78, 24), @"Load...", self, @selector(loadPalette:));
      button(cv, NSMakeRect(85, y, 78, 24), @"Save...", self, @selector(savePalette:));
      button(cv, NSMakeRect(166, y, 78, 24), @"Set to FG", self, @selector(setToFG:));
      y -= 28;
      button(cv, NSMakeRect(4, y, 78, 24), @"Add FG", self, @selector(addFG:));
      button(cv, NSMakeRect(85, y, 78, 24), @"Remove", self, @selector(removeEntry:));
      button(cv, NSMakeRect(166, y, 78, 24), @"Sort", self, @selector(sortPalette:));
      [[NSNotificationCenter defaultCenter]
        addObserver: self selector: @selector(stateChanged:)
               name: PTStateChangedNotification object: nil];
      [self sync];
    }
  return self;
}

- (void) stateChanged: (NSNotification *)n { [self sync]; }

- (void) sync
{
  PTState *st = [PTState shared];
  int m = st->paletteMark;
  if (m >= 0 && m < st->paletteCount)
    [info setStringValue: [NSString stringWithFormat: @"#%-3d %@  %d colours",
                                    m, [PTHexForPixel(st->palette[m]) substringToIndex: 7],
                                    st->paletteCount]];
  else
    [info setStringValue: [NSString stringWithFormat: @"FG %@  %d colours",
                                    PTHexForPixel(st->fg), st->paletteCount]];
  [view setNeedsDisplay: YES];
}

- (void) presetChosen: (id)sender
{
  [[PTState shared] loadPreset: [sender titleOfSelectedItem]];
}

/* GrafX2 "spread": make a smooth ramp between two palette entries */
- (void) spread: (id)sender
{
  PTState *st = [PTState shared];
  int a = [view rangeStart], b = st->paletteMark, i, t;
  PTPixel ca, cb;
  if (b < 0 || a == b)
    {
      NSRunAlertPanel(@"Spread", @"Click the first entry, then shift-click the last "
                      @"one, then press Spread.", @"OK", nil, nil);
      return;
    }
  if (a > b) { t = a; a = b; b = t; }
  ca = st->palette[a];
  cb = st->palette[b];
  for (i = a + 1; i < b; i++)
    {
      double f = (double)(i - a) / (b - a);
      st->palette[i] = PTMakePixel((int)lround(PTR(ca) + (PTR(cb) - PTR(ca)) * f),
                                   (int)lround(PTG(ca) + (PTG(cb) - PTG(ca)) * f),
                                   (int)lround(PTB(ca) + (PTB(cb) - PTB(ca)) * f), 255);
    }
  [st paletteChanged];
}

- (void) setToFG: (id)sender
{
  PTState *st = [PTState shared];
  if (st->paletteMark < 0)
    {
      NSBeep();
      return;
    }
  st->palette[st->paletteMark] = st->fg | 0xff000000u;
  [st paletteChanged];
}

- (void) addFG: (id)sender
{
  PTState *st = [PTState shared];
  if (st->paletteCount >= 256)
    {
      NSBeep();
      return;
    }
  st->palette[st->paletteCount] = st->fg | 0xff000000u;
  st->paletteMark = st->paletteCount++;
  [st paletteChanged];
}

- (void) removeEntry: (id)sender
{
  PTState *st = [PTState shared];
  int m = st->paletteMark;
  if (m < 0 || st->paletteCount <= 1)
    {
      NSBeep();
      return;
    }
  memmove(st->palette + m, st->palette + m + 1,
          sizeof(PTPixel) * (st->paletteCount - m - 1));
  st->paletteCount--;
  st->paletteMark = -1;
  [st paletteChanged];
}

static int lumaCmp(const void *a, const void *b)
{
  PTPixel x = *(const PTPixel *)a, y = *(const PTPixel *)b;
  int lx = PTR(x) * 299 + PTG(x) * 587 + PTB(x) * 114;
  int ly = PTR(y) * 299 + PTG(y) * 587 + PTB(y) * 114;
  return lx - ly;
}

- (void) sortPalette: (id)sender
{
  PTState *st = [PTState shared];
  qsort(st->palette, st->paletteCount, sizeof(PTPixel), lumaCmp);
  st->paletteMark = -1;
  [st paletteChanged];
}

- (void) loadPalette: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  [op setTitle: @"Load Palette (.gpl, .hex)"];
  if ([op runModalForTypes: [NSArray arrayWithObjects: @"gpl", @"hex", @"txt", nil]]
      == NSOKButton)
    {
      NSString *s = [NSString stringWithContentsOfFile: [op filename]];
      if (!s || ![[PTState shared] loadGPLString: s])
        NSRunAlertPanel(@"Load Palette", @"No colours found in %@.", @"OK", nil, nil,
                        [op filename]);
    }
}

- (void) savePalette: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  [sp setTitle: @"Save Palette (GIMP .gpl)"];
  [sp setRequiredFileType: @"gpl"];
  if ([sp runModalForDirectory: nil file: @"Painter.gpl"] == NSOKButton)
    {
      NSString *name = [[[sp filename] lastPathComponent] stringByDeletingPathExtension];
      if (![[[PTState shared] gplString: name] writeToFile: [sp filename] atomically: YES])
        NSRunAlertPanel(@"Save Palette", @"Could not write %@.", @"OK", nil, nil,
                        [sp filename]);
    }
}

@end

/* ------------------------------------------------------------------ */
/* Layers                                                               */

static PTLayersPanel *sharedLayers = nil;

@implementation PTLayersPanel

+ (PTLayersPanel *) shared
{
  if (sharedLayers == nil)
    sharedLayers = [PTLayersPanel new];
  return sharedLayers;
}

- (NSPanel *) panel { return panel; }

- (id) init
{
  if ((self = [super init]))
    {
      NSRect scr = [[NSScreen mainScreen] visibleFrame];
      int W = 230, H = 330, m;
      NSView *cv;
      NSScrollView *sv;
      NSTableColumn *col;
      NSButtonCell *check;
      NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

      panel = makePanel(NSMakeRect(NSMaxX(scr) - W - 8, NSMaxY(scr) - H - 30, W, H),
                        @"Layers");
      [panel setFrameAutosaveName: @"PainterLayers"];
      cv = [panel contentView];

      label(cv, NSMakeRect(6, H - 26, 50, 18), @"Mode");
      mode = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(56, H - 30, 168, 24)
                                         pullsDown: NO] autorelease];
      for (m = 0; m < PTBlendCount; m++)
        [mode addItemWithTitle: PTBlendModeName(m)];
      [mode setTarget: self];
      [mode setAction: @selector(modeChanged:)];
      [cv addSubview: mode];
      label(cv, NSMakeRect(6, H - 54, 50, 18), @"Opacity");
      opacity = [[[NSSlider alloc] initWithFrame: NSMakeRect(56, H - 54, 168, 18)]
                  autorelease];
      [opacity setMinValue: 0];
      [opacity setMaxValue: 255];
      [opacity setContinuous: YES];
      [opacity setTarget: self];
      [opacity setAction: @selector(opacityChanged:)];
      [cv addSubview: opacity];

      sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(4, 66, W - 8, H - 128)]
             autorelease];
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      table = [[[NSTableView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
      col = [[[NSTableColumn alloc] initWithIdentifier: @"v"] autorelease];
      [[col headerCell] setStringValue: @"Vis"];
      [col setWidth: 30];
      check = [[[NSButtonCell alloc] init] autorelease];
      [check setButtonType: NSSwitchButton];
      [check setTitle: @""];
      [col setDataCell: check];
      [table addTableColumn: col];
      col = [[[NSTableColumn alloc] initWithIdentifier: @"n"] autorelease];
      [[col headerCell] setStringValue: @"Layer"];
      [col setWidth: W - 52];
      [col setEditable: YES];
      [table addTableColumn: col];
      [table setRowHeight: 20];
      [table setDataSource: self];
      [table setDelegate: self];
      [table setAllowsEmptySelection: NO];
      [sv setDocumentView: table];
      [cv addSubview: sv];

      button(cv, NSMakeRect(4, 36, 72, 24), @"New", self, @selector(newLayer:));
      button(cv, NSMakeRect(79, 36, 72, 24), @"Duplicate", self, @selector(dupLayer:));
      button(cv, NSMakeRect(154, 36, 72, 24), @"Delete", self, @selector(delLayer:));
      button(cv, NSMakeRect(4, 6, 72, 24), @"Raise", self, @selector(raise:));
      button(cv, NSMakeRect(79, 6, 72, 24), @"Lower", self, @selector(lower:));
      button(cv, NSMakeRect(154, 6, 72, 24), @"Merge", self, @selector(merge:));

      [nc addObserver: self selector: @selector(docChanged:)
                 name: PTDocumentChangedNotification object: nil];
      [nc addObserver: self selector: @selector(docChanged:)
                 name: NSWindowDidBecomeMainNotification object: nil];
      [nc addObserver: self selector: @selector(docChanged:)
                 name: NSWindowWillCloseNotification object: nil];
      [self sync];
    }
  return self;
}

- (void) docChanged: (NSNotification *)n
{
  /* run after the window/document bookkeeping has settled */
  [self performSelector: @selector(sync) withObject: nil afterDelay: 0];
}

- (PTImage *) image { return [doc image]; }

- (int) rowForLayer: (int)i { return [[self image] layerCount] - 1 - i; }
- (int) layerForRow: (int)r { return [[self image] layerCount] - 1 - r; }

- (void) sync
{
  PTImage *img;
  PTLayer *l;
  doc = [PTDocument currentDocument];
  img = [self image];
  [table reloadData];
  if (!img)
    return;
  [table selectRow: [self rowForLayer: [img activeIndex]] byExtendingSelection: NO];
  l = [img activeLayer];
  [opacity setIntValue: [l opacity]];
  [mode selectItemAtIndex: [l mode]];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return [[self image] layerCount];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  PTLayer *l = [[self image] layerAtIndex: [self layerForRow: row]];
  if ([[c identifier] isEqual: @"v"])
    return [NSNumber numberWithBool: [l visible]];
  return [l name];
}

- (void) tableView: (NSTableView *)tv setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  int i = [self layerForRow: row];
  if ([[c identifier] isEqual: @"v"])
    [doc setLayer: i visible: [v boolValue]];
  else if ([v length])
    [doc setLayer: i name: v];
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  int r = [table selectedRow];
  if (r >= 0 && doc)
    {
      [doc selectLayer: [self layerForRow: r]];
      [opacity setIntValue: [[[self image] activeLayer] opacity]];
      [mode selectItemAtIndex: [[[self image] activeLayer] mode]];
    }
}

- (void) opacityChanged: (id)sender
{
  if (doc)
    [doc setLayer: [[self image] activeIndex] opacity: [sender intValue]];
}

- (void) modeChanged: (id)sender
{
  if (doc)
    [doc setLayer: [[self image] activeIndex] mode: [sender indexOfSelectedItem]];
}

- (void) newLayer: (id)s { [doc newLayer: s]; }
- (void) dupLayer: (id)s { [doc duplicateLayer: s]; }
- (void) delLayer: (id)s { [doc deleteLayer: s]; }
- (void) raise: (id)s { [doc raiseLayer: s]; }
- (void) lower: (id)s { [doc lowerLayer: s]; }
- (void) merge: (id)s { [doc mergeDown: s]; }

@end
