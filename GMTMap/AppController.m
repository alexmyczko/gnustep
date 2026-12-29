/* GMTMap.app - a GNUstep front-end for the Generic Mapping Tools.
 *
 * Settings edited in the inspector are turned into a GMT 6 modern-mode
 * shell script (MapScript.m), run in the background (GMTRunner.m) and the
 * resulting PNG is shown in the preview.  Maps can be saved as .gmtmap
 * documents and exported as PDF/PNG/EPS/JPEG/TIFF or as the script itself.
 */
#import "AppController.h"
#import "MapScript.h"
#import "UIUtil.h"

/* ---------------- preview view ------------------------------------- */

/* Draws the rendered map scaled and centred; it always covers at least
   the visible area of the scroll view. */
@interface GMPreviewView : NSView
{
  NSImage *image;
  double scale;
}
- (void) setImage: (NSImage *)img scale: (double)f;
@end

@implementation GMPreviewView
- (void) dealloc
{
  [image release];
  [super dealloc];
}

- (void) setImage: (NSImage *)img scale: (double)f
{
  ASSIGN(image, img);
  scale = f;
  [self setNeedsDisplay: YES];
}

- (NSRect) imageRect
{
  NSRect b = [self bounds];
  NSSize s = [image size];
  NSRect r;
  r.size = NSMakeSize(floor(s.width * scale), floor(s.height * scale));
  r.origin = NSMakePoint(floor((b.size.width - r.size.width) / 2),
                         floor((b.size.height - r.size.height) / 2));
  return r;
}

- (void) drawRect: (NSRect)dirty
{
  NSRect r;
  [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1] set];
  NSRectFill(dirty);
  if (image == nil)
    return;
  r = [self imageRect];
  [[NSColor colorWithCalibratedWhite: 0.3 alpha: 1] set];
  NSRectFill(NSOffsetRect(r, 3, -3));
  [image drawInRect: r fromRect: NSZeroRect
          operation: NSCompositeSourceOver fraction: 1.0];
  [[NSColor blackColor] set];
  NSFrameRect(NSInsetRect(r, -1, -1));
}
@end

static NSString *KindPreview = @"preview";
static NSString *KindCustom = @"custom";

@interface AppController (Private)
- (void) buildMenu;
- (void) buildWindow;
- (void) buildScriptPanel;
- (void) buildConsolePanel;
- (void) updateTitle;
- (void) updateScriptView;
- (void) applyZoom;
- (void) layoutWindow;
- (void) layoutScriptPanel;
- (BOOL) confirmDiscard;
- (BOOL) loadDocument: (NSString *)path;
- (void) setStatus: (NSString *)s;
@end

@implementation AppController

- (id) init
{
  if ((self = [super init]) != nil)
    {
      settings = [GMDefaultSettings() retain];
      controls = [NSMutableDictionary new];
      layerControls = [NSMutableDictionary new];
      runner = [[GMTRunner alloc] initWithDelegate: self];
    }
  return self;
}

- (void) dealloc
{
  [runner release];
  [settings release];
  [controls release];
  [layerControls release];
  [mapImage release];
  [documentPath release];
  [renderStart release];
  [super dealloc];
}

/* ---------------- application delegate ---------------------------- */

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenu];
  [self buildWindow];
  [self buildConsolePanel];
  [self buildScriptPanel];
  [self syncControlsFromSettings];
  [self updateTitle];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSString *version = [GMTRunner gmtVersion];
  [window makeKeyAndOrderFront: nil];
  if (version == nil)
    {
      [self setStatus: @"GMT not found - install the 'gmt' package."];
      NSRunAlertPanel(@"GMT not found",
                      @"GMTMap needs the Generic Mapping Tools (GMT 6) "
                      @"command 'gmt' in your PATH.\n\nOn Debian/Ubuntu: "
                      @"sudo apt install gmt gmt-gshhg gmt-dcw",
                      @"OK", nil, nil);
      return;
    }
  [consoleView insertText: [NSString stringWithFormat:
                              @"Using GMT %@ (%@)\n", version,
                            [GMTRunner gmtPath]]];
  if (documentPath == nil)
    [self render: nil];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  if (![self confirmDiscard])
    return NO;
  return [self loadDocument: file];
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)a
{
  return [self confirmDiscard] ? NSTerminateNow : NSTerminateCancel;
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  [runner cleanup];
}

