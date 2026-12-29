/* Scripted self test - only built with "make selftest=yes".
 * Sends synthetic mouse events to a real canvas, drives the menu actions
 * and file codecs, and logs "SELFTEST ok|FAIL ..." lines. Run with
 *   Painter -PTSelfTest YES [-PTSelfTestStay YES] */
#import <AppKit/AppKit.h>
#include <unistd.h>
#import "PTDocument.h"
#import "PTCanvasView.h"
#import "PTState.h"
#import "PTFormats.h"
#import "PTFilters.h"
#import "PTPanels.h"
#import "PTFilterInspector.h"

@interface PTCanvasView (SelfTest)
- (NSPoint) viewPointForImagePoint: (NSPoint)p;
@end

@interface PTDocument (SelfTest)
- (void) copy: (id)s;
- (void) paste: (id)s;
- (void) grabBrush: (id)s;
- (void) rotateCW: (id)s;
- (void) rotateCCW: (id)s;
- (void) invertColors: (id)s;
- (void) toggleMagnifier: (id)s;
- (void) undo: (id)s;
- (void) redo: (id)s;
@end

static int failures = 0, passes = 0;
static PTDocument *doc = nil;

static void check(BOOL ok, NSString *name)
{
  if (ok) passes++; else failures++;
  NSLog(@"SELFTEST %@ %@", ok ? @"ok  " : @"FAIL", name);
}

static PTPixel px(int x, int y)
{
  PTLayer *l = [[doc image] activeLayer];
  return [l pixels][y * [l width] + x];
}

static PTPixel comp(int x, int y)
{
  return [doc compositePixels][y * [[doc image] width] + x];
}

static NSEvent *mouse(NSEventType t, int x, int y, unsigned mods)
{
  PTCanvasView *v = [doc canvas];
  NSPoint vp = [v viewPointForImagePoint: NSMakePoint(x + 0.5, y + 0.5)];
  NSPoint wp = [v convertPoint: vp toView: nil];
  return [NSEvent mouseEventWithType: t location: wp modifierFlags: mods
                           timestamp: 0 windowNumber: [[v window] windowNumber]
                             context: nil eventNumber: 0 clickCount: 1 pressure: 1];
}

static void drag(int tool, int x0, int y0, int x1, int y1, BOOL right, unsigned mods)
{
  PTCanvasView *v = [doc canvas];
  int i, n = 8;
  [[PTState shared] setTool: tool];
  if (right)
    {
      [v rightMouseDown: mouse(NSRightMouseDown, x0, y0, mods)];
      for (i = 1; i <= n; i++)
        [v rightMouseDragged: mouse(NSRightMouseDragged, x0 + (x1 - x0) * i / n,
                                    y0 + (y1 - y0) * i / n, mods)];
      [v rightMouseUp: mouse(NSRightMouseUp, x1, y1, mods)];
    }
  else
    {
      [v mouseDown: mouse(NSLeftMouseDown, x0, y0, mods)];
      for (i = 1; i <= n; i++)
        [v mouseDragged: mouse(NSLeftMouseDragged, x0 + (x1 - x0) * i / n,
                               y0 + (y1 - y0) * i / n, mods)];
      [v mouseUp: mouse(NSLeftMouseUp, x1, y1, mods)];
    }
}

static BOOL near(PTPixel a, PTPixel b, int tol)
{
  return abs(PTR(a) - PTR(b)) <= tol && abs(PTG(a) - PTG(b)) <= tol
    && abs(PTB(a) - PTB(b)) <= tol && abs(PTA(a) - PTA(b)) <= tol;
}

static const PTPixel BLACK = 0xff000000u, WHITE = 0xffffffffu;
static const PTPixel RED = 0xff0000ffu, GREEN = 0xff00ff00u;

@interface PTSelfTester : NSObject
{
  NSArray *steps;
  unsigned next;
  PTLayer *snapshot;
}
@end

@implementation PTSelfTester

