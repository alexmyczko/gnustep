/* PTDocument.m - image documents: window, undo, selection, floating
 * selection, clipboard and the Edit / Image / Layer / Colors / Filters /
 * View menu actions. */
#import "PTDocument.h"
#import "PTCanvasView.h"
#import "PTState.h"
#import "PTFormats.h"
#import "PTFilters.h"
#import "PTDialog.h"

NSString *PTDocumentChangedNotification = @"PTDocumentChangedNotification";
NSString *PTDocumentWillChangeNotification = @"PTDocumentWillChangeNotification";

static void willChange(PTDocument *d)
{
  [[NSNotificationCenter defaultCenter]
    postNotificationName: PTDocumentWillChangeNotification object: d];
}

static PTLayer *clipboard = nil;
static PTDocument *lastActive = nil;   /* not retained */
static int clipboardChangeCount = -1;

@interface PTUndoState : NSObject
{
@public
  PTImage *image;
  PTRect sel;
}
@end

@implementation PTUndoState
- (void) dealloc
{
  [image release];
  [super dealloc];
}
@end

/* icons for the window's button strip */
static NSImage *PTStripIcon(int k)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(18, 18)] autorelease];
  NSBezierPath *p;
  int i;
  [img lockFocus];
  [[NSColor colorWithCalibratedWhite: 0.1 alpha: 1] set];
  switch (k)
    {
    case 0:
      [[NSColor colorWithCalibratedRed: 0.15 green: 0.3 blue: 0.75 alpha: 1] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(1, 1, 16, 16)] fill];
      [[NSColor whiteColor] set];
      NSRectFill(NSMakeRect(8, 3, 2, 8));
      NSRectFill(NSMakeRect(8, 12, 2, 2));
      break;
    case 1:
      for (i = 0; i <= 4; i++)
        {
          NSRectFill(NSMakeRect(1 + i * 4, 1, 1, 17));
          NSRectFill(NSMakeRect(1, 1 + i * 4, 17, 1));
        }
      break;
    case 2:
      [[NSColor colorWithCalibratedRed: 0.1 green: 0.35 blue: 1 alpha: 1] set];
      NSFrameRect(NSMakeRect(1, 1, 16, 16));
      NSRectFill(NSMakeRect(9, 1, 1, 16));
      NSRectFill(NSMakeRect(1, 9, 16, 1));
      break;
    case 3:
      NSFrameRect(NSMakeRect(1, 3, 7, 12));
      NSFrameRect(NSMakeRect(10, 3, 7, 12));
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(11, 7, 5, 5)];
      [p stroke];
      break;
    case 4:
      for (i = 0; i < 3; i++)
        {
          [[NSColor colorWithCalibratedWhite: 0.3 + i * 0.25 alpha: 1] set];
          NSRectFill(NSMakeRect(2 + i * 2, 2 + i * 4, 12, 6));
          [[NSColor blackColor] set];
          NSFrameRect(NSMakeRect(2 + i * 2, 2 + i * 4, 12, 6));
        }
      break;
    }
  [img unlockFocus];
  return img;
}

@implementation PTDocument

+ (PTDocument *) currentDocument
{
  id d = [[NSDocumentController sharedDocumentController] currentDocument];
  if ([d isKindOfClass: [PTDocument class]])
    return d;
  /* panels can be key; fall back to the main window's document */
  d = [[NSDocumentController sharedDocumentController]
        documentForWindow: [NSApp mainWindow]];
  if ([d isKindOfClass: [PTDocument class]])
    return d;
  /* no main window (e.g. no window manager): the last one used */
  return lastActive;
}

- (id) init
{
  if ((self = [super init]))
    {
      NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
      int w = [d integerForKey: @"PTNewWidth"], h = [d integerForKey: @"PTNewHeight"];
      int bgMode = [d integerForKey: @"PTNewBackground"];
      PTPixel bg = 0xffffffffu;
      if (w <= 0) w = 320;
      if (h <= 0) h = 200;
      if (bgMode == 1) bg = 0;
      else if (bgMode == 2) bg = [PTState shared]->bg;
      else if (bgMode == 3) bg = [PTState shared]->fg;
      image = [[PTImage alloc] initWithWidth: w height: h background: bg];
      composite = [[NSMutableData alloc] initWithLength: (NSUInteger)w * h * 4];
      [image compositeRect: [image bounds] into: [composite mutableBytes]];
      showGrid = [d objectForKey: @"PTShowGrid"] ? [d boolForKey: @"PTShowGrid"] : YES;
      tileW = [d integerForKey: @"PTTileWidth"];
      tileH = [d integerForKey: @"PTTileHeight"];
      if (tileW <= 0) tileW = 16;
      if (tileH <= 0) tileH = 16;
      [[self undoManager] setLevelsOfUndo:
        [d integerForKey: @"PTUndoLevels"] > 0 ? [d integerForKey: @"PTUndoLevels"] : 40];
    }
  return self;
}

- (void) dealloc
{
  if (lastActive == self)
    lastActive = nil;
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [antsTimer invalidate];
  [canvas detach];
  [magCanvas detach];
  [image release];
  [composite release];
  [floatPix release];
  [floatBase release];
  [window release];
  [super dealloc];
}

- (PTImage *) image { return image; }
- (PTPixel *) compositePixels { return (PTPixel *)[composite mutableBytes]; }
- (NSWindow *) window { return window; }
- (PTCanvasView *) canvas { return canvas; }
- (void) becameActive { lastActive = self; }
- (PTCanvasView *) magnifier { return magCanvas; }

- (NSArray *) canvases
{
  NSMutableArray *a = [NSMutableArray array];
  if (canvas) [a addObject: canvas];
  if (magCanvas) [a addObject: magCanvas];
  return a;
}

- (BOOL) showGrid { return showGrid; }
- (BOOL) showTileGrid { return showTileGrid; }
- (int) tileWidth { return tileW; }
- (int) tileHeight { return tileH; }
- (int) antsPhase { return antsPhase; }

/* ------------------------------------------------------------------ */
/* window                                                               */

- (NSString *) windowNibName { return nil; }