/* ---------------- menu --------------------------------------------- */

static NSMenuItem *addItem(NSMenu *m, NSString *t, SEL a, NSString *k)
{
  return [m addItemWithTitle: t action: a keyEquivalent: k];
}

static NSMenu *submenu(NSMenu *main, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  [main setSubmenu: m forItem: addItem(main, title, NULL, @"")];
  return m;
}

- (void) buildMenu
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"GMTMap"] autorelease];
  NSMenu *m;

  m = submenu(main, @"Info");
  addItem(m, @"Info Panel...", @selector(orderFrontStandardInfoPanel:), @"");
  addItem(m, @"GMT Documentation", @selector(openGMTDocs:), @"?");

  m = submenu(main, @"Map");
  addItem(m, @"New", @selector(newDocument:), @"n");
  addItem(m, @"Open...", @selector(openDocument:), @"o");
  addItem(m, @"Save", @selector(saveDocument:), @"s");
  addItem(m, @"Save As...", @selector(saveDocumentAs:), @"S");
  addItem(m, @"Export Map...", @selector(exportMap:), @"e");
  addItem(m, @"Save Script...", @selector(saveScript:), @"");
  addItem(m, @"Close", @selector(performClose:), @"w");

  m = submenu(main, @"Edit");
  addItem(m, @"Cut", @selector(cut:), @"x");
  addItem(m, @"Copy", @selector(copy:), @"c");
  addItem(m, @"Paste", @selector(paste:), @"v");
  addItem(m, @"Select All", @selector(selectAll:), @"a");

  m = submenu(main, @"Render");
  addItem(m, @"Render Now", @selector(render:), @"r");
  addItem(m, @"Stop", @selector(stopRender:), @".");
  addItem(m, @"Zoom In", @selector(zoomIn:), @"+");
  addItem(m, @"Zoom Out", @selector(zoomOut:), @"-");
  addItem(m, @"Zoom to Fit", @selector(zoomFit:), @"0");

  m = submenu(main, @"Windows");
  addItem(m, @"Map Window", @selector(showMapWindow:), @"1");
  addItem(m, @"Script", @selector(showScript:), @"2");
  addItem(m, @"Console", @selector(showConsole:), @"3");
  addItem(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m");
  [NSApp setWindowsMenu: m];

  m = submenu(main, @"Services");
  [NSApp setServicesMenu: m];

  addItem(main, @"Hide", @selector(hide:), @"h");
  addItem(main, @"Quit", @selector(terminate:), @"q");
  [NSApp setMainMenu: main];
}

/* ---------------- main window -------------------------------------- */