- (void) run
{
  steps = [[NSArray alloc] initWithObjects:
    @"stepNew", @"stepPencil", @"stepUndo", @"stepRedo", @"stepBrush",
    @"stepOpacity", @"stepFade", @"stepShapes", @"stepFill", @"stepGradient",
    @"stepMirror", @"stepLayers", @"stepPaste", @"stepMove",
    @"stepGeometry", @"stepFilters", @"stepFilterInspector", @"stepGrabBrush", @"stepSpray",
    @"stepFiles", @"stepDocSave", @"stepDocOpen", @"stepScale",
    @"stepView", @"stepDone", nil];
  next = 0;
  [self performSelector: @selector(nextStep) withObject: nil afterDelay: 0.5];
}

- (void) nextStep
{
  NSString *s;
  if (next >= [steps count])
    return;
  s = [steps objectAtIndex: next++];
  NSLog(@"SELFTEST step %@", s);
  NS_DURING
    [self performSelector: NSSelectorFromString(s)];
  NS_HANDLER
    check(NO, [NSString stringWithFormat: @"%@ raised %@: %@", s,
               [localException name], [localException reason]]);
  NS_ENDHANDLER
  [self performSelector: @selector(nextStep) withObject: nil afterDelay: 0.15];
}

- (void) stepNew
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  PTState *st = [PTState shared];
  [d setInteger: 64 forKey: @"PTNewWidth"];
  [d setInteger: 48 forKey: @"PTNewHeight"];
  [d setInteger: 0 forKey: @"PTNewBackground"];
  st->fg = BLACK;
  st->bg = RED;
  st->size = 1;
  st->shape = PTShapeRound;
  st->opacity = 100;
  st->filled = NO;
  st->tolerance = 0;
  st->contiguous = YES;
  st->sampleMerged = NO;
  st->mirror = 0;
  [st changed];
  [[NSDocumentController sharedDocumentController] newDocument: nil];
  doc = [PTDocument currentDocument];
  check(doc != nil && [[doc image] width] == 64 && [[doc image] height] == 48,
        @"new 64x48 document");
  check(px(0, 0) == WHITE && px(63, 47) == WHITE, @"white background");
  [[doc canvas] setZoom: 8];
}

- (void) stepPencil
{
  drag(PTToolPencil, 2, 2, 10, 2, NO, 0);
  check(px(2, 2) == BLACK && px(6, 2) == BLACK && px(10, 2) == BLACK, @"pencil line");
  check(px(11, 2) == WHITE && px(6, 3) == WHITE, @"pencil stays 1px");
  check(comp(6, 2) == BLACK, @"composite updated");
  check([doc isDocumentEdited], @"document marked edited");
}

- (void) stepUndo
{
  [doc undo: nil];
  check(px(6, 2) == WHITE, @"undo pencil");
  check(![doc isDocumentEdited], @"undo clears edited flag");
}

- (void) stepRedo
{
  [doc redo: nil];
  check(px(6, 2) == BLACK, @"redo pencil");
}

- (void) stepBrush
{
  PTState *st = [PTState shared];
  st->size = 5;
  [st changed];
  drag(PTToolBrush, 30, 30, 30, 30, YES, 0);
  check(px(30, 30) == RED && px(32, 30) == RED && px(30, 28) == RED,
        @"round brush 5px, right button = background colour");
  check(px(32, 32) != RED && px(33, 30) != RED, @"round brush corners empty");
  /* shift-click continues a line from the last point */
  st->size = 1;
  [st changed];
  [[PTState shared] setTool: PTToolPencil];
  [[doc canvas] mouseDown: mouse(NSLeftMouseDown, 20, 10, 0)];
  [[doc canvas] mouseUp: mouse(NSLeftMouseUp, 20, 10, 0)];
  [[doc canvas] mouseDown: mouse(NSLeftMouseDown, 26, 10, NSShiftKeyMask)];
  [[doc canvas] mouseUp: mouse(NSLeftMouseUp, 26, 10, NSShiftKeyMask)];
  check(px(23, 10) == BLACK, @"shift-click draws line from last point");
}