- (NSScrollView *) makeScrollWithCanvas: (PTCanvasView **)cv magnifier: (BOOL)mag
                                  frame: (NSRect)f
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: f] autorelease];
  NSSize cs;
  [sv setHasHorizontalScroller: YES];
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSNoBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  cs = [sv contentSize];
  *cv = [[[PTCanvasView alloc] initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)
                                    document: self magnifier: mag] autorelease];
  [sv setDocumentView: *cv];
  [*cv updateFrameSize];
  return sv;
}

- (void) buildWindow
{
  NSRect scr = [[NSScreen mainScreen] visibleFrame];
  float W = MIN(960, scr.size.width - 620), H = MIN(760, scr.size.height - 60);
  NSView *cv;
  NSArray *lv = [PTCanvasView zoomLevels];
  NSEnumerator *e;
  NSNumber *z;
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  window = [[NSWindow alloc]
             initWithContentRect: NSMakeRect(scr.origin.x + 380, NSMaxY(scr) - H - 40, W, H)
                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                  | NSMiniaturizableWindowMask | NSResizableWindowMask
                         backing: NSBackingStoreBuffered defer: NO];
  [window setMinSize: NSMakeSize(320, 240)];
  [window setAcceptsMouseMovedEvents: YES];
  [window setReleasedWhenClosed: NO];
  cv = [window contentView];

  /* bottom: zoom popup at the left, then the status line */
  zoomPopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(2, 2, 92, 22)
                                          pullsDown: NO] autorelease];
  e = [lv objectEnumerator];
  while ((z = [e nextObject]))
    [zoomPopup addItemWithTitle: [NSString stringWithFormat: @"%g %%",
                                           [z floatValue] * 100]];
  [zoomPopup setTarget: self];
  [zoomPopup setAction: @selector(zoomFromPopup:)];
  [zoomPopup setAutoresizingMask: NSViewMaxXMargin | NSViewMaxYMargin];
  [zoomPopup setFont: [NSFont systemFontOfSize: 11]];
  [cv addSubview: zoomPopup];

  status = [[[NSTextField alloc] initWithFrame: NSMakeRect(100, 4, W - 106, 18)]
             autorelease];
  [status setEditable: NO];
  [status setSelectable: NO];
  [status setBezeled: NO];
  [status setDrawsBackground: NO];
  [status setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [status setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [cv addSubview: status];

  /* top: a strip of icon buttons and the image description */
  {
    struct { int icon; SEL action; NSString *tip; } bt[] = {
      { 0, @selector(imageInfo:), @"Image info" },
      { 1, @selector(toggleGrid:), @"Pixel grid" },
      { 2, @selector(toggleTileGrid:), @"Tile grid" },
      { 3, @selector(toggleMagnifier:), @"Magnifier split" },
      { 4, @selector(showLayersPanel:), @"Layers" },
    };
    int i, x = 3;
    for (i = 0; i < 5; i++)
      {
        NSButton *b = [[[NSButton alloc] initWithFrame:
                          NSMakeRect(x, H - 27, 28, 25)] autorelease];
        [b setImage: PTStripIcon(bt[i].icon)];
        [b setImagePosition: NSImageOnly];
        [b setTarget: self];
        [b setAction: bt[i].action];
        [b setToolTip: bt[i].tip];
        [b setAutoresizingMask: NSViewMinYMargin | NSViewMaxXMargin];
        [cv addSubview: b];
        x += 29;
      }
    info = [[[NSTextField alloc] initWithFrame: NSMakeRect(x + 8, H - 23, W - x - 14, 18)]
             autorelease];
    [info setEditable: NO];
    [info setSelectable: NO];
    [info setBezeled: NO];
    [info setDrawsBackground: NO];
    [info setFont: [NSFont systemFontOfSize: 12]];
    [info setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [cv addSubview: info];
  }

  split = [[[NSSplitView alloc] initWithFrame: NSMakeRect(0, 26, W, H - 26 - 29)]
            autorelease];
  [split setVertical: YES];
  [split setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  scroll = [self makeScrollWithCanvas: &canvas magnifier: NO
                                frame: NSMakeRect(0, 0, W, H - 26 - 29)];
  [split addSubview: scroll];
  [cv addSubview: split];

  [nc addObserver: self selector: @selector(windowResized:)
             name: NSWindowDidResizeNotification object: window];
  [nc addObserver: self selector: @selector(windowResized:)
             name: NSViewFrameDidChangeNotification object: nil];
  [nc addObserver: self selector: @selector(windowWillClose:)
             name: NSWindowWillCloseNotification object: window];
  [nc addObserver: self selector: @selector(noteActive:)
             name: NSWindowDidBecomeKeyNotification object: window];
  [nc addObserver: self selector: @selector(noteActive:)
             name: NSWindowDidBecomeMainNotification object: window];
  [nc addObserver: self selector: @selector(stateChanged:)
             name: PTStateChangedNotification object: nil];

  antsTimer = [NSTimer scheduledTimerWithTimeInterval: 0.3 target: self
                                             selector: @selector(antsTick:)
                                             userInfo: nil repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: antsTimer forMode: NSEventTrackingRunLoopMode];
}

- (void) makeWindowControllers
{
  NSWindowController *wc;
  [self buildWindow];
  wc = [[NSWindowController alloc] initWithWindow: window];
  [self addWindowController: wc];
  [wc setShouldCascadeWindows: YES];
  [wc release];
}

- (void) windowControllerDidLoadNib: (NSWindowController *)wc
{
  [super windowControllerDidLoadNib: wc];
}

- (void) showWindows
{
  NSSize cs;
  float fit, z = 1;
  NSArray *lv = [PTCanvasView zoomLevels];
  int i;
  BOOL first = ![window isVisible];

  [super showWindows];
  lastActive = self;
  if (!first)
    return;
  /* initial zoom: fit, but at most 800% for tiny pixel art */
  cs = [scroll contentSize];
  fit = MIN((cs.width - 16) / [image width], (cs.height - 16) / [image height]);
  fit = MIN(fit, 8);
  for (i = 0; i < (int)[lv count]; i++)
    if ([[lv objectAtIndex: i] floatValue] <= fit)
      z = [[lv objectAtIndex: i] floatValue];
  [canvas setZoom: z aroundImagePoint:
            NSMakePoint([image width] / 2.0, [image height] / 2.0)];
  [canvas centerOnImagePoint: NSMakePoint([image width] / 2.0, [image height] / 2.0)];
  [window makeFirstResponder: canvas];
  [self updateStatus];
}

- (void) windowResized: (NSNotification *)n
{
  if ([n object] == window || [n object] == scroll || [n object] == magScroll
      || [n object] == [scroll contentView] || [n object] == [magScroll contentView])
    {
      [canvas updateFrameSize];
      [magCanvas updateFrameSize];
    }
}

- (void) noteActive: (NSNotification *)n
{
  lastActive = self;
}

- (void) windowWillClose: (NSNotification *)n
{
  willChange(self);
  if (lastActive == self)
    lastActive = nil;
  [antsTimer invalidate];
  antsTimer = nil;
  [canvas cancelStroke];
  [magCanvas cancelStroke];
}

- (void) stateChanged: (NSNotification *)n
{
  /* brush outline / tool may have changed */
  int x, y;
  if ([canvas hoverPoint: &x : &y])
    [canvas setNeedsDisplay: YES];
  [self updateStatus];
}

- (void) antsTick: (NSTimer *)t
{
  NSEnumerator *e;
  PTCanvasView *c;
  if (PTRectIsEmpty(selection))
    return;
  antsPhase = (antsPhase + 2) % 8;
  e = [[self canvases] objectEnumerator];
  while ((c = [e nextObject]))
    {
      NSRect r = [c viewRectForImageRect: selection];
      [c setNeedsDisplayInRect: NSInsetRect(r, -1, -1)];
    }
}

- (void) setStatus: (NSString *)s
{
  [status setStringValue: s ? s : @""];
}

- (void) updateStatus
{
  NSMutableString *s = [NSMutableString string];
  int x, y;
  PTCanvasView *c = canvas;
  if (!status)
    return;
  [info setStringValue: [NSString stringWithFormat:
    @"32-bit RGBA   %d x %d   %d layer%@   active: %@",
    [image width], [image height], [image layerCount],
    [image layerCount] == 1 ? @"" : @"s", [[image activeLayer] name]]];
  if ([magCanvas hoverPoint: &x : &y])
    c = magCanvas;
  if ([c hoverPoint: &x : &y] && x >= 0 && y >= 0
      && x < [image width] && y < [image height])
    [s appendFormat: @"%4d,%-4d %@  ", x, y,
       PTHexForPixel([self compositePixels][y * [image width] + x])];
  [s appendFormat: @"%@", PTToolName([PTState shared]->tool)];
  if (!PTRectIsEmpty(selection))
    [s appendFormat: @"  sel %d,%d %dx%d%@", selection.x, selection.y,
       selection.w, selection.h, floatPix ? @" (floating)" : @""];
  [status setStringValue: s];
}

- (void) updateZoomPopup
{
  NSArray *lv = [PTCanvasView zoomLevels];
  int i;
  for (i = 0; i < (int)[lv count]; i++)
    if (fabs([[lv objectAtIndex: i] floatValue] - [canvas zoom]) < 0.001)
      [zoomPopup selectItemAtIndex: i];
}

- (void) zoomFromPopup: (id)sender
{
  [canvas setZoom: [[[PTCanvasView zoomLevels]
                      objectAtIndex: [sender indexOfSelectedItem]] floatValue]];
}

/* ------------------------------------------------------------------ */
/* change propagation                                                   */

- (void) imageChanged: (PTRect)dirty
{
  NSEnumerator *e;
  PTCanvasView *c;
  dirty = PTIntersectRect(dirty, [image bounds]);
  if (PTRectIsEmpty(dirty))
    return;
  [image compositeRect: dirty into: [self compositePixels]];
  e = [[self canvases] objectEnumerator];
  while ((c = [e nextObject]))
    [c invalidateImageRect: dirty];
}

- (void) structureChanged
{
  NSUInteger need = (NSUInteger)[image width] * [image height] * 4;
  if ([composite length] != need)
    [composite setLength: need];
  [image compositeRect: [image bounds] into: [self compositePixels]];
  selection = PTIntersectRect(selection, [image bounds]);
  [canvas resetHover];
  [magCanvas resetHover];
  [canvas updateFrameSize];
  [magCanvas updateFrameSize];
  [canvas setNeedsDisplay: YES];
  [magCanvas setNeedsDisplay: YES];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: PTDocumentChangedNotification object: self];
  [self updateStatus];
}

- (void) layersChanged
{
  [self structureChanged];
}

/* ------------------------------------------------------------------ */
/* undo                                                                 */

- (PTUndoState *) captureState
{
  PTUndoState *s = [[PTUndoState new] autorelease];
  s->image = [image copy];
  s->sel = selection;
  return s;
}

- (void) pushUndo: (NSString *)name
{
  NSUndoManager *um = [self undoManager];
  willChange(self);
  [self anchorFloat];
  [um registerUndoWithTarget: self selector: @selector(restoreState:)
                      object: [self captureState]];
  [um setActionName: name];
  [self updateChangeCount: NSChangeDone];
}

- (void) restoreState: (PTUndoState *)s
{
  NSUndoManager *um = [self undoManager];
  willChange(self);
  [canvas cancelStroke];
  [magCanvas cancelStroke];
  [um registerUndoWithTarget: self selector: @selector(restoreState:)
                      object: [self captureState]];
  [self updateChangeCount: [um isUndoing] ? NSChangeUndone : NSChangeDone];
  DESTROY(floatPix);
  DESTROY(floatBase);
  ASSIGN(image, s->image);
  selection = s->sel;
  [self structureChanged];
}

/* ------------------------------------------------------------------ */
/* selection and floating selection                                     */

- (PTRect) selection { return selection; }

- (void) invalidateSelection
{
  NSEnumerator *e = [[self canvases] objectEnumerator];
  PTCanvasView *c;
  while ((c = [e nextObject]))
    [c invalidateImageRect: selection];
}

- (void) setSelection: (PTRect)r
{
  if (floatPix && !(r.x == selection.x && r.y == selection.y
                    && r.w == selection.w && r.h == selection.h))
    [self anchorFloat];
  [self invalidateSelection];
  selection = PTIntersectRect(r, [image bounds]);
  [self invalidateSelection];
  [self updateStatus];
}

- (PTRect) paintClip
{
  return PTRectIsEmpty(selection) ? [image bounds] : selection;
}

- (BOOL) hasFloat { return floatPix != nil; }

- (PTRect) floatRect
{
  return floatPix ? PTMakeRect(floatX, floatY, [floatPix width], [floatPix height])
                  : PTMakeRect(0, 0, 0, 0);
}

- (void) renderFloatFrom: (PTRect)old
{
  PTLayer *l = [image activeLayer];
  PTRect r = PTIntersectRect(PTUnionRect(old, [self floatRect]), [image bounds]);
  PTPixel *px = [l pixels];
  const PTPixel *b = [floatBase bytes];
  int w = [l width], y;
  for (y = r.y; y < r.y + r.h; y++)
    memcpy(px + y * w + r.x, b + y * w + r.x, sizeof(PTPixel) * r.w);
  [l drawLayer: floatPix atX: floatX y: floatY over: YES];
  [self invalidateSelection];
  selection = PTIntersectRect([self floatRect], [image bounds]);
  [self imageChanged: r];
  [self invalidateSelection];
  [self updateStatus];
}

- (void) floatLayer: (PTLayer *)fl atX: (int)x y: (int)y
{
  PTLayer *l;
  NSMutableData *b;
  [self pushUndo: @"Paste"];
  l = [image activeLayer];
  b = [[l data] mutableCopy];
  ASSIGN(floatBase, b);
  [b release];
  ASSIGN(floatPix, fl);
  floatX = x;
  floatY = y;
  [self renderFloatFrom: [self floatRect]];
}

- (void) liftSelection
{
  PTLayer *l, *fl;
  PTRect r;
  NSMutableData *b;
  [self pushUndo: @"Move"];
  l = [image activeLayer];
  r = PTRectIsEmpty(selection) ? [image bounds] : selection;
  fl = [l copyRect: r];
  if (fl == nil)
    return;
  [l fill: 0 rect: r];
  b = [[l data] mutableCopy];
  ASSIGN(floatBase, b);
  [b release];
  ASSIGN(floatPix, fl);
  floatX = r.x;
  floatY = r.y;
  [self renderFloatFrom: r];
}

- (void) moveFloatBy: (int)dx : (int)dy
{
  PTRect old;
  if (!floatPix)
    return;
  old = [self floatRect];
  floatX += dx;
  floatY += dy;
  [self renderFloatFrom: old];
}

- (void) anchorFloat
{
  if (!floatPix)
    return;
  DESTROY(floatPix);
  DESTROY(floatBase);
  [self invalidateSelection];
  [self updateStatus];
}

- (void) anchorSelection: (id)sender
{
  [self anchorFloat];
}

/* ------------------------------------------------------------------ */
/* files                                                                */

- (NSString *) extensionForType: (NSString *)type
{
  NSArray *exts = [[NSDocumentController sharedDocumentController]
                    fileExtensionsFromType: type];
  if ([exts count])
    return [exts objectAtIndex: 0];
  if ([self fileName])
    return [[self fileName] pathExtension];
  return @"png";
}

- (BOOL) loadData: (NSData *)data ofType: (NSString *)type error: (NSString **)msg
{
  NSString *ext = [self fileName] ? [[self fileName] pathExtension]
                                  : [self extensionForType: type];
  PTImage *img = PTReadImageData(data, ext, msg);
  if (img == nil)
    return NO;
  ASSIGN(image, img);
  selection = PTMakeRect(0, 0, 0, 0);
  DESTROY(floatPix);
  DESTROY(floatBase);
  [self structureChanged];
  [[self undoManager] removeAllActions];
  return YES;
}

- (BOOL) readFromData: (NSData *)data ofType: (NSString *)type error: (NSError **)error
{
  NSString *msg = nil;
  if ([self loadData: data ofType: type error: &msg])
    return YES;
  if (error)
    *error = [NSError errorWithDomain: @"Painter" code: 1
               userInfo: [NSDictionary dictionaryWithObject: msg ? msg : @"Unreadable file."
                                                     forKey: NSLocalizedDescriptionKey]];
  return NO;
}

- (BOOL) loadDataRepresentation: (NSData *)data ofType: (NSString *)type
{
  NSString *msg = nil;
  if ([self loadData: data ofType: type error: &msg])
    return YES;
  NSRunAlertPanel(@"Painter", @"%@", @"OK", nil, nil, msg ? msg : @"Unreadable file.");
  return NO;
}

- (NSData *) dataOfType: (NSString *)type error: (NSError **)error
{
  NSString *msg = nil;
  NSData *d;
  [self anchorFloat];
  d = PTWriteImageData(image, [self extensionForType: type], &msg);
  if (d == nil && error)
    *error = [NSError errorWithDomain: @"Painter" code: 2
               userInfo: [NSDictionary dictionaryWithObject: msg ? msg : @"Could not save."
                                                     forKey: NSLocalizedDescriptionKey]];
  return d;
}

- (NSData *) dataRepresentationOfType: (NSString *)type
{
  return [self dataOfType: type error: NULL];
}

- (void) exportImage: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *base = [self fileName] ? [[[self fileName] lastPathComponent]
                                       stringByDeletingPathExtension]
                                   : [self displayName];
  [sp setTitle: @"Export Image"];
  [sp setAllowedFileTypes: [NSArray arrayWithObjects: @"png", @"gif", @"webp",
                                    @"heic", @"avif", @"bmp", @"pcx", @"tiff", @"jpg", nil]];
  [sp setAllowsOtherFileTypes: YES];
  if ([sp runModalForDirectory: nil file: [base stringByAppendingPathExtension: @"png"]]
      == NSOKButton)
    {
      NSString *path = [sp filename], *msg = nil;
      NSString *ext = [path pathExtension];
      NSData *d;
      if ([ext length] == 0 || PTFormatIsLayered(ext))
        {
          path = [path stringByAppendingPathExtension: @"png"];
          ext = @"png";
        }
      [self anchorFloat];
      d = PTWriteImageData(image, ext, &msg);
      if (d == nil || ![d writeToFile: path atomically: YES])
        NSRunAlertPanel(@"Export", @"Could not export %@: %@", @"OK", nil, nil,
                        path, msg ? msg : @"write failed");
      else
        [self setStatus: [NSString stringWithFormat: @"Exported %@", path]];
    }
}

/* ------------------------------------------------------------------ */
/* Edit                                                                 */

- (PTRect) opRect
{
  return PTRectIsEmpty(selection) ? [image bounds] : selection;
}

- (void) copy: (id)sender
{
  PTLayer *l;
  NSPasteboard *pb;
  [self anchorFloat];
  l = [[image activeLayer] copyRect: [self opRect]];
  if (l == nil)
    return;
  ASSIGN(clipboard, l);
  NS_DURING
    {
      NSData *png = PTPNGDataForLayer(l);
      pb = [NSPasteboard generalPasteboard];
      [pb declareTypes: [NSArray arrayWithObject: NSTIFFPboardType] owner: nil];
      {
        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData: png];
        [pb setData: [rep TIFFRepresentation] forType: NSTIFFPboardType];
      }
      clipboardChangeCount = [pb changeCount];
    }
  NS_HANDLER
    clipboardChangeCount = -1;
  NS_ENDHANDLER
}