- (void) buildWindow
{
  NSRect frame = NSMakeRect(80, 80, 1180, 760);
  FlippedView *cv;
  float L = 400;          /* inspector width */
  float H = frame.size.height;
  NSButton *b;

  window = [[NSWindow alloc] initWithContentRect: frame
                                       styleMask: NSTitledWindowMask
                                                | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setMinSize: NSMakeSize(800, 640)];
  [window setFrameAutosaveName: @"GMTMapWindow"];
  [window setReleasedWhenClosed: NO];
  [window setDelegate: self];
  cv = [[[FlippedView alloc] initWithFrame: frame] autorelease];
  [window setContentView: cv];

  [self buildInspectorInView: cv frame: NSMakeRect(8, 8, L, 600)];

  b = GMButton(cv, @"Render", NSMakeRect(8, 618, 90, 26), self,
               @selector(render:));
  [b setKeyEquivalent: @"r"];
  [b setKeyEquivalentModifierMask: NSCommandKeyMask];
  [b setAutoresizingMask: NSViewMaxYMargin];
  b = GMButton(cv, @"Stop", NSMakeRect(104, 618, 70, 26), self,
               @selector(stopRender:));
  [b setAutoresizingMask: NSViewMaxYMargin];
  autoSwitch = GMSwitch(cv, @"Render automatically",
                        NSMakeRect(184, 620, 200, 22), nil, NULL);
  [autoSwitch setState: NSOnState];
  [autoSwitch setAutoresizingMask: NSViewMaxYMargin];
  b = GMButton(cv, @"Script…", NSMakeRect(8, 652, 90, 26), self,
               @selector(showScript:));
  [b setAutoresizingMask: NSViewMaxYMargin];
  b = GMButton(cv, @"Console…", NSMakeRect(104, 652, 90, 26), self,
               @selector(showConsole:));
  [b setAutoresizingMask: NSViewMaxYMargin];
  b = GMButton(cv, @"Export…", NSMakeRect(200, 652, 90, 26), self,
               @selector(exportMap:));
  [b setAutoresizingMask: NSViewMaxYMargin];

  /* preview toolbar */
  GMLabel(cv, @"Zoom:", NSMakeRect(L + 16, 12, 44, 20));
  zoomPopup = GMPopup(cv, [NSArray arrayWithObjects: @"Fit", @"25%", @"50%",
                                   @"75%", @"100%", @"150%", @"200%", nil],
                      NSMakeRect(L + 62, 8, 80, 24), self,
                      @selector(zoomChanged:));
  progress = [[[NSProgressIndicator alloc] initWithFrame:
                 NSMakeRect(L + 152, 12, 100, 16)] autorelease];
  [progress setIndeterminate: YES];
  [progress setDisplayedWhenStopped: NO];
  [cv addSubview: progress];
  statusField = GMLabel(cv, @"", NSMakeRect(L + 262, 12,
                                            frame.size.width - L - 270, 20));
  [statusField setAutoresizingMask: NSViewNotSizable];

  previewScroll = [[[NSScrollView alloc] initWithFrame:
                      NSMakeRect(L + 16, 40, frame.size.width - L - 24,
                                 H - 48)] autorelease];
  [previewScroll setHasVerticalScroller: YES];
  [previewScroll setHasHorizontalScroller: YES];
  [previewScroll setBorderType: NSBezelBorder];
  [previewScroll setAutoresizingMask: NSViewNotSizable];
  [previewScroll setBackgroundColor: [NSColor colorWithCalibratedWhite: 0.55
                                                                 alpha: 1]];
  [previewScroll setDrawsBackground: YES];
  imageView = [[[GMPreviewView alloc] initWithFrame:
                  NSMakeRect(0, 0, 100, 100)] autorelease];
  [previewScroll setDocumentView: imageView];
  [cv addSubview: previewScroll];
  [self layoutWindow];
}

- (void) setStatus: (NSString *)s
{
  [statusField setStringValue: s];
}

- (void) updateTitle
{
  NSString *name = documentPath ? [documentPath lastPathComponent]
                                : @"Untitled.gmtmap";
  [window setTitle: [NSString stringWithFormat: @"GMTMap — %@", name]];
  if (documentPath)
    [window setRepresentedFilename: documentPath];
}

- (BOOL) windowShouldClose: (id)w
{
  if (w == window)
    {
      [NSApp terminate: self];
      return NO;
    }
  return YES;
}

- (void) showMapWindow: (id)sender
{
  [window makeKeyAndOrderFront: nil];
}

/* ---------------- preview / zoom ----------------------------------- */

- (void) applyZoom
{
  NSSize img, clip = [previewScroll contentSize];
  NSString *z = [zoomPopup titleOfSelectedItem];
  double f = 1;
  if (mapImage != nil)
    {
      img = [mapImage size];
      if ([z isEqual: @"Fit"])
        {
          f = MIN((clip.width - 24) / img.width,
                  (clip.height - 24) / img.height);
          f = MAX(MIN(f, 1.0), 0.02);
        }
      else
        f = [z doubleValue] / 100.0;
      clip.width = MAX(clip.width, floor(img.width * f) + 24);
      clip.height = MAX(clip.height, floor(img.height * f) + 24);
    }
  [imageView setFrame: NSMakeRect(0, 0, clip.width, clip.height)];
  [imageView setImage: mapImage scale: f];
}