- (void) stepOpacity
{
  PTState *st = [PTState shared];
  PTPixel a, b;
  st->opacity = 50;
  st->size = 3;
  [st changed];
  drag(PTToolBrush, 5, 40, 20, 40, NO, 0);
  a = px(12, 40);
  check(near(a, PTMakePixel(128, 128, 128, 255), 3), @"50% brush gives grey");
  /* dragging back within the same stroke must not darken further */
  {
    PTCanvasView *v = [doc canvas];
    int i;
    [v mouseDown: mouse(NSLeftMouseDown, 5, 40, 0)];
    for (i = 6; i <= 20; i++)
      [v mouseDragged: mouse(NSLeftMouseDragged, i, 40, 0)];
    for (i = 19; i >= 5; i--)
      [v mouseDragged: mouse(NSLeftMouseDragged, i, 40, 0)];
    [v mouseUp: mouse(NSLeftMouseUp, 5, 40, 0)];
  }
  b = px(12, 40);
  check(near(b, PTMakePixel(64, 64, 64, 255), 3),
        @"second stroke darkens once (stroke mask), not per pass");
  st->opacity = 100;
  st->size = 1;
  [st changed];
}

- (void) stepFade
{
  PTState *st = [PTState shared];
  PTPixel c, e;
  st->size = 9;
  st->fade = 100;
  [st changed];
  drag(PTToolBrush, 50, 30, 50, 30, NO, 0);
  c = px(50, 30);
  e = px(53, 30);
  check(c == BLACK && PTR(e) > 40 && PTR(e) < 250, @"soft brush: solid centre, faded edge");
  [doc undo: nil];
  st->size = 1;
  st->fade = 0;
  [st changed];
}

- (void) stepShapes
{
  PTState *st = [PTState shared];
  drag(PTToolRect, 40, 5, 50, 12, NO, 0);
  check(px(40, 5) == BLACK && px(45, 5) == BLACK && px(50, 12) == BLACK
        && px(40, 9) == BLACK, @"rectangle outline");
  check(px(45, 8) == WHITE, @"rectangle interior empty");
  st->filled = YES;
  [st changed];
  drag(PTToolEllipse, 5, 20, 15, 30, NO, 0);
  check(px(10, 25) == BLACK && px(5, 25) == BLACK && px(10, 20) == BLACK,
        @"filled ellipse");
  check(px(5, 20) == WHITE && px(15, 30) == WHITE, @"ellipse corners empty");
  st->filled = NO;
  [st changed];
  drag(PTToolLine, 54, 20, 61, 23, NO, NSShiftKeyMask);
  check(px(61, 20) == BLACK && px(58, 20) == BLACK, @"shift constrains line horizontally");
}

- (void) stepFill
{
  PTState *st = [PTState shared];
  st->fg = GREEN;
  [st changed];
  drag(PTToolFill, 45, 8, 45, 8, NO, 0);
  check(px(45, 8) == GREEN && px(41, 6) == GREEN && px(49, 11) == GREEN,
        @"flood fill inside rectangle");
  check(px(45, 5) == BLACK && px(39, 8) == WHITE, @"fill stops at outline");
  st->fg = BLACK;
  [st changed];
}

- (void) stepGradient
{
  PTState *st = [PTState shared];
  int x, y, other = 0, fgc = 0, bgc = 0;
  st->fg = BLACK;
  st->bg = WHITE;
  st->gradientDithered = YES;
  [st changed];
  [doc setSelection: PTMakeRect(0, 43, 64, 5)];
  drag(PTToolGradient, 0, 45, 63, 45, NO, 0);
  for (y = 43; y < 48; y++)
    for (x = 0; x < 64; x++)
      {
        PTPixel p = px(x, y);
        if (p == BLACK) fgc++;
        else if (p == WHITE) bgc++;
        else other++;
      }
  check(other == 0 && fgc > 100 && bgc > 100, @"dithered gradient uses only FG/BG");
  check(px(1, 44) == BLACK && px(62, 44) == WHITE, @"gradient direction");
  check(px(30, 42) == WHITE, @"gradient clipped to selection");
  [doc setSelection: PTMakeRect(0, 0, 0, 0)];
  st->gradientDithered = NO;
  st->bg = RED;
  [st changed];
}

- (void) stepMirror
{
  PTState *st = [PTState shared];
  st->mirror = 3;
  [st changed];
  drag(PTToolPencil, 3, 15, 3, 15, NO, 0);
  check(px(60, 15) == BLACK && px(3, 32) == BLACK && px(60, 32) == BLACK,
        @"mirror X+Y drawing");
  st->mirror = 0;
  [st changed];
}

