/* Painter.app - a pixel art and raster paint program for GNUstep, in the
 * spirit of GrafX2 (palette work, grabbed brushes, magnifier split, dithered
 * gradients, mirror drawing, PCX/GIF/BMP) and GIMP (layers with blend modes,
 * selections, floating paste, filters).
 *
 * The app controller builds the menus, owns the panels and runs the
 * New Image dialog. */
#import "PTAppController.h"
#import "PTDocument.h"
#import "PTCanvasView.h"
#import "PTState.h"
#import "PTPanels.h"
#import "PTDialog.h"
#import "PTFilterInspector.h"

static NSMenuItem *addItem(NSMenu *m, NSString *t, SEL a, NSString *k)
{
  return [m addItemWithTitle: t action: a keyEquivalent: k ? k : @""];
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  NSMenuItem *it = addItem(parent, title, NULL, nil);
  [parent setSubmenu: m forItem: it];
  return m;
}

@implementation PTAppController

- (void) buildMenus
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"Painter"] autorelease];
  NSMenu *m;
  NSMenuItem *it;
  int t;

  m = submenu(main, @"Info");
  it = addItem(m, @"Info Panel...", @selector(showInfoPanel:), nil);
  [it setTarget: self];
  addItem(m, @"Preferences...", @selector(showPreferences:), nil);
  addItem(m, @"Keyboard Help...", @selector(showKeyHelp:), @"?");

  m = submenu(main, @"Document");
  addItem(m, @"New...", @selector(newImage:), @"n");
  addItem(m, @"Open...", @selector(openDocument:), @"o");
  addItem(m, @"Save", @selector(saveDocument:), @"s");
  addItem(m, @"Save As...", @selector(saveDocumentAs:), @"S");
  addItem(m, @"Export...", @selector(exportImage:), @"e");
  addItem(m, @"Revert to Saved", @selector(revertDocumentToSaved:), nil);
  addItem(m, @"Close", @selector(performClose:), @"w");

  m = submenu(main, @"Edit");
  addItem(m, @"Undo", @selector(undo:), @"z");
  addItem(m, @"Redo", @selector(redo:), @"Z");
  addItem(m, @"Cut", @selector(cut:), @"x");
  addItem(m, @"Copy", @selector(copy:), @"c");
  addItem(m, @"Paste", @selector(paste:), @"v");
  addItem(m, @"Paste as New Layer", @selector(pasteAsNewLayer:), @"V");
  addItem(m, @"Paste as New Image", @selector(pasteAsNewImage:), nil);
  addItem(m, @"Clear", @selector(delete:), nil);
  addItem(m, @"Fill with Foreground", @selector(fillWithFG:), @",");
  addItem(m, @"Fill with Background", @selector(fillWithBG:), @".");
  addItem(m, @"Select All", @selector(selectAll:), @"a");
  addItem(m, @"Select None", @selector(selectNone:), @"A");
  addItem(m, @"Anchor Floating Selection", @selector(anchorSelection:), @"k");
  addItem(m, @"Crop to Selection", @selector(cropToSelection:), nil);
  addItem(m, @"Crop to Content", @selector(cropToContent:), nil);
  addItem(m, @"Grab Brush", @selector(grabBrush:), @"b");

  m = submenu(main, @"Image");
  addItem(m, @"Canvas Size...", @selector(canvasSize:), nil);
  addItem(m, @"Scale Image...", @selector(scaleImage:), nil);
  addItem(m, @"Flip Horizontally", @selector(flipHorizontal:), nil);
  addItem(m, @"Flip Vertically", @selector(flipVertical:), nil);
  addItem(m, @"Rotate 90° Clockwise", @selector(rotateCW:), @"r");
  addItem(m, @"Rotate 90° Counter-clockwise", @selector(rotateCCW:), @"R");
  addItem(m, @"Rotate 180°", @selector(rotate180:), nil);
  addItem(m, @"Flatten Image", @selector(flattenImage:), nil);
  addItem(m, @"Image Info...", @selector(imageInfo:), @"i");

  m = submenu(main, @"Layer");
  addItem(m, @"New Layer", @selector(newLayer:), @"N");
  addItem(m, @"Duplicate Layer", @selector(duplicateLayer:), @"D");
  addItem(m, @"Delete Layer", @selector(deleteLayer:), nil);
  addItem(m, @"Raise Layer", @selector(raiseLayer:), nil);
  addItem(m, @"Lower Layer", @selector(lowerLayer:), nil);
  addItem(m, @"Merge Down", @selector(mergeDown:), @"m");
  addItem(m, @"Layer from Selection", @selector(layerFromSelection:), nil);
  addItem(m, @"Flip Layer Horizontally", @selector(flipLayerHorizontal:), nil);
  addItem(m, @"Flip Layer Vertically", @selector(flipLayerVertical:), nil);
  addItem(m, @"Layer Properties...", @selector(layerProperties:), nil);

  m = submenu(main, @"Colors");
  {
    int ids[] = { PTFilterInvertID, PTFilterDesaturateID, PTFilterBrightnessID,
                  PTFilterHueID, PTFilterPosterizeID, PTFilterThresholdID,
                  PTFilterReplaceID, PTFilterReduceID, -1 };
    for (t = 0; ids[t] >= 0; t++)
      {
        it = addItem(m, [PTFilterName(ids[t]) stringByAppendingString: @"..."],
                     @selector(showFilter:), ids[t] == PTFilterInvertID ? @"I" : nil);
        [it setTag: ids[t]];
        [it setTarget: self];
      }
  }
  addItem(m, @"Palette from Image...", @selector(generatePalette:), nil);

  m = submenu(main, @"Filters");
  {
    int ids[] = { PTFilterBlurID, PTFilterSharpenID, PTFilterPixelateID,
                  PTFilterOutlineID, PTFilterNoiseID, -1 };
    for (t = 0; ids[t] >= 0; t++)
      {
        it = addItem(m, [PTFilterName(ids[t]) stringByAppendingString: @"..."],
                     @selector(showFilter:), nil);
        [it setTag: ids[t]];
        [it setTarget: self];
      }
  }
  it = addItem(m, @"Filter Inspector...", @selector(showFilterInspector:), @"F");
  [it setTarget: self];

  m = submenu(main, @"View");
  addItem(m, @"Zoom In", @selector(zoomIn:), @"+");
  addItem(m, @"Zoom Out", @selector(zoomOut:), @"-");
  addItem(m, @"Actual Size", @selector(actualSize:), @"1");
  addItem(m, @"Zoom to Fit", @selector(zoomToFit:), @"0");
  addItem(m, @"Pixel Grid", @selector(toggleGrid:), @"g");
  addItem(m, @"Tile Grid", @selector(toggleTileGrid:), @"G");
  addItem(m, @"Tile Grid Size...", @selector(tileGridSize:), nil);
  addItem(m, @"Magnifier Split", @selector(toggleMagnifier:), @"M");

  m = submenu(main, @"Tools");
  it = addItem(m, @"Tool Inspector...", @selector(showToolInspector:), @"3");
  [it setTarget: self];
  it = addItem(m, @"Tool Palette...", @selector(showTools:), @"T");
  [it setTarget: self];
  addItem(m, @"Colors...", @selector(orderFrontColorPanel:), @"C");
  it = addItem(m, @"Palette...", @selector(showPalette:), @"P");
  [it setTarget: self];
  it = addItem(m, @"Layers...", @selector(showLayers:), @"L");
  [it setTarget: self];
  it = addItem(m, @"Filter Inspector...", @selector(showFilterInspector:), nil);
  [it setTarget: self];
  addItem(m, @"Pixel Grid", @selector(toggleGrid:), nil);
  {
    NSMenu *tm = submenu(m, @"Select Tool");
    for (t = 0; t < PTToolCount; t++)
      {
        it = addItem(tm, [NSString stringWithFormat: @"%@  (%@)", PTToolName(t),
                                   PTToolKey(t)], @selector(selectTool:), nil);
        [it setTag: t];
        [it setTarget: self];
      }
  }
  it = addItem(m, @"Swap Colours", @selector(swapColors:), nil);
  [it setTarget: self];
  it = addItem(m, @"Default Colours", @selector(defaultColors:), nil);
  [it setTarget: self];

  m = submenu(main, @"Windows");
  addItem(m, @"Arrange in Front", @selector(arrangeInFront:), nil);
  addItem(m, @"Miniaturize Window", @selector(performMiniaturize:), @"h");
  addItem(m, @"Close Window", @selector(performClose:), @"W");
  [NSApp setWindowsMenu: m];

  m = submenu(main, @"Services");
  [NSApp setServicesMenu: m];

  addItem(main, @"Hide", @selector(hide:), @"h");
  addItem(main, @"Quit", @selector(terminate:), @"q");
  [NSApp setMainMenu: main];
}

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  if (getenv("PT_TRACE")) NSLog(@"TRACE willFinish");
  [self buildMenus];
  if (getenv("PT_TRACE")) NSLog(@"TRACE menus built");
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  if (getenv("PT_TRACE")) NSLog(@"TRACE didFinish");
  [[[PTToolPalette shared] panel] orderFront: nil];
  if (getenv("PT_TRACE")) NSLog(@"TRACE tool palette");
  [[[PTToolInspector shared] panel] orderFront: nil];
  [[[PTPalettePanel shared] panel] orderFront: nil];
  [[[PTLayersPanel shared] panel] orderFront: nil];
  if (getenv("PT_TRACE")) NSLog(@"TRACE panels");
  if ([[[NSDocumentController sharedDocumentController] documents] count] == 0)
    [[NSDocumentController sharedDocumentController] newDocument: nil];
  if (getenv("PT_TRACE"))
    NSLog(@"TRACE docs=%lu selftest=%@ args=%@",
          (unsigned long)[[[NSDocumentController sharedDocumentController] documents] count],
          [d objectForKey: @"PTSelfTest"], [d volatileDomainForName: NSArgumentDomain]);