/* The preview side is laid out by hand: tiling window managers may map
   the window tiny first, and autoresizing never recovers from that. */
- (void) layoutWindow
{
  NSSize sz = [[window contentView] bounds].size;
  float L = 400;
  float w = MAX(sz.width - L - 24, 50), h = MAX(sz.height - 48, 50);
  [previewScroll setFrame: NSMakeRect(L + 16, 40, w, h)];
  [statusField setFrame: NSMakeRect(L + 262, 12, MAX(w - 250, 10), 20)];
  [self applyZoom];
  [[window contentView] setNeedsDisplay: YES];
}

- (void) windowDidResize: (NSNotification *)n
{
  if ([n object] == window)
    [self layoutWindow];
  else if ([n object] == scriptPanel)
    [self layoutScriptPanel];
}

- (void) zoomChanged: (id)sender { [self applyZoom]; }

- (void) zoomBy: (int)delta
{
  NSInteger i = [zoomPopup indexOfSelectedItem];
  if (i == 0)
    i = 4;                                     /* from Fit go via 100% */
  i += delta;
  if (i < 1) i = 1;
  if (i >= [zoomPopup numberOfItems]) i = [zoomPopup numberOfItems] - 1;
  [zoomPopup selectItemAtIndex: i];
  [self applyZoom];
}

- (void) zoomIn: (id)sender { [self zoomBy: 1]; }
- (void) zoomOut: (id)sender { [self zoomBy: -1]; }
- (void) zoomFit: (id)sender
{
  [zoomPopup selectItemAtIndex: 0];
  [self applyZoom];
}

/* ---------------- rendering ---------------------------------------- */

- (void) settingsChanged
{
  [window setDocumentEdited: YES];
  [self updateScriptView];
  [self scheduleRender];
}

- (void) scheduleRender
{
  if ([autoSwitch state] != NSOnState)
    return;
  [renderTimer invalidate];
  renderTimer = [NSTimer scheduledTimerWithTimeInterval: 0.7
                                                 target: self
                                               selector: @selector(renderTimerFired:)
                                               userInfo: nil
                                                repeats: NO];
}

- (void) renderTimerFired: (NSTimer *)t
{
  renderTimer = nil;
  /* never interrupt an export with an automatic preview */
  if ([[runner currentContext] isKindOfClass: [NSDictionary class]])
    {
      [self scheduleRender];
      return;
    }
  [self render: nil];
}

- (NSString *) previewScript
{
  NSString *opts = [NSString stringWithFormat: @"A+m0.3c,E%d",
                             [[settings objectForKey: @"PreviewDPI"] intValue]];
  return GMBuildScript(settings, @"map", @"png", opts);
}

- (void) startJob: (NSString *)script context: (id)ctx message: (NSString *)msg
{
  if ([GMTRunner gmtPath] == nil)
    {
      [self setStatus: @"GMT not found - install the 'gmt' package."];
      return;
    }
  [consoleView setString: @""];
  if ([runner runScript: script context: ctx] == nil)
    {
      [self setStatus: @"Could not start /bin/sh."];
      return;
    }
  ASSIGN(renderStart, [NSDate date]);
  [progress startAnimation: nil];
  [self setStatus: msg];
}

- (void) render: (id)sender
{
  [renderTimer invalidate];
  renderTimer = nil;
  [self readSettingsFromControls];
  [self startJob: [self previewScript] context: KindPreview
         message: @"Rendering…"];
}

- (void) stopRender: (id)sender
{
  [renderTimer invalidate];
  renderTimer = nil;
  if ([runner isRunning])
    {
      [runner cancel];
      [progress stopAnimation: nil];
      [self setStatus: @"Stopped."];
    }
}