- (void) stepLayers
{
  PTImage *img = [doc image];
  PTState *st = [PTState shared];
  [doc newLayer: nil];
  check([img layerCount] == 2 && [img activeIndex] == 1, @"new layer active");
  check(PTA(px(10, 25)) == 0, @"new layer transparent");
  st->fg = RED;
  [st changed];
  st->filled = YES;
  [st changed];
  drag(PTToolRect, 0, 0, 63, 47, NO, 0);
  st->filled = NO;
  [st changed];
  check(comp(45, 8) == RED, @"top layer covers");
  [doc setLayer: 1 mode: PTBlendMultiply];
  check(comp(45, 8) == PTMakePixel(0, 0, 0, 255) && comp(60, 40) == RED,
        @"multiply mode");
  [doc setLayer: 1 mode: PTBlendNormal];
  [doc setLayer: 1 opacity: 0];
  check(comp(45, 8) == GREEN, @"opacity 0 hides layer");
  [doc setLayer: 1 opacity: 255];
  [doc setLayer: 1 visible: NO];
  check(comp(45, 8) == GREEN, @"hidden layer");
  [doc deleteLayer: nil];
  check([img layerCount] == 1 && comp(45, 8) == GREEN, @"delete layer");
  [doc duplicateLayer: nil];
  [doc mergeDown: nil];
  check([img layerCount] == 1 && comp(45, 8) == GREEN, @"duplicate + merge down");
  st->fg = BLACK;
  [st changed];
}

- (void) stepPaste
{
  [doc setSelection: PTMakeRect(40, 5, 11, 8)];
  [doc copy: nil];
  [doc paste: nil];
  check([doc hasFloat], @"paste makes floating selection");
  [doc moveFloatBy: 10 : 30];
  check(px(50, 35) == BLACK && px(55, 38) == GREEN, @"floating selection moved");
  check(px(40, 5) == BLACK, @"original kept after copy/paste");
  [doc anchorFloat];
  check(![doc hasFloat] && px(55, 38) == GREEN, @"anchor");
  [doc setSelection: PTMakeRect(0, 0, 0, 0)];
}

- (void) stepMove
{
  [doc setSelection: PTMakeRect(40, 5, 11, 8)];
  drag(PTToolMove, 45, 8, 45, 20, NO, 0);
  check([doc hasFloat] && px(45, 20) == GREEN && px(40, 17) == BLACK,
        @"move tool drags selection");
  check(PTA(px(40, 5)) == 0, @"moved-from area cleared");
  [doc undo: nil];
  check(![doc hasFloat] && px(40, 5) == BLACK && px(45, 20) != GREEN, @"undo move");
  [doc setSelection: PTMakeRect(0, 0, 0, 0)];
}

- (void) stepGeometry
{
  PTImage *img = [doc image];
  PTLayer *before = [[[img activeLayer] copy] autorelease];
  [doc rotateCW: nil];
  check([img width] == 48 && [img height] == 64, @"rotate 90 swaps size");
  check(px(47 - 2, 2) == BLACK, @"rotate maps pixels");
  [doc rotateCCW: nil];
  check([img width] == 64 && !memcmp([before pixels], [[img activeLayer] pixels], 64 * 48 * 4),
        @"rotate back is lossless");
  ASSIGN(snapshot, before);
}

- (void) stepFilters
{
  PTImage *img = [doc image];
  [doc invertColors: nil];
  check(px(45, 8) == PTMakePixel(255, 0, 255, 255), @"invert");
  [doc invertColors: nil];
  check(!memcmp([snapshot pixels], [[img activeLayer] pixels], 64 * 48 * 4), @"invert twice");
  {
    PTLayer *l = [[[img activeLayer] copy] autorelease];
    PTState *st = [PTState shared];
    PTPixel save[256];
    int n = st->paletteCount;
    memcpy(save, st->palette, sizeof(save));
    [st loadPreset: @"EGA 16"];
    PTFilterReduceToPalette(l, PTMakeRect(0, 0, 64, 48), st->palette, st->paletteCount, 1);
    check(PTCountColors([l pixels], 64 * 48) <= 16, @"reduce to EGA palette (Floyd-Steinberg)");
    PTFilterBlur(l, PTMakeRect(0, 0, 64, 48), 2);
    PTFilterOutline(l, PTMakeRect(0, 0, 64, 48), RED, YES);
    PTFilterPixelate(l, PTMakeRect(0, 0, 64, 48), 4);
    check(PTCountColors([l pixels], 64 * 48) > 1, @"blur / outline / pixelate run");
    [st setPalette: save count: n];
  }
}