- (void) delete: (id)sender
{
  PTRect r = [self opRect];
  if (floatPix)
    {
      /* drop the floating pixels: back to the base */
      PTRect fr = [self floatRect];
      PTLayer *l = [image activeLayer];
      memcpy([l pixels], [floatBase bytes], [floatBase length]);
      DESTROY(floatPix);
      DESTROY(floatBase);
      [self imageChanged: fr];
      [self invalidateSelection];
      return;
    }
  [self pushUndo: @"Clear"];
  [[image activeLayer] fill: 0 rect: r];
  [self imageChanged: r];
}

- (void) cut: (id)sender
{
  [self copy: sender];
  [self delete: sender];
}

- (PTLayer *) clipboardLayer
{
  PTLayer *l = clipboard;
  NS_DURING
    {
      NSPasteboard *pb = [NSPasteboard generalPasteboard];
      if ([pb changeCount] != clipboardChangeCount
          && [[pb types] containsObject: NSTIFFPboardType])
        {
          PTLayer *ext = PTLayerFromBitmapData([pb dataForType: NSTIFFPboardType]);
          if (ext)
            l = ext;
        }
    }
  NS_HANDLER
  NS_ENDHANDLER
  return l;
}

- (void) paste: (id)sender
{
  PTLayer *l = [self clipboardLayer];
  int x, y;
  if (l == nil)
    {
      NSBeep();
      return;
    }
  if (!PTRectIsEmpty(selection))
    {
      x = selection.x;
      y = selection.y;
    }
  else
    {
      PTRect v = [canvas visibleImageRect];
      x = v.x + MAX(0, (v.w - [l width]) / 2);
      y = v.y + MAX(0, (v.h - [l height]) / 2);
    }
  [self floatLayer: [[l copy] autorelease] atX: x y: y];
}