- (void) runner: (GMTRunner *)r output: (NSString *)text
{
  [consoleView setSelectedRange:
                 NSMakeRange([[consoleView string] length], 0)];
  [consoleView insertText: text];
}

- (NSString *) firstFileWithExtension: (NSString *)ext inDirectory: (NSString *)dir
{
  NSEnumerator *e = [[[NSFileManager defaultManager]
                       contentsOfDirectoryAtPath: dir error: NULL]
                      objectEnumerator];
  NSString *f;
  while ((f = [e nextObject]) != nil)
    if ([[[f pathExtension] lowercaseString] isEqual: ext])
      return [dir stringByAppendingPathComponent: f];
  return nil;
}

- (void) runner: (GMTRunner *)r finishedJob: (id)ctx status: (int)status
      directory: (NSString *)dir
{
  double secs = -[renderStart timeIntervalSinceNow];
  [progress stopAnimation: nil];

  if ([ctx isKindOfClass: [NSDictionary class]])        /* export */
    {
      NSString *dest = [ctx objectForKey: @"Path"];
      NSString *src = [self firstFileWithExtension: [ctx objectForKey: @"Ext"]
                                       inDirectory: dir];
      NSFileManager *fm = [NSFileManager defaultManager];
      if (status == 0 && src != nil)
        {
          [fm removeItemAtPath: dest error: NULL];
          if ([fm copyItemAtPath: src toPath: dest error: NULL])
            {
              [self setStatus: [NSString stringWithFormat: @"Exported %@",
                                         [dest lastPathComponent]]];
              return;
            }
        }
      [self setStatus: @"Export failed - see Console."];
      [consolePanel orderFront: nil];
      return;
    }

  {
    NSString *png = [self firstFileWithExtension: @"png" inDirectory: dir];
    NSImage *img = nil;
    if (png != nil)
      {
        NSData *data = [NSData dataWithContentsOfFile: png];
        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData: data];
        if (rep != nil)
          {
            /* show pixels 1:1 at 100%, regardless of the PNG's dpi */
            NSSize px = NSMakeSize([rep pixelsWide], [rep pixelsHigh]);
            [rep setSize: px];
            img = [[[NSImage alloc] initWithSize: px] autorelease];
            [img addRepresentation: rep];
          }
      }
    if (img != nil)
      {
        ASSIGN(mapImage, img);
        [self applyZoom];
      }
    if (status == 0 && img != nil)
      [self setStatus: [NSString stringWithFormat:
                                   @"Rendered in %.1f s  (%d × %d px)", secs,
                                 (int)[img size].width, (int)[img size].height]];
    else
      {
        [self setStatus: [NSString stringWithFormat:
                                     @"GMT reported an error (status %d) - "
                                   @"see Console.", status]];
        [consolePanel orderFront: nil];
      }
  }
}

/* ---------------- documents ---------------------------------------- */

- (BOOL) confirmDiscard
{
  if (![window isDocumentEdited])
    return YES;
  switch (NSRunAlertPanel(@"GMTMap", @"Save changes to the current map?",
                          @"Save", @"Don't Save", @"Cancel"))
    {
    case NSAlertDefaultReturn:
      [self saveDocument: nil];
      return ![window isDocumentEdited];
    case NSAlertAlternateReturn:
      return YES;
    default:
      return NO;
    }
}

- (void) newDocument: (id)sender
{
  if (![self confirmDiscard])
    return;
  ASSIGN(settings, GMDefaultSettings());
  DESTROY(documentPath);
  scriptEdited = NO;
  [self syncControlsFromSettings];
  [self updateScriptView];
  [self updateTitle];
  [window setDocumentEdited: NO];
  [self render: nil];
}