#ifdef PT_SELFTEST
  if ([d boolForKey: @"PTSelfTest"])
    {
      extern void PTRunSelfTest(void);
      NSLog(@"SELFTEST starting");
      PTRunSelfTest();
    }
#endif
  (void)d;
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  NSError *err = nil;
  id doc = [[NSDocumentController sharedDocumentController]
             openDocumentWithContentsOfURL: [NSURL fileURLWithPath: file]
                                   display: YES error: &err];
  return doc != nil;
}

- (BOOL) applicationShouldOpenUntitledFile: (NSApplication *)app
{
  return NO;
}

/* ------------------------------------------------------------------ */

- (void) newImage: (id)sender
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  static int sizes[][2] = { {0, 0}, {16, 16}, {32, 32}, {64, 64}, {128, 128},
    {256, 256}, {320, 200}, {320, 240}, {640, 480}, {800, 600}, {1024, 768},
    {1920, 1080} };
  NSArray *names = [NSArray arrayWithObjects: @"Custom", @"16 x 16 (icon)",
    @"32 x 32 (sprite)", @"64 x 64", @"128 x 128", @"256 x 256",
    @"320 x 200 (VGA)", @"320 x 240 (QVGA)", @"640 x 480", @"800 x 600",
    @"1024 x 768", @"1920 x 1080", nil];
  int w = [d integerForKey: @"PTNewWidth"], h = [d integerForKey: @"PTNewHeight"];
  NSDictionary *v;
  int p;
  if (w <= 0) w = 320;
  if (h <= 0) h = 200;
  v = [PTDialog runTitle: @"New Image" message: nil fields:
        [NSArray arrayWithObjects:
          PTPopupField(@"p", @"Template:", names, 0),
          PTIntField(@"w", @"Width:", w, 1, 16384),
          PTIntField(@"h", @"Height:", h, 1, 16384),
          PTPopupField(@"b", @"Background:", [NSArray arrayWithObjects:
            @"White", @"Transparent", @"Background colour",
            @"Foreground colour", nil], [d integerForKey: @"PTNewBackground"]),
          nil]];
  if (!v)
    return;
  p = [[v objectForKey: @"p"] intValue];
  w = p > 0 ? sizes[p][0] : [[v objectForKey: @"w"] intValue];
  h = p > 0 ? sizes[p][1] : [[v objectForKey: @"h"] intValue];
  [d setInteger: w forKey: @"PTNewWidth"];
  [d setInteger: h forKey: @"PTNewHeight"];
  [d setInteger: [[v objectForKey: @"b"] intValue] forKey: @"PTNewBackground"];
  [[NSDocumentController sharedDocumentController] newDocument: sender];
}