- (void) pasteAsNewLayer: (id)sender
{
  PTLayer *l = [self clipboardLayer], *nl;
  if (l == nil)
    {
      NSBeep();
      return;
    }
  [self pushUndo: @"Paste as New Layer"];
  nl = [image addLayerNamed: @"Pasted" above: [image activeIndex]];
  [nl drawLayer: l atX: PTRectIsEmpty(selection) ? 0 : selection.x
              y: PTRectIsEmpty(selection) ? 0 : selection.y over: NO];
  [self structureChanged];
}

- (void) pasteAsNewImage: (id)sender
{
  PTLayer *l = [self clipboardLayer];
  PTDocument *d;
  NSError *err = nil;
  if (l == nil)
    {
      NSBeep();
      return;
    }
  d = [[NSDocumentController sharedDocumentController]
        openUntitledDocumentAndDisplay: NO error: &err];
  if (![d isKindOfClass: [PTDocument class]])
    return;
  [d->image release];
  d->image = [[PTImage alloc] initWithWidth: [l width] height: [l height] background: 0];
  [[d->image activeLayer] drawLayer: l atX: 0 y: 0 over: NO];
  [d structureChanged];
  [d showWindows];
}

- (void) fillRegionWith: (PTPixel)p name: (NSString *)n
{
  PTRect r = [self opRect];
  PTLayer *l;
  int x, y, w;
  int op = [PTState shared]->opacity * 255 / 100;
  PTPixel *px;
  [self pushUndo: n];
  l = [image activeLayer];
  px = [l pixels];
  w = [l width];
  for (y = r.y; y < r.y + r.h; y++)
    for (x = r.x; x < r.x + r.w; x++)
      px[y * w + x] = PTBlendOver(px[y * w + x], p, op);
  [self imageChanged: r];
}