- (BOOL) loadDocument: (NSString *)path
{
  NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile: path];
  NSMutableDictionary *s;
  NSMutableArray *a;
  NSEnumerator *e;
  NSDictionary *item;
  if (d == nil)
    {
      NSRunAlertPanel(@"GMTMap", @"%@ is not a GMTMap document.", @"OK",
                      nil, nil, path);
      return NO;
    }
  s = GMDefaultSettings();
  [s addEntriesFromDictionary: d];
  /* nested collections must be mutable */
  a = [NSMutableArray array];
  e = [[d objectForKey: @"Layers"] objectEnumerator];
  while ((item = [e nextObject]) != nil)
    {
      NSMutableDictionary *l = GMDefaultLayer(nil);
      [l addEntriesFromDictionary: item];
      [a addObject: l];
    }
  [s setObject: a forKey: @"Layers"];
  a = [NSMutableArray array];
  e = [[d objectForKey: @"Labels"] objectEnumerator];
  while ((item = [e nextObject]) != nil)
    [a addObject: [[item mutableCopy] autorelease]];
  [s setObject: a forKey: @"Labels"];

  ASSIGN(settings, s);
  ASSIGN(documentPath, path);
  scriptEdited = NO;
  [self syncControlsFromSettings];
  [self updateScriptView];
  [self updateTitle];
  [window setDocumentEdited: NO];
  [[NSDocumentController sharedDocumentController]
    noteNewRecentDocumentURL: [NSURL fileURLWithPath: path]];
  [self render: nil];
  return YES;
}

- (void) openDocument: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  if (![self confirmDiscard])
    return;
  [op setTitle: @"Open Map"];
  if ([op runModalForTypes: [NSArray arrayWithObject: @"gmtmap"]] == NSOKButton)
    [self loadDocument: [op filename]];
}

- (void) writeDocument: (NSString *)path
{
  [self readSettingsFromControls];
  if (![settings writeToFile: path atomically: YES])
    {
      NSRunAlertPanel(@"GMTMap", @"Could not save %@.", @"OK", nil, nil, path);
      return;
    }
  ASSIGN(documentPath, path);
  [window setDocumentEdited: NO];
  [self updateTitle];
}

- (void) saveDocumentAs: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  [sp setTitle: @"Save Map"];
  [sp setRequiredFileType: @"gmtmap"];
  if ([sp runModalForDirectory: [documentPath stringByDeletingLastPathComponent]
                          file: documentPath ? [documentPath lastPathComponent]
                                             : @"Untitled.gmtmap"] == NSOKButton)
    [self writeDocument: [sp filename]];
}

- (void) saveDocument: (id)sender
{
  if (documentPath == nil)
    [self saveDocumentAs: sender];
  else
    [self writeDocument: documentPath];
}

- (NSString *) baseName
{
  return documentPath ? [[documentPath lastPathComponent]
                          stringByDeletingPathExtension] : @"map";
}

/* export ------------------------------------------------------------ */

- (NSArray *) exportExtensions
{
  return [NSArray arrayWithObjects: @"pdf", @"png", @"eps", @"jpg", @"tif", nil];
}

- (void) exportFormatChanged: (id)sender
{
  NSWindow *w = [sender window];
  NSSavePanel *sp = [w isKindOfClass: [NSSavePanel class]]
                      ? (NSSavePanel *)w : nil;
  [sp setRequiredFileType: [[self exportExtensions] objectAtIndex:
                                                     [sender indexOfSelectedItem]]];
}