- (void) showPreferences: (id)sender
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  int undo = [d integerForKey: @"PTUndoLevels"];
  NSDictionary *v = [PTDialog runTitle: @"Preferences"
    message: @"Undo depth applies to newly opened images."
     fields: [NSArray arrayWithObjects:
       PTIntField(@"u", @"Undo levels:", undo > 0 ? undo : 40, 1, 500),
       PTBoolField(@"g", @"Pixel grid at 400% and up", [d objectForKey: @"PTShowGrid"]
                   ? [d boolForKey: @"PTShowGrid"] : YES),
       PTIntField(@"tw", @"Tile grid width:", [d integerForKey: @"PTTileWidth"] > 0
                  ? [d integerForKey: @"PTTileWidth"] : 16, 1, 1024),
       PTIntField(@"th", @"Tile grid height:", [d integerForKey: @"PTTileHeight"] > 0
                  ? [d integerForKey: @"PTTileHeight"] : 16, 1, 1024),
       nil]];
  if (!v)
    return;
  [d setInteger: [[v objectForKey: @"u"] intValue] forKey: @"PTUndoLevels"];
  [d setBool: [[v objectForKey: @"g"] boolValue] forKey: @"PTShowGrid"];
  [d setInteger: [[v objectForKey: @"tw"] intValue] forKey: @"PTTileWidth"];
  [d setInteger: [[v objectForKey: @"th"] intValue] forKey: @"PTTileHeight"];
}