- (void) fillWithFG: (id)sender { [self fillRegionWith: [PTState shared]->fg name: @"Fill with FG"]; }
- (void) fillWithBG: (id)sender { [self fillRegionWith: [PTState shared]->bg name: @"Fill with BG"]; }

- (void) selectAll: (id)sender { [self setSelection: [image bounds]]; }
- (void) selectNone: (id)sender { [self anchorFloat]; [self setSelection: PTMakeRect(0, 0, 0, 0)]; }

- (void) cropToSelection: (id)sender
{
  PTRect r = selection;
  if (PTRectIsEmpty(r))
    {
      NSBeep();
      return;
    }
  [self pushUndo: @"Crop"];
  [image cropTo: r];
  selection = PTMakeRect(0, 0, 0, 0);
  [self structureChanged];
}

- (void) cropToContent: (id)sender
{
  PTPixel *c = [self compositePixels];
  int w = [image width], h = [image height], x, y;
  int x0 = w, y0 = h, x1 = -1, y1 = -1;
  PTPixel corner = c[0];
  /* trim borders that are transparent or equal to the top-left colour */
  for (y = 0; y < h; y++)
    for (x = 0; x < w; x++)
      {
        PTPixel p = c[y * w + x];
        if (PTA(p) != 0 && p != corner)
          {
            if (x < x0) x0 = x;
            if (x > x1) x1 = x;
            if (y < y0) y0 = y;
            if (y > y1) y1 = y;
          }
      }
  if (x1 < 0 || (x0 == 0 && y0 == 0 && x1 == w - 1 && y1 == h - 1))
    {
      NSBeep();
      return;
    }
  [self pushUndo: @"Crop to Content"];
  [image cropTo: PTMakeRect(x0, y0, x1 - x0 + 1, y1 - y0 + 1)];
  selection = PTMakeRect(0, 0, 0, 0);
  [self structureChanged];
}