- (void) exportMap: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSView *acc = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 300, 36)]
                  autorelease];
  NSString *ext, *opts;
  GMLabel(acc, @"Format:", NSMakeRect(10, 8, 60, 20));
  exportFormatPopup = [[[NSPopUpButton alloc] initWithFrame:
                          NSMakeRect(74, 4, 200, 24) pullsDown: NO] autorelease];
  [exportFormatPopup addItemsWithTitles: [NSArray arrayWithObjects:
     @"PDF (vector)", @"PNG (300 dpi)", @"EPS (vector)", @"JPEG (300 dpi)",
     @"TIFF (300 dpi)", nil]];
  [exportFormatPopup setTarget: self];
  [exportFormatPopup setAction: @selector(exportFormatChanged:)];
  [acc addSubview: exportFormatPopup];
  [sp setAccessoryView: acc];
  [sp setTitle: @"Export Map"];
  [sp setRequiredFileType: @"pdf"];
  if ([sp runModalForDirectory: nil
                          file: [[self baseName] stringByAppendingPathExtension: @"pdf"]]
      != NSOKButton)
    return;
  ext = [[self exportExtensions] objectAtIndex:
                                   [exportFormatPopup indexOfSelectedItem]];
  opts = ([ext isEqual: @"pdf"] || [ext isEqual: @"eps"])
    ? @"A+m0.3c" : @"A+m0.3c,E300";
  [self readSettingsFromControls];
  [self startJob: GMBuildScript(settings, @"map", ext, opts)
         context: [NSDictionary dictionaryWithObjectsAndKeys:
                                  [sp filename], @"Path", ext, @"Ext", nil]
         message: [NSString stringWithFormat: @"Exporting %@…",
                            [[sp filename] lastPathComponent]]];
}

- (void) saveScript: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *script;
  [sp setTitle: @"Save GMT Script"];
  [sp setRequiredFileType: @"sh"];
  if ([sp runModalForDirectory: nil
                          file: [[self baseName] stringByAppendingPathExtension: @"sh"]]
      != NSOKButton)
    return;
  [self readSettingsFromControls];
  if (scriptEdited)
    script = [scriptView string];
  else
    script = GMBuildScript(settings, [[[sp filename] lastPathComponent]
                                       stringByDeletingPathExtension],
                           @"pdf,png", @"A+m0.3c,E300");
  if (![script writeToFile: [sp filename] atomically: YES
                  encoding: NSUTF8StringEncoding error: NULL])
    {
      NSRunAlertPanel(@"GMTMap", @"Could not write %@.", @"OK", nil, nil,
                      [sp filename]);
      return;
    }
  [[NSFileManager defaultManager]
    setAttributes: [NSDictionary dictionaryWithObject:
                                   [NSNumber numberWithShort: 0755]
                                               forKey: NSFilePosixPermissions]
     ofItemAtPath: [sp filename] error: NULL];
  [self setStatus: [NSString stringWithFormat: @"Saved script %@",
                             [[sp filename] lastPathComponent]]];
}

- (void) openGMTDocs: (id)sender
{
  [[NSWorkspace sharedWorkspace] openURL:
    [NSURL URLWithString: @"https://docs.generic-mapping-tools.org/latest/"]];
}

/* ---------------- script panel ------------------------------------- */