- (void) stepFilterInspector
{
  PTFilterInspector *fi = [PTFilterInspector shared];
  PTPixel before = px(45, 8);
  NSButton *pv = [fi valueForKey: @"previewBox"];
  [fi showFilter: PTFilterInvertID];
  [pv setState: NSOnState];
  [fi updatePreview];
  check(px(45, 8) == PTMakePixel(255, 0, 255, 255), @"filter inspector live preview");
  [pv setState: NSOffState];
  [fi updatePreview];
  check(px(45, 8) == before, @"turning preview off restores pixels");
  [pv setState: NSOnState];
  [fi updatePreview];
  [fi apply: nil];
  check(px(45, 8) == PTMakePixel(255, 0, 255, 255) && [pv state] == NSOffState,
        @"apply keeps the filter once");
  [doc undo: nil];
  check(px(45, 8) == before, @"undo filter");
  /* painting while previewing drops the preview first */
  [fi showFilter: PTFilterInvertID];
  [pv setState: NSOnState];
  [fi updatePreview];
  drag(PTToolPencil, 1, 1, 1, 1, NO, 0);
  check(px(45, 8) == before && [pv state] == NSOffState, @"edit cancels preview");
  [doc undo: nil];
  [[fi panel] orderOut: nil];
}

- (void) stepGrabBrush
{
  PTState *st = [PTState shared];
  [doc setSelection: PTMakeRect(40, 5, 11, 8)];
  [doc grabBrush: nil];
  check(st->customBrush && [st->customBrush width] == 11 && st->shape == PTShapeCustom,
        @"grab brush from selection");
  [doc setSelection: PTMakeRect(0, 0, 0, 0)];
  drag(PTToolBrush, 20, 40, 20, 40, NO, 0);
  /* brush centre (5,4) lands on the click point */
  check(px(15, 36) == BLACK && px(20, 40) == GREEN, @"stamp grabbed brush");
  [st setCustomBrush: nil];
  [doc undo: nil];
}

- (void) stepSpray
{
  PTState *st = [PTState shared];
  int x, y, n = 0;
  st->size = 6;
  [st changed];
  [doc newLayer: nil];
  drag(PTToolSpray, 30, 20, 34, 22, NO, 0);
  for (y = 0; y < 48; y++)
    for (x = 0; x < 64; x++)
      if (PTA(px(x, y))) n++;
  check(n > 5, @"airbrush paints dots");
  [doc deleteLayer: nil];
  st->size = 1;
  [st changed];
}