- (void) grabBrush: (id)sender
{
  PTLayer *l;
  PTRect r = selection;
  if (PTRectIsEmpty(r))
    {
      NSRunAlertPanel(@"Grab Brush", @"Select an area first; it becomes the brush.",
                      @"OK", nil, nil);
      return;
    }
  [self anchorFloat];
  l = [[image activeLayer] copyRect: r];
  if (r.w > 256 || r.h > 256)
    l = [l copyRect: PTMakeRect(0, 0, MIN(r.w, 256), MIN(r.h, 256))];
  [[PTState shared] setCustomBrush: l];
  if ([PTState shared]->tool != PTToolBrush && [PTState shared]->tool != PTToolLine
      && [PTState shared]->tool != PTToolRect && [PTState shared]->tool != PTToolEllipse)
    [[PTState shared] setTool: PTToolBrush];
  [self setStatus: [NSString stringWithFormat: @"Brush grabbed: %d x %d", [l width], [l height]]];
}

/* ------------------------------------------------------------------ */
/* Image                                                                */

- (void) canvasSize: (id)sender
{
  NSArray *anchors = [NSArray arrayWithObjects: @"Centre", @"Top left", @"Top right",
                              @"Bottom left", @"Bottom right", nil];
  NSDictionary *v = [PTDialog runTitle: @"Canvas Size"
    message: [NSString stringWithFormat: @"Current size: %d x %d",
                       [image width], [image height]]
     fields: [NSArray arrayWithObjects:
               PTIntField(@"w", @"Width:", [image width], 1, 16384),
               PTIntField(@"h", @"Height:", [image height], 1, 16384),
               PTPopupField(@"a", @"Anchor:", anchors, 0), nil]];
  int w, h, a, ox = 0, oy = 0;
  if (!v)
    return;
  w = [[v objectForKey: @"w"] intValue];
  h = [[v objectForKey: @"h"] intValue];
  a = [[v objectForKey: @"a"] intValue];
  if (a == 0) { ox = (w - [image width]) / 2; oy = (h - [image height]) / 2; }
  else if (a == 2) ox = w - [image width];
  else if (a == 3) oy = h - [image height];
  else if (a == 4) { ox = w - [image width]; oy = h - [image height]; }
  [self pushUndo: @"Canvas Size"];
  [image resizeCanvasTo: w : h offsetX: ox y: oy];
  [self structureChanged];
}

- (void) scaleImage: (id)sender
{
  NSDictionary *v = [PTDialog runTitle: @"Scale Image"
    message: [NSString stringWithFormat:
      @"Current size: %d x %d. Use a percentage, or 0 to use width/height.",
      [image width], [image height]]
     fields: [NSArray arrayWithObjects:
               PTIntField(@"p", @"Percent:", 0, 0, 6400),
               PTIntField(@"w", @"Width:", [image width], 1, 16384),
               PTIntField(@"h", @"Height:", [image height], 1, 16384),
               PTBoolField(@"k", @"Keep aspect ratio", YES),
               PTPopupField(@"m", @"Method:", [NSArray arrayWithObjects:
                 @"Nearest (pixel art)", @"Smooth", nil], 0), nil]];
  int w, h, p;
  if (!v)
    return;
  p = [[v objectForKey: @"p"] intValue];
  w = [[v objectForKey: @"w"] intValue];
  h = [[v objectForKey: @"h"] intValue];
  if (p > 0)
    {
      w = MAX(1, [image width] * p / 100);
      h = MAX(1, [image height] * p / 100);
    }
  else if ([[v objectForKey: @"k"] boolValue])
    {
      if (w != [image width])
        h = MAX(1, (int)lround((double)w * [image height] / [image width]));
      else if (h != [image height])
        w = MAX(1, (int)lround((double)h * [image width] / [image height]));
    }
  if (w == [image width] && h == [image height])
    return;
  [self pushUndo: @"Scale Image"];
  [image scaleTo: w : h smooth: [[v objectForKey: @"m"] intValue] == 1];
  selection = PTMakeRect(0, 0, 0, 0);
  [self structureChanged];
}

- (void) geometry: (NSString *)name block: (int)op
{
  [self pushUndo: name];
  switch (op)
    {
    case 0: [image flipHorizontal]; break;
    case 1: [image flipVertical]; break;
    case 2: [image rotate: 1]; break;
    case 3: [image rotate: 3]; break;
    case 4: [image rotate: 2]; break;
    }
  selection = PTMakeRect(0, 0, 0, 0);
  [self structureChanged];
}

- (void) flipHorizontal: (id)sender { [self geometry: @"Flip Horizontally" block: 0]; }
- (void) flipVertical: (id)sender { [self geometry: @"Flip Vertically" block: 1]; }
- (void) rotateCW: (id)sender { [self geometry: @"Rotate 90 CW" block: 2]; }
- (void) rotateCCW: (id)sender { [self geometry: @"Rotate 90 CCW" block: 3]; }
- (void) rotate180: (id)sender { [self geometry: @"Rotate 180" block: 4]; }