- (void) buildScriptPanel
{
  NSRect fr = NSMakeRect(300, 200, 620, 520);
  FlippedView *cv = [[[FlippedView alloc] initWithFrame: fr] autorelease];
  NSScrollView *sv;

  scriptPanel = [[NSPanel alloc] initWithContentRect: fr
                                           styleMask: NSTitledWindowMask
                                                    | NSClosableWindowMask
                                                    | NSResizableWindowMask
                                             backing: NSBackingStoreBuffered
                                               defer: YES];
  [scriptPanel setTitle: @"GMT Script"];
  [scriptPanel setFrameAutosaveName: @"GMTMapScript"];
  [scriptPanel setHidesOnDeactivate: NO];
  [scriptPanel setFloatingPanel: NO];
  [scriptPanel setContentView: cv];

  [scriptPanel setDelegate: self];
  scriptNote = GMLabel(cv, @"", NSMakeRect(10, 10, 100, 20));

  scriptScroll = [[[NSScrollView alloc] initWithFrame:
                     NSMakeRect(10, 36, fr.size.width - 20, fr.size.height - 80)]
                   autorelease];
  sv = scriptScroll;
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  scriptView = [[[NSTextView alloc] initWithFrame:
                   NSMakeRect(0, 0, [sv contentSize].width,
                              [sv contentSize].height)] autorelease];
  [scriptView setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [scriptView setRichText: NO];
  [scriptView setDelegate: self];
  [scriptView setHorizontallyResizable: YES];
  [scriptView setAutoresizingMask: NSViewWidthSizable];
  [[scriptView textContainer] setWidthTracksTextView: NO];
  [[scriptView textContainer] setContainerSize: NSMakeSize(1e6, 1e6)];
  [sv setDocumentView: scriptView];
  [cv addSubview: sv];

  scriptRunButton = GMButton(cv, @"Run This Script", NSZeroRect, self,
                             @selector(runCustomScript:));
  scriptRegenButton = GMButton(cv, @"Regenerate", NSZeroRect, self,
                               @selector(regenerateScript:));
  scriptSaveButton = GMButton(cv, @"Save…", NSZeroRect, self,
                              @selector(saveScript:));
  [self layoutScriptPanel];
  [self updateScriptView];
}

- (void) layoutScriptPanel
{
  NSSize sz = [[scriptPanel contentView] bounds].size;
  float w = MAX(sz.width, 300), h = MAX(sz.height, 200);
  [scriptNote setFrame: NSMakeRect(10, 10, w - 20, 20)];
  [scriptScroll setFrame: NSMakeRect(10, 36, w - 20, h - 80)];
  [scriptSaveButton setFrame: NSMakeRect(10, h - 36, 80, 26)];
  [scriptRegenButton setFrame: NSMakeRect(w - 250, h - 36, 104, 26)];
  [scriptRunButton setFrame: NSMakeRect(w - 140, h - 36, 130, 26)];
  [[scriptPanel contentView] setNeedsDisplay: YES];
}

- (void) updateScriptView
{
  if (scriptEdited)
    {
      [scriptNote setStringValue: @"Edited by hand - inspector changes are "
                    @"not applied here until you press Regenerate."];
      return;
    }
  [scriptNote setStringValue: @"Generated from the inspector. Edit freely and "
                @"press Run This Script to preview your version."];
  [scriptView setString: [self previewScript]];
}

- (void) textDidChange: (NSNotification *)n
{
  if ([n object] == scriptView && !scriptEdited)
    {
      scriptEdited = YES;
      [self updateScriptView];
    }
}

- (void) regenerateScript: (id)sender
{
  scriptEdited = NO;
  [self readSettingsFromControls];
  [self updateScriptView];
}

- (void) runCustomScript: (id)sender
{
  [renderTimer invalidate];
  renderTimer = nil;
  [self startJob: [scriptView string] context: KindCustom
         message: @"Running custom script…"];
}

- (void) showScript: (id)sender
{
  [self updateScriptView];
  [scriptPanel makeKeyAndOrderFront: nil];
}

/* ---------------- console ------------------------------------------ */

- (void) buildConsolePanel
{
  NSRect fr = NSMakeRect(320, 120, 600, 300);
  NSScrollView *sv;
  consolePanel = [[NSPanel alloc] initWithContentRect: fr
                                            styleMask: NSTitledWindowMask
                                                     | NSClosableWindowMask
                                                     | NSResizableWindowMask
                                              backing: NSBackingStoreBuffered
                                                defer: YES];
  [consolePanel setTitle: @"GMT Console"];
  [consolePanel setFrameAutosaveName: @"GMTMapConsole"];
  [consolePanel setHidesOnDeactivate: NO];
  [consolePanel setFloatingPanel: NO];
  sv = [[[NSScrollView alloc] initWithFrame:
           NSMakeRect(0, 0, fr.size.width, fr.size.height)] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  consoleView = [[[NSTextView alloc] initWithFrame:
                    NSMakeRect(0, 0, [sv contentSize].width,
                               [sv contentSize].height)] autorelease];
  [consoleView setEditable: NO];
  [consoleView setRichText: NO];
  [consoleView setFont: [NSFont userFixedPitchFontOfSize: 10]];
  [consoleView setAutoresizingMask: NSViewWidthSizable];
  [sv setDocumentView: consoleView];
  [consolePanel setContentView: sv];
}

- (void) showConsole: (id)sender
{
  [consolePanel makeKeyAndOrderFront: nil];
}

@end