- (void) showKeyHelp: (id)sender
{
  NSRunAlertPanel(@"Painter Keys",
    @"Tools: n pencil, b brush, e eraser, a airbrush, l line, r rectangle, "
    @"o ellipse, f fill, g gradient, i picker, s select, v move, h hand, z zoom\n"
    @"Left button paints with the foreground colour, right button with the background colour.\n"
    @"Ctrl-click picks a colour. Shift-click draws a line from the last point. "
    @"Shift constrains lines to 45° and shapes to squares/circles.\n"
    @"[ ]  brush size     x  swap colours     d  default colours\n"
    @"+ -  zoom     1  100%%     0  fit     space-drag / middle-drag  pan\n"
    @"Ctrl+wheel  zoom at the cursor     m  centre the magnifier on the cursor\n"
    @"Arrows nudge the selection (shift: 10 px), Return anchors, Esc deselects, "
    @"Delete clears.",
    @"OK", nil, nil);
}

- (void) selectTool: (id)sender
{
  [[PTState shared] setTool: [sender tag]];
}

- (void) swapColors: (id)sender { [[PTState shared] swapColors]; }

- (void) defaultColors: (id)sender
{
  PTState *st = [PTState shared];
  st->fg = 0xff000000u;
  st->bg = 0xffffffffu;
  [st changed];
}

- (void) showTools: (id)sender { [[[PTToolPalette shared] panel] orderFront: nil]; }
- (void) showToolInspector: (id)sender { [[[PTToolInspector shared] panel] orderFront: nil]; }
- (void) showFilterInspector: (id)sender
{
  PTFilterInspector *fi = [PTFilterInspector shared];
  [fi showFilter: [fi currentFilter]];
}
- (void) showFilter: (id)sender { [[PTFilterInspector shared] showFilter: [sender tag]]; }

/* an Info panel in the NeXT tradition: big name, icon, credits */
- (void) showInfoPanel: (id)sender
{
  static NSPanel *p = nil;
  if (p == nil)
    {
      NSView *cv;
      NSImageView *iv;
      NSTextField *t;
      NSFont *big = [NSFont fontWithName: @"DejaVu Serif" size: 40];
      NSArray *lines = [NSArray arrayWithObjects:
        @"version 1.0", @"",
        @"A pixel art and raster paint program",
        @"for GNUstep.", @"",
        @"Palette work, grabbed brushes, dithered",
        @"gradients and a magnifier, after GrafX2;",
        @"layers, selections and filters, after GIMP;",
        @"inspectors in the NeXTSTEP tradition.", @"",
        @"Free software", nil];
      int i, y;
      p = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 300, 360)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                       backing: NSBackingStoreBuffered defer: NO];
      [p setTitle: @"Info"];
      cv = [p contentView];
      t = [[[NSTextField alloc] initWithFrame: NSMakeRect(10, 300, 280, 50)] autorelease];
      [t setStringValue: @"Painter"];
      [t setFont: big ? big : [NSFont boldSystemFontOfSize: 36]];
      [t setAlignment: NSCenterTextAlignment];
      [t setEditable: NO]; [t setBezeled: NO]; [t setDrawsBackground: NO];
      [cv addSubview: t];
      iv = [[[NSImageView alloc] initWithFrame: NSMakeRect(118, 236, 64, 64)] autorelease];
      [iv setImage: [NSApp applicationIconImage]];
      [cv addSubview: iv];
      y = 214;
      for (i = 0; i < (int)[lines count]; i++, y -= 18)
        {
          t = [[[NSTextField alloc] initWithFrame: NSMakeRect(10, y, 280, 17)] autorelease];
          [t setStringValue: [lines objectAtIndex: i]];
          [t setFont: [NSFont systemFontOfSize: 12]];
          [t setAlignment: NSCenterTextAlignment];
          [t setEditable: NO]; [t setBezeled: NO]; [t setDrawsBackground: NO];
          [cv addSubview: t];
        }
      [p center];
    }
  [p makeKeyAndOrderFront: nil];
}
- (void) showPalette: (id)sender { [[[PTPalettePanel shared] panel] orderFront: nil]; }
- (void) showLayers: (id)sender { [[[PTLayersPanel shared] panel] orderFront: nil]; }

- (BOOL) validateMenuItem: (id <NSMenuItem>)item
{
  if ([item action] == @selector(selectTool:))
    [item setState: [item tag] == [PTState shared]->tool ? NSOnState : NSOffState];
  return YES;
}

@end