- (void) flattenImage: (id)sender
{
  if ([image layerCount] < 2)
    return;
  [self pushUndo: @"Flatten"];
  [image flatten];
  [self structureChanged];
}

- (void) imageInfo: (id)sender
{
  PTLayer *f = [image flattened];
  NSRunAlertPanel(@"Image Info",
    @"Size: %d x %d pixels\nLayers: %d\nUnique colours (composite): %d\nFile: %@",
    @"OK", nil, nil, [image width], [image height], [image layerCount],
    PTCountColors([f pixels], [f width] * [f height]),
    [self fileName] ? [self fileName] : @"(not saved)");
}

/* ------------------------------------------------------------------ */
/* Layers                                                               */

- (void) selectLayer: (int)i
{
  if (i == [image activeIndex])
    return;
  willChange(self);
  [self anchorFloat];
  [image setActiveIndex: i];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: PTDocumentChangedNotification object: self];
  [self updateStatus];
}

- (void) setLayer: (int)i visible: (BOOL)v
{
  if (i < 0 || i >= [image layerCount] || [[image layerAtIndex: i] visible] == v)
    return;
  [self pushUndo: v ? @"Show Layer" : @"Hide Layer"];
  [[image layerAtIndex: i] setVisible: v];
  [self layersChanged];
}

- (void) setLayer: (int)i name: (NSString *)n
{
  if (i < 0 || i >= [image layerCount] || [[[image layerAtIndex: i] name] isEqual: n])
    return;
  [self pushUndo: @"Rename Layer"];
  [[image layerAtIndex: i] setName: n];
  [self layersChanged];
}

- (void) setLayer: (int)i opacity: (int)o
{
  if (i < 0 || i >= [image layerCount] || [[image layerAtIndex: i] opacity] == o)
    return;
  /* coalesce slider drags into one undo step */
  if (![[[self undoManager] undoActionName] isEqual: @"Layer Opacity"]
      || ![[self undoManager] canUndo])
    [self pushUndo: @"Layer Opacity"];
  [[image layerAtIndex: i] setOpacity: o];
  [image compositeRect: [image bounds] into: [self compositePixels]];
  [canvas setNeedsDisplay: YES];
  [magCanvas setNeedsDisplay: YES];
}

- (void) setLayer: (int)i mode: (int)m
{
  if (i < 0 || i >= [image layerCount] || [[image layerAtIndex: i] mode] == m)
    return;
  [self pushUndo: @"Layer Mode"];
  [[image layerAtIndex: i] setMode: m];
  [self layersChanged];
}

- (void) newLayer: (id)sender
{
  [self pushUndo: @"New Layer"];
  [image addLayerNamed: [NSString stringWithFormat: @"Layer %d", [image layerCount]]
                 above: [image activeIndex]];
  [self structureChanged];
}

- (void) duplicateLayer: (id)sender
{
  PTLayer *l;
  [self pushUndo: @"Duplicate Layer"];
  l = [[image activeLayer] copy];
  [l setName: [[l name] stringByAppendingString: @" copy"]];
  [[image layers] insertObject: l atIndex: [image activeIndex] + 1];
  [l release];
  [image setActiveIndex: [image activeIndex] + 1];
  [self structureChanged];
}

- (void) deleteLayer: (id)sender
{
  if ([image layerCount] < 2)
    {
      NSBeep();
      return;
    }
  [self pushUndo: @"Delete Layer"];
  [image removeLayerAtIndex: [image activeIndex]];
  [self structureChanged];
}

- (void) raiseLayer: (id)sender
{
  int i = [image activeIndex];
  if (i >= [image layerCount] - 1)
    return;
  [self pushUndo: @"Raise Layer"];
  [image moveLayerFrom: i to: i + 1];
  [self structureChanged];
}

- (void) lowerLayer: (id)sender
{
  int i = [image activeIndex];
  if (i <= 0)
    return;
  [self pushUndo: @"Lower Layer"];
  [image moveLayerFrom: i to: i - 1];
  [self structureChanged];
}

- (void) mergeDown: (id)sender
{
  if ([image activeIndex] <= 0)
    {
      NSBeep();
      return;
    }
  [self pushUndo: @"Merge Down"];
  [image mergeDown: [image activeIndex]];
  [self structureChanged];
}

- (void) layerProperties: (id)sender
{
  PTLayer *l = [image activeLayer];
  NSMutableArray *modes = [NSMutableArray array];
  NSDictionary *v;
  int m, a = [image activeIndex];
  for (m = 0; m < PTBlendCount; m++)
    [modes addObject: PTBlendModeName(m)];
  v = [PTDialog runTitle: @"Layer Properties" message: nil
                  fields: [NSArray arrayWithObjects:
                    PTTextField(@"n", @"Name:", [l name]),
                    PTIntField(@"o", @"Opacity %:", (int)lround([l opacity] * 100 / 255.0), 0, 100),
                    PTPopupField(@"m", @"Mode:", modes, [l mode]),
                    PTBoolField(@"v", @"Visible", [l visible]), nil]];
  if (!v)
    return;
  [self pushUndo: @"Layer Properties"];
  [l setName: [v objectForKey: @"n"]];
  [l setOpacity: (int)lround([[v objectForKey: @"o"] intValue] * 255 / 100.0)];
  [l setMode: [[v objectForKey: @"m"] intValue]];
  [l setVisible: [[v objectForKey: @"v"] boolValue]];
  [image setActiveIndex: a];
  [self layersChanged];
}

- (void) layerFromSelection: (id)sender
{
  PTLayer *src, *nl;
  PTRect r = [self opRect];
  [self anchorFloat];
  src = [[image activeLayer] copyRect: r];
  if (!src)
    return;
  [self pushUndo: @"Layer from Selection"];
  nl = [image addLayerNamed: @"Selection" above: [image activeIndex]];
  [nl drawLayer: src atX: r.x y: r.y over: NO];
  [self structureChanged];
}

- (void) flipLayerHorizontal: (id)sender
{
  [self pushUndo: @"Flip Layer"];
  PTFlipLayer([image activeLayer], YES);
  [self imageChanged: [image bounds]];
}