- (void) stepFiles
{
  NSArray *exts = [NSArray arrayWithObjects: @"painter", @"png", @"gif", @"bmp",
                           @"pcx", @"webp", @"heic", @"avif", @"tiff", @"jpg", nil];
  NSEnumerator *e = [exts objectEnumerator];
  NSString *ext;
  PTImage *img = [doc image];
  PTLayer *f = [img flattened];
  int n = 64 * 48;

  [doc newLayer: nil];
  [[img activeLayer] fill: PTMakePixel(10, 20, 30, 128) rect: PTMakeRect(0, 0, 8, 8)];
  [[img activeLayer] setName: @"Half"];
  [doc structureChanged];
  f = [img flattened];

  while ((ext = [e nextObject]))
    {
      NSString *err = nil, *path = [NSString stringWithFormat: @"/tmp/pt_selftest.%@", ext];
      NSData *d = PTWriteImageData(img, ext, &err);
      PTImage *r;
      PTLayer *rf;
      int i, diff = 0, maxd = 0;
      [d writeToFile: path atomically: YES];
      r = PTReadImageData([NSData dataWithContentsOfFile: path], ext, &err);
      if (!r)
        {
          check(NO, [NSString stringWithFormat: @"%@ round trip: %@", ext, err]);
          continue;
        }
      rf = [r flattened];
      for (i = 0; i < n; i++)
        {
          PTPixel a = [f pixels][i], b = [rf pixels][i];
          int dd = MAX(MAX(abs(PTR(a) - PTR(b)), abs(PTG(a) - PTG(b))),
                       MAX(abs(PTB(a) - PTB(b)), abs(PTA(a) - PTA(b))));
          if (dd) diff++;
          if (dd > maxd) maxd = dd;
        }
      if ([ext isEqual: @"painter"])
        check(diff == 0 && [r layerCount] == 2
              && [[[r layerAtIndex: 1] name] isEqual: @"Half"]
              && [[r layerAtIndex: 1] pixels][0] == PTMakePixel(10, 20, 30, 128),
              @"painter round trip keeps layers");
      else if ([ext isEqual: @"jpg"] || [ext isEqual: @"heic"] || [ext isEqual: @"avif"])
        {
          /* JPEG has no alpha: compare with the composite over white */
          /* chroma subsampling smears 1-px colour detail, so use the mean */
          long sum = 0;
          for (i = 0; i < n; i++)
            {
              PTPixel a = PTBlendOver(WHITE, [f pixels][i], 255);
              PTPixel b = PTBlendOver(WHITE, [rf pixels][i], 255);
              sum += abs(PTR(a) - PTR(b)) + abs(PTG(a) - PTG(b)) + abs(PTB(a) - PTB(b));
            }
          check([r width] == 64 && sum / (3 * n) < 10,
              [NSString stringWithFormat: @"%@ round trip (mean diff %ld)", ext, sum / (3 * n)]);
        }
      else if ([ext isEqual: @"gif"] || [ext isEqual: @"pcx"])
        {
          /* no partial alpha: compare against the composite over white /
           * thresholded alpha */
          int bad = 0;
          for (i = 0; i < n; i++)
            {
              PTPixel a = [f pixels][i], b = [rf pixels][i];
              if (PTA(a) == 255 && a != b) bad++;
            }
          check([r width] == 64 && [r height] == 48 && bad <= (n / 50),
                [NSString stringWithFormat: @"%@ round trip (%d opaque pixels differ)", ext, bad]);
        }
      else
        check(diff == 0 && [r width] == 64,
              [NSString stringWithFormat: @"%@ round trip exact (%d differ)", ext, diff]);
    }
  [doc deleteLayer: nil];

  /* transparency: alpha 0 / 128 / 255 on a transparent canvas */
  {
    NSArray *ax = [NSArray arrayWithObjects: @"png", @"webp", @"tiff", @"painter",
                           @"gif", @"bmp", @"heic", @"avif", nil];
    NSEnumerator *ae = [ax objectEnumerator];
    NSString *x;
    PTImage *t = [[[PTImage alloc] initWithWidth: 8 height: 2 background: 0] autorelease];
    PTPixel *tp = [[t activeLayer] pixels];
    int i;
    for (i = 0; i < 16; i++)
      tp[i] = (i % 4 == 0) ? 0 : (i % 4 == 1) ? PTMakePixel(200, 40, 10, 128)
            : (i % 4 == 2) ? PTMakePixel(10, 200, 40, 255) : PTMakePixel(0, 0, 255, 60);
    while ((x = [ae nextObject]))
      {
        NSString *err = nil;
        PTImage *r = PTReadImageData(PTWriteImageData(t, x, &err), x, &err);
        PTPixel *rp = r ? [[r flattened] pixels] : NULL;
        BOOL ok = rp != NULL;
        BOOL binary = [x isEqual: @"gif"];
        BOOL lossy = [x isEqual: @"heic"] || [x isEqual: @"avif"];
        for (i = 0; ok && i < 16; i++)
          {
            PTPixel a = tp[i], b = rp[i];
            if (lossy)
              ok = abs(PTA(a) - PTA(b)) <= 12;
            else if (binary)
              ok = (PTA(a) < 128) ? PTA(b) == 0
                                  : (PTA(b) == 255 && (a & 0xffffff) == (b & 0xffffff));
            else
              ok = (PTA(a) == 0) ? PTA(b) == 0 : a == b;
          }
        check(ok, [NSString stringWithFormat: @"%@ keeps %@ transparency%@", x,
                            binary ? @"1-bit" : @"full alpha",
                            r ? @"" : [@": " stringByAppendingString: err ? err : @"?"]]);
      }
  }

  /* GIF with > 256 colours goes through median cut */
  {
    PTImage *big = [[[PTImage alloc] initWithWidth: 64 height: 64 background: 0] autorelease];
    PTPixel *p = [[big activeLayer] pixels];
    NSString *err = nil;
    PTImage *r;
    int i;
    for (i = 0; i < 64 * 64; i++)
      p[i] = PTMakePixel(i % 64 * 4, i / 64 * 4, (i * 7) & 255, 255);
    r = PTReadImageData(PTWriteImageData(big, @"gif", &err), @"gif", &err);
    check(r && PTCountColors([[r flattened] pixels], 64 * 64) <= 256
          && PTCountColors([[r flattened] pixels], 64 * 64) > 128,
          @"gif with 4096 colours quantised to <= 256");
  }
}