- (void) flipLayerVertical: (id)sender
{
  [self pushUndo: @"Flip Layer"];
  PTFlipLayer([image activeLayer], NO);
  [self imageChanged: [image bounds]];
}

/* ------------------------------------------------------------------ */
/* Colors / Filters                                                     */

#define FILTER(nm, body) do { \
    PTRect r_ = [self opRect]; PTLayer *L; [self pushUndo: nm]; \
    L = [image activeLayer]; { PTRect R = r_; body; } \
    [self imageChanged: r_]; } while (0)

- (void) invertColors: (id)sender { FILTER(@"Invert", PTFilterInvert(L, R)); }
- (void) desaturate: (id)sender { FILTER(@"Desaturate", PTFilterDesaturate(L, R)); }

- (void) generatePalette: (id)sender
{
  PTState *st = [PTState shared];
  NSDictionary *v = [PTDialog runTitle: @"Palette from Image"
    message: @"Builds an optimised palette (median cut) from the composite image."
    fields: [NSArray arrayWithObject: PTIntField(@"n", @"Colours:", 16, 2, 256)]];
  PTPixel pal[256];
  PTLayer *f;
  int n;
  if (!v)
    return;
  f = [image flattened];
  n = PTMedianCut([f pixels], [f width] * [f height],
                  [[v objectForKey: @"n"] intValue], pal);
  [st setPalette: pal count: n];
  [self setStatus: [NSString stringWithFormat: @"Palette: %d colours", n]];
}

/* ------------------------------------------------------------------ */
/* View                                                                 */

- (void) zoomIn: (id)sender { [canvas zoomIn: sender]; }
- (void) zoomOut: (id)sender { [canvas zoomOut: sender]; }
- (void) actualSize: (id)sender { [canvas setZoom: 1]; }
- (void) zoomToFit: (id)sender { [canvas zoomFit: sender]; }

- (void) toggleGrid: (id)sender
{
  showGrid = !showGrid;
  [[NSUserDefaults standardUserDefaults] setBool: showGrid forKey: @"PTShowGrid"];
  [canvas setNeedsDisplay: YES];
  [magCanvas setNeedsDisplay: YES];
}

- (void) showLayersPanel: (id)sender
{
  [NSApp sendAction: @selector(showLayers:) to: nil from: sender];
}

- (void) toggleTileGrid: (id)sender
{
  showTileGrid = !showTileGrid;
  [canvas setNeedsDisplay: YES];
  [magCanvas setNeedsDisplay: YES];
}

- (void) tileGridSize: (id)sender
{
  NSDictionary *v = [PTDialog runTitle: @"Tile Grid" message: nil
    fields: [NSArray arrayWithObjects:
      PTIntField(@"w", @"Tile width:", tileW, 1, 1024),
      PTIntField(@"h", @"Tile height:", tileH, 1, 1024), nil]];
  if (!v)
    return;
  tileW = [[v objectForKey: @"w"] intValue];
  tileH = [[v objectForKey: @"h"] intValue];
  [[NSUserDefaults standardUserDefaults] setInteger: tileW forKey: @"PTTileWidth"];
  [[NSUserDefaults standardUserDefaults] setInteger: tileH forKey: @"PTTileHeight"];
  showTileGrid = YES;
  [canvas setNeedsDisplay: YES];
  [magCanvas setNeedsDisplay: YES];
}

- (void) toggleMagnifier: (id)sender
{
  NSRect f = [split bounds];
  if (magScroll)
    {
      [magCanvas detach];
      [magScroll removeFromSuperview];
      magScroll = nil;
      magCanvas = nil;
      [split adjustSubviews];
      [canvas updateFrameSize];
      return;
    }
  [scroll setFrameSize: NSMakeSize(f.size.width * 0.4, f.size.height)];
  magScroll = [self makeScrollWithCanvas: &magCanvas magnifier: YES
                                   frame: NSMakeRect(0, 0, f.size.width * 0.6 - 10,
                                                     f.size.height)];
  [split addSubview: magScroll];
  [split adjustSubviews];
  [canvas updateFrameSize];
  [magCanvas setZoom: MAX(4, [canvas zoom] * 4) aroundImagePoint:
               NSMakePoint([image width] / 2.0, [image height] / 2.0)];
  [magCanvas centerOnImagePoint: NSMakePoint([image width] / 2.0, [image height] / 2.0)];
  [canvas setNeedsDisplay: YES];
}

- (void) undo: (id)sender
{
  [canvas cancelStroke];
  if ([[self undoManager] canUndo])
    [[self undoManager] undo];
}

- (void) redo: (id)sender
{
  if ([[self undoManager] canRedo])
    [[self undoManager] redo];
}

- (BOOL) validateMenuItem: (id <NSMenuItem>)item
{
  SEL a = [item action];
  if (a == @selector(undo:))
    {
      NSUndoManager *um = [self undoManager];
      [item setTitle: [um canUndo] ? [um undoMenuItemTitle] : @"Undo"];
      return [um canUndo];
    }
  if (a == @selector(redo:))
    {
      NSUndoManager *um = [self undoManager];
      [item setTitle: [um canRedo] ? [um redoMenuItemTitle] : @"Redo"];
      return [um canRedo];
    }
  if (a == @selector(toggleGrid:))
    [item setState: showGrid ? NSOnState : NSOffState];
  else if (a == @selector(toggleTileGrid:))
    [item setState: showTileGrid ? NSOnState : NSOffState];
  else if (a == @selector(toggleMagnifier:))
    [item setState: magScroll ? NSOnState : NSOffState];
  else if (a == @selector(cropToSelection:) || a == @selector(grabBrush:))
    return !PTRectIsEmpty(selection);
  else if (a == @selector(anchorSelection:))
    return floatPix != nil;
  else if (a == @selector(mergeDown:) || a == @selector(lowerLayer:))
    return [image activeIndex] > 0;
  else if (a == @selector(raiseLayer:))
    return [image activeIndex] < [image layerCount] - 1;
  else if (a == @selector(deleteLayer:) || a == @selector(flattenImage:))
    return [image layerCount] > 1;
  return [super validateMenuItem: item];
}

@end