- (void) stepDocSave
{
  NSError *err = nil;
  BOOL ok;
  [[NSFileManager defaultManager] removeFileAtPath: @"/tmp/pt_doc.painter" handler: nil];
  ok = [doc saveToURL: [NSURL fileURLWithPath: @"/tmp/pt_doc.painter"]
               ofType: @"Painter" forSaveOperation: NSSaveAsOperation error: &err];
  check(ok && [[NSFileManager defaultManager] fileExistsAtPath: @"/tmp/pt_doc.painter"],
        [NSString stringWithFormat: @"document Save As .painter %@", err ? [err description] : @""]);
  check(![doc isDocumentEdited], @"saved document not edited");
  ok = [doc saveToURL: [NSURL fileURLWithPath: @"/tmp/pt_doc.png"]
               ofType: @"PNG" forSaveOperation: NSSaveToOperation error: &err];
  check(ok, @"document Save To .png");
}

- (void) stepDocOpen
{
  NSError *err = nil;
  PTDocument *d = [[NSDocumentController sharedDocumentController]
                    openDocumentWithContentsOfURL: [NSURL fileURLWithPath: @"/tmp/pt_doc.png"]
                                          display: YES error: &err];
  check([d isKindOfClass: [PTDocument class]] && [[d image] width] == 64
        && !memcmp([d compositePixels], [doc compositePixels], 64 * 48 * 4),
        @"open saved png through NSDocumentController");
  [d close];
  [[doc window] makeKeyAndOrderFront: nil];
}

- (void) stepScale
{
  PTImage *img = [doc image];
  PTLayer *l = [[[img activeLayer] copy] autorelease];
  [doc pushUndo: @"Scale"];
  [img scaleTo: 128 : 96 smooth: NO];
  [doc structureChanged];
  check([img width] == 128 && px(81, 41) == [l pixels][20 * 64 + 40], @"scale 200% nearest");
  [doc undo: nil];
  check([[doc image] width] == 64 && [[doc image] height] == 48, @"undo scale");
}

- (void) stepView
{
  PTCanvasView *c = [doc canvas];
  [c setZoom: 4];
  [c zoomIn: nil];
  check([c zoom] == 6, @"zoom in steps");
  [c zoomFit: nil];
  check([c zoom] >= 1, @"zoom to fit");
  [doc toggleMagnifier: nil];
  check([doc magnifier] != nil && [[doc magnifier] zoom] >= 4, @"magnifier split on");
  [doc setSelection: PTMakeRect(40, 5, 11, 8)];
}

- (void) stepDone
{
  NSLog(@"SELFTEST done: %d passed, %d failed", passes, failures);
  if (![[NSUserDefaults standardUserDefaults] boolForKey: @"PTSelfTestStay"])
    {
      /* flush defaults, then leave directly: on this system GNUstep's
       * own terminate path can block on a Distributed Objects reply */
      [[NSUserDefaults standardUserDefaults] synchronize];
      fflush(stderr);
      _exit(failures ? 1 : 0);
    }
}

@end

void PTRunSelfTest(void)
{
  [[PTSelfTester new] run];
}
