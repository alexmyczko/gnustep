#import "GVDocument.h"
#import "GVSyntax.h"
#import "GVAttributes.h"

NSString *GVDocumentGraphDidChangeNotification = @"GVDocumentGraphDidChange";
NSString *GVDocumentSelectionDidChangeNotification = @"GVDocumentSelectionDidChange";

@interface GVDocument (Private)
- (void) highlightNow;
- (void) scheduleRender: (float)delay;
- (void) layoutSplits;
- (void) log: (NSString *)s color: (NSColor *)c;
- (void) setScale: (float)s;
- (void) zoomToFitIfSmall;
- (void) note: (NSString *)s;
- (NSString *) effectiveEngine;
@end

static NSString *defaultSource =
  @"digraph G {\n"
  @"  graph [fontname=\"Helvetica\"];\n"
  @"  node  [fontname=\"Helvetica\", shape=box, style=\"rounded,filled\", fillcolor=\"#e8f0ff\"];\n"
  @"  edge  [fontname=\"Helvetica\"];\n"
  @"\n"
  @"  start -> parse -> layout -> render;\n"
  @"  parse -> error [label=\"syntax error\", style=dashed, color=red];\n"
  @"}\n";

/* ------------------------------------------------------------------ */
/* Prompt                                                             */
/* ------------------------------------------------------------------ */

@interface GVPromptTarget : NSObject
@end
@implementation GVPromptTarget
- (void) ok: (id)s { [NSApp stopModalWithCode: NSOKButton]; }
- (void) cancel: (id)s { [NSApp stopModalWithCode: NSCancelButton]; }
@end

NSString *GVRunPrompt(NSString *title, NSString *message, NSString *def, BOOL multiline)
{
  float h = multiline ? 340 : 130;
  NSPanel *p = [[NSPanel alloc] initWithContentRect: NSMakeRect(200, 300, 480, h)
                                          styleMask: NSTitledWindowMask
                                            backing: NSBackingStoreBuffered
                                              defer: NO];
  NSView *cv = [p contentView];
  GVPromptTarget *t = [[GVPromptTarget new] autorelease];
  NSTextField *msg = [[[NSTextField alloc] initWithFrame:
                         NSMakeRect(12, h - 52, 456, 40)] autorelease];
  NSTextField *field = nil;
  NSTextView *tv = nil;
  NSButton *ok, *cancel;
  NSString *res = nil;
  NSInteger code;

  [p setTitle: title];
  [msg setStringValue: message ? message : @""];
  [msg setEditable: NO];
  [msg setBezeled: NO];
  [msg setDrawsBackground: NO];
  [cv addSubview: msg];
  if (multiline)
    {
      NSScrollView *sv = [[[NSScrollView alloc] initWithFrame:
                             NSMakeRect(12, 50, 456, h - 106)] autorelease];
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      tv = [[[NSTextView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
      [tv setFont: [NSFont userFixedPitchFontOfSize: 12]];
      [tv setRichText: NO];
      [tv setString: def ? def : @""];
      [sv setDocumentView: tv];
      [cv addSubview: sv];
    }
  else
    {
      field = [[[NSTextField alloc] initWithFrame: NSMakeRect(12, 50, 456, 24)] autorelease];
      [field setStringValue: def ? def : @""];
      [field setTarget: t];
      [field setAction: @selector(ok:)];
      [cv addSubview: field];
    }
  ok = [[[NSButton alloc] initWithFrame: NSMakeRect(380, 10, 88, 28)] autorelease];
  [ok setTitle: @"OK"];
  [ok setTarget: t];
  [ok setAction: @selector(ok:)];
  [ok setKeyEquivalent: multiline ? @"" : @"\r"];
  [cv addSubview: ok];
  cancel = [[[NSButton alloc] initWithFrame: NSMakeRect(284, 10, 88, 28)] autorelease];
  [cancel setTitle: @"Cancel"];
  [cancel setTarget: t];
  [cancel setAction: @selector(cancel:)];
  [cancel setKeyEquivalent: @"\e"];
  [cv addSubview: cancel];
  [p center];
  [p makeKeyAndOrderFront: nil];
  [p makeFirstResponder: multiline ? (id)tv : (id)field];
  code = [NSApp runModalForWindow: p];
  if (code == NSOKButton)
    res = [[(multiline ? [tv string] : [field stringValue]) copy] autorelease];
  [p orderOut: nil];
  [p release];
  return res;
}

/* ------------------------------------------------------------------ */

static NSTextField *makeLabel(NSView *parent, NSString *s, NSRect r)
{
  NSTextField *t = [[[NSTextField alloc] initWithFrame: r] autorelease];
  [t setStringValue: s];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: 11]];
  [parent addSubview: t];
  return t;
}

static NSButton *makeButton(NSView *parent, NSString *title, NSRect r, id target, SEL a)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: r] autorelease];
  [b setTitle: title];
  [b setTarget: target];
  [b setAction: a];
  [b setFont: [NSFont systemFontOfSize: 11]];
  [parent addSubview: b];
  return b;
}

@implementation GVDocument

- (id) init
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  self = [super init];
  errorLine = -1;
  firstRender = YES;
  editorFontSize = [ud floatForKey: @"EditorFontSize"];
  if (editorFontSize < 6)
    editorFontSize = 12;
  pendingText = [defaultSource copy];
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [renderTimer invalidate];
  [highlightTimer invalidate];
  [watchTimer invalidate];
  [job cancel];
  [job release];
  [exportJob cancel];
  [exportJob release];
  [exportPath release];
  [exportFormat release];
  [graph release];
  [pendingText release];
  [fileDate release];
  [window release];
  [super dealloc];
}

/* ---- persistence ------------------------------------------------- */

- (BOOL) loadDataRepresentation: (NSData *)data ofType: (NSString *)type
{
  NSString *s = [[NSString alloc] initWithData: data encoding: NSUTF8StringEncoding];
  if (s == nil)
    s = [[NSString alloc] initWithData: data encoding: NSISOLatin1StringEncoding];
  if (s == nil)
    return NO;
  [self setSourceText: s];
  [s release];
  return YES;
}

- (NSData *) dataRepresentationOfType: (NSString *)type
{
  return [[self sourceText] dataUsingEncoding: NSUTF8StringEncoding];
}

- (BOOL) writeToFile: (NSString *)fileName ofType: (NSString *)type
{
  BOOL ok = [super writeToFile: fileName ofType: type];
  if (ok)
    {
      NSDictionary *a = [[NSFileManager defaultManager]
                          fileAttributesAtPath: fileName traverseLink: YES];
      ASSIGN(fileDate, [a fileModificationDate]);
    }
  return ok;
}

- (BOOL) readFromFile: (NSString *)fileName ofType: (NSString *)type
{
  BOOL ok = [super readFromFile: fileName ofType: type];
  if (ok)
    {
      NSDictionary *a = [[NSFileManager defaultManager]
                          fileAttributesAtPath: fileName traverseLink: YES];
      ASSIGN(fileDate, [a fileModificationDate]);
    }
  return ok;
}

- (void) setSourceText: (NSString *)s
{
  if (textView)
    {
      [[textView textStorage] replaceCharactersInRange:
                                NSMakeRange(0, [[textView string] length])
                                            withString: s];
      [self highlightNow];
      [self scheduleRender: 0.05];
    }
  else
    ASSIGN(pendingText, s);
}

- (NSString *) sourceText
{
  if (textView)
    return [[[textView string] copy] autorelease];
  return pendingText;
}

- (GVGraph *) graph { return graph; }
- (GVObject *) selection { return [graphView selection]; }

- (NSString *) engine
{
  NSString *e = [enginePopup titleOfSelectedItem];
  return e ? e : @"dot";
}

/* ---- window ------------------------------------------------------ */

- (NSView *) buildToolbar: (NSRect)r
{
  NSView *bar = [[[NSView alloc] initWithFrame: r] autorelease];
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSArray *engines = [GVTools layoutEngines];
  float x = 6, y = 6;
  NSString *defEngine = [ud stringForKey: @"DefaultEngine"];

  [bar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

  makeLabel(bar, @"Layout:", NSMakeRect(x, y + 3, 44, 18)); x += 46;
  enginePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(x, y, 90, 24)] autorelease];
  [enginePopup addItemsWithTitles: engines];
  if (defEngine && [engines containsObject: defEngine])
    [enginePopup selectItemWithTitle: defEngine];
  else if ([engines containsObject: @"dot"])
    [enginePopup selectItemWithTitle: @"dot"];
  [enginePopup setTarget: self];
  [enginePopup setAction: @selector(selectEngine:)];
  [bar addSubview: enginePopup];
  x += 96;

  modePopup = [[[NSPopUpButton alloc] initWithFrame: NSMakeRect(x, y, 82, 24)] autorelease];
  [modePopup addItemsWithTitles: [NSArray arrayWithObjects: @"Vector", @"Bitmap", nil]];
  [modePopup selectItemAtIndex: [ud integerForKey: @"RenderMode"] == 1 ? 1 : 0];
  [modePopup setTarget: self];
  [modePopup setAction: @selector(selectRenderMode:)];
  [bar addSubview: modePopup];
  x += 88;

  makeButton(bar, @"Render", NSMakeRect(x, y, 62, 24), self, @selector(render:));
  x += 66;
  autoCheck = [[[NSButton alloc] initWithFrame: NSMakeRect(x, y + 2, 54, 20)] autorelease];
  [autoCheck setButtonType: NSSwitchButton];
  [autoCheck setTitle: @"Live"];
  [autoCheck setFont: [NSFont systemFontOfSize: 11]];
  [autoCheck setState: [ud objectForKey: @"AutoRender"] == nil
                       || [ud boolForKey: @"AutoRender"] ? NSOnState : NSOffState];
  [autoCheck setTarget: self];
  [autoCheck setAction: @selector(toggleLiveCheck:)];
  [bar addSubview: autoCheck];
  x += 60;

  makeButton(bar, @"-", NSMakeRect(x, y, 24, 24), self, @selector(zoomOut:)); x += 26;
  zoomField = [[[NSTextField alloc] initWithFrame: NSMakeRect(x, y + 1, 50, 22)] autorelease];
  [zoomField setStringValue: @"100%"];
  [zoomField setAlignment: NSCenterTextAlignment];
  [zoomField setTarget: self];
  [zoomField setAction: @selector(zoomFieldChanged:)];
  [zoomField setFont: [NSFont systemFontOfSize: 11]];
  [bar addSubview: zoomField];
  x += 52;
  makeButton(bar, @"+", NSMakeRect(x, y, 24, 24), self, @selector(zoomIn:)); x += 26;
  makeButton(bar, @"Fit", NSMakeRect(x, y, 34, 24), self, @selector(zoomToFit:)); x += 36;
  makeButton(bar, @"1:1", NSMakeRect(x, y, 34, 24), self, @selector(actualSize:)); x += 42;

  makeLabel(bar, @"Args:", NSMakeRect(x, y + 3, 34, 18)); x += 36;
  argsField = [[[NSTextField alloc] initWithFrame:
                  NSMakeRect(x, y + 1, r.size.width - x - 220, 22)] autorelease];
  [argsField setStringValue: [ud stringForKey: @"DefaultArgs"] ? [ud stringForKey: @"DefaultArgs"] : @""];
  [argsField setTarget: self];
  [argsField setAction: @selector(render:)];
  [argsField setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [argsField setAutoresizingMask: NSViewWidthSizable];
  [argsField setToolTip: @"Extra command line options, e.g. -Gsplines=ortho -Nshape=box -Gdpi=150"];
  [bar addSubview: argsField];

  {
    NSTextField *fl = makeLabel(bar, @"Find:", NSMakeRect(r.size.width - 210, y + 3, 34, 18));
    [fl setAutoresizingMask: NSViewMinXMargin];
  }
  findField = [[[NSTextField alloc] initWithFrame:
                  NSMakeRect(r.size.width - 174, y + 1, 166, 22)] autorelease];
  [findField setTarget: self];
  [findField setAction: @selector(findInGraph:)];
  [findField setAutoresizingMask: NSViewMinXMargin];
  [findField setToolTip: @"Find a node by name or label; press Return again for the next match"];
  [bar addSubview: findField];
  return bar;
}

- (void) makeWindowControllers
{
  NSRect frame = NSMakeRect(60, 40, 1120, 720);
  NSView *cv;
  NSWindowController *wc;
  NSRect cb;
  float barH = 36, statusH = 22;
  NSRect vis = [[NSScreen mainScreen] visibleFrame];

  if (frame.size.width > vis.size.width - 40) frame.size.width = vis.size.width - 40;
  if (frame.size.height > vis.size.height - 60) frame.size.height = vis.size.height - 60;
  if (frame.size.width < 640) frame.size.width = 640;
  if (frame.size.height < 400) frame.size.height = 400;
  frame.origin.x = vis.origin.x + MIN(120, MAX(0, vis.size.width - frame.size.width));
  frame.origin.y = NSMaxY(vis) - frame.size.height - 40;

  window = [[NSWindow alloc] initWithContentRect: frame
                                       styleMask: NSTitledWindowMask
                                                | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [window setMinSize: NSMakeSize(640, 400)];
  [window setDelegate: self];
  cv = [window contentView];
  cb = [cv bounds];

  [cv addSubview: [self buildToolbar: NSMakeRect(0, cb.size.height - barH,
                                                 cb.size.width, barH)]];

  /* status bar */
  statusField = makeLabel(cv, @"", NSMakeRect(8, 2, cb.size.width - 220, 18));
  [statusField setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  cursorField = makeLabel(cv, @"Line 1, Col 1", NSMakeRect(cb.size.width - 200, 2, 192, 18));
  [cursorField setAlignment: NSRightTextAlignment];
  [cursorField setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];

  /* splits */
  vsplit = [[[NSSplitView alloc] initWithFrame:
               NSMakeRect(0, statusH, cb.size.width,
                          cb.size.height - barH - statusH)] autorelease];
  [vsplit setVertical: NO];
  [vsplit setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [vsplit setDelegate: self];

  hsplit = [[[NSSplitView alloc] initWithFrame:
               NSMakeRect(0, 0, cb.size.width, cb.size.height - barH - statusH - 100)]
             autorelease];
  [hsplit setVertical: YES];
  [hsplit setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [hsplit setDelegate: self];

  textScroll = [[[NSScrollView alloc] initWithFrame:
                   NSMakeRect(0, 0, 430, [hsplit frame].size.height)] autorelease];
  [textScroll setHasVerticalScroller: YES];
  [textScroll setHasHorizontalScroller: YES];
  [textScroll setBorderType: NSBezelBorder];
  [textScroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  textView = [[[NSTextView alloc] initWithFrame:
                 NSMakeRect(0, 0, [textScroll contentSize].width,
                            [textScroll contentSize].height)] autorelease];
  [textView setRichText: NO];
  [textView setImportsGraphics: NO];
  [textView setAllowsUndo: YES];
  [textView setUsesFindPanel: YES];
  [textView setFont: [NSFont userFixedPitchFontOfSize: editorFontSize]];
  [textView setHorizontallyResizable: YES];
  [textView setVerticallyResizable: YES];
  [textView setMaxSize: NSMakeSize(1e7, 1e7)];
  [[textView textContainer] setWidthTracksTextView: NO];
  [[textView textContainer] setContainerSize: NSMakeSize(1e7, 1e7)];
  [textView setAutoresizingMask: NSViewHeightSizable];
  [textView setDelegate: self];
  [textScroll setDocumentView: textView];

  graphScroll = [[[NSScrollView alloc] initWithFrame:
                    NSMakeRect(0, 0, cb.size.width - 440, [hsplit frame].size.height)]
                  autorelease];
  [graphScroll setHasVerticalScroller: YES];
  [graphScroll setHasHorizontalScroller: YES];
  [graphScroll setBorderType: NSBezelBorder];
  [graphScroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  graphView = [[[GVGraphView alloc] initWithFrame:
                  NSMakeRect(0, 0, [graphScroll contentSize].width,
                             [graphScroll contentSize].height)] autorelease];
  [graphView setDelegate: self];
  [graphView setRenderMode: [modePopup indexOfSelectedItem]];
  [graphView setMessage: @"Rendering..."];
  [graphScroll setDocumentView: graphView];
  [[graphScroll contentView] setPostsBoundsChangedNotifications: YES];

  [hsplit addSubview: textScroll];
  [hsplit addSubview: graphScroll];

  msgScroll = [[[NSScrollView alloc] initWithFrame:
                  NSMakeRect(0, 0, cb.size.width, 90)] autorelease];
  [msgScroll setHasVerticalScroller: YES];
  [msgScroll setBorderType: NSBezelBorder];
  [msgScroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  messages = [[[NSTextView alloc] initWithFrame:
                 NSMakeRect(0, 0, [msgScroll contentSize].width, 90)] autorelease];
  [messages setEditable: NO];
  [messages setRichText: YES];
  [messages setFont: [NSFont userFixedPitchFontOfSize: 10]];
  [messages setAutoresizingMask: NSViewWidthSizable];
  [msgScroll setDocumentView: messages];

  [vsplit addSubview: hsplit];
  [vsplit addSubview: msgScroll];
  [cv addSubview: vsplit];
  [vsplit adjustSubviews];
  [hsplit adjustSubviews];

  wc = [[NSWindowController alloc] initWithWindow: window];
  [wc setShouldCloseDocument: YES];
  [self addWindowController: wc];
  [wc release];

  [textView setString: pendingText ? pendingText : @""];
  DESTROY(pendingText);
  [self highlightNow];
  [[textView undoManager] removeAllActions];

  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(textSelectionChanged:)
           name: NSTextViewDidChangeSelectionNotification object: textView];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(graphScrollResized:)
           name: NSViewFrameDidChangeNotification object: graphScroll];

  watchTimer = [NSTimer scheduledTimerWithTimeInterval: 1.5 target: self
                                              selector: @selector(checkFile:)
                                              userInfo: nil repeats: YES];
  [self scheduleRender: 0.05];
}

- (void) windowControllerDidLoadNib: (NSWindowController *)wc
{
}

- (void) showWindows
{
  [super showWindows];
  [window makeFirstResponder: textView];
  [self layoutSplits];
  /* Some compositors (e.g. Xwayland window managers) shrink new windows to
     a tiny default size; restore the intended frame once it is mapped. */
  [self performSelector: @selector(enforceFrame:) withObject: nil afterDelay: 0.4];
  [self performSelector: @selector(enforceFrame:) withObject: nil afterDelay: 1.2];
}

- (void) enforceFrame: (id)sender
{
  NSRect f = [window frame];
  NSSize min = [window minSize];
  if (f.size.width < min.width || f.size.height < min.height)
    {
      NSRect vis = [[window screen] visibleFrame];
      NSRect want = NSMakeRect(f.origin.x, f.origin.y, 1120, 720);
      if (want.size.width > vis.size.width) want.size.width = vis.size.width;
      if (want.size.height > vis.size.height) want.size.height = vis.size.height;
      if (NSMaxY(want) > NSMaxY(vis)) want.origin.y = NSMaxY(vis) - want.size.height;
      if (want.origin.y < vis.origin.y) want.origin.y = vis.origin.y;
      if (NSMaxX(want) > NSMaxX(vis)) want.origin.x = NSMaxX(vis) - want.size.width;
      [window setFrame: want display: YES];
      [self layoutSplits];
      [self zoomToFitIfSmall];
    }
}

- (void) zoomToFitIfSmall
{
  if (graph)
    {
      float f = [graphView fitScaleForSize: [graphScroll contentSize]];
      [self setScale: f < 1 ? f : 1];
    }
}

- (void) layoutSplits
{
  NSRect vb = [vsplit bounds];
  float div = [vsplit dividerThickness];
  float msgH = 90;
  NSRect hb;
  float leftW;
  [hsplit setFrame: NSMakeRect(0, 0, vb.size.width, vb.size.height - msgH - div)];
  [msgScroll setFrame: NSMakeRect(0, vb.size.height - msgH, vb.size.width, msgH)];
  [vsplit adjustSubviews];
  hb = [hsplit bounds];
  leftW = floor(hb.size.width * 0.36);
  [textScroll setFrame: NSMakeRect(0, 0, leftW, hb.size.height)];
  [graphScroll setFrame: NSMakeRect(leftW + [hsplit dividerThickness], 0,
                                    hb.size.width - leftW - [hsplit dividerThickness],
                                    hb.size.height)];
  [hsplit adjustSubviews];
}

- (NSUndoManager *) windowWillReturnUndoManager: (NSWindow *)w
{
  return [self undoManager];
}

- (void) windowDidBecomeMain: (NSNotification *)n
{
  [[NSNotificationCenter defaultCenter]
    postNotificationName: GVDocumentGraphDidChangeNotification object: self];
}

- (void) windowWillClose: (NSNotification *)n
{
  [watchTimer invalidate];
  watchTimer = nil;
  [renderTimer invalidate];
  renderTimer = nil;
  [highlightTimer invalidate];
  highlightTimer = nil;
  [job cancel];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: GVDocumentGraphDidChangeNotification object: nil];
}

- (void) graphScrollResized: (NSNotification *)n
{
  [graphView setScale: [graphView scale]];
}

/* ---- external file changes --------------------------------------- */

- (void) checkFile: (NSTimer *)t
{
  NSString *fn = [self fileName];
  NSDictionary *a;
  NSDate *d;
  if (fn == nil || fileDate == nil)
    return;
  a = [[NSFileManager defaultManager] fileAttributesAtPath: fn traverseLink: YES];
  d = [a fileModificationDate];
  if (d == nil || [d isEqualToDate: fileDate])
    return;
  ASSIGN(fileDate, d);
  if ([self isDocumentEdited])
    {
      if (NSRunAlertPanel(@"File Changed",
                          @"%@ was changed by another program. Reload it and "
                          @"discard your changes?", @"Keep Mine", @"Reload", nil,
                          [fn lastPathComponent]) == NSAlertDefaultReturn)
        return;
    }
  {
    NSString *s = [NSString stringWithContentsOfFile: fn];
    if (s)
      {
        NSRange sel = [textView selectedRange];
        [self setSourceText: s];
        if (NSMaxRange(sel) <= [s length])
          [textView setSelectedRange: sel];
        [self updateChangeCount: NSChangeCleared];
        [self log: [NSString stringWithFormat: @"Reloaded %@ (changed on disk)",
                             [fn lastPathComponent]] color: [NSColor blueColor]];
  keepLog = YES;
      }
  }
}

/* ---- highlighting ------------------------------------------------ */

- (void) highlightNow
{
  NSTextStorage *ts = [textView textStorage];
  [highlightTimer invalidate];
  highlightTimer = nil;
  GVHighlight(ts, [NSFont userFixedPitchFontOfSize: editorFontSize]);
  if (errorLine > 0)
    {
      NSRange r = GVRangeOfLine([ts string], errorLine);
      if (NSMaxRange(r) <= [ts length] && r.length > 0)
        [ts addAttribute: NSBackgroundColorAttributeName
                   value: [NSColor colorWithCalibratedRed: 1 green: 0.82
                                                     blue: 0.82 alpha: 1]
                   range: r];
    }
  [textView setTypingAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: editorFontSize], NSFontAttributeName,
    [NSColor blackColor], NSForegroundColorAttributeName, nil]];
}

- (void) highlightTimerFired: (NSTimer *)t
{
  highlightTimer = nil;
  [self highlightNow];
}

- (void) textDidChange: (NSNotification *)n
{
  if ([n object] != textView)
    return;
  [self updateChangeCount: NSChangeDone];
  [highlightTimer invalidate];
  if ([[textView string] length] < 60000)
    [self highlightNow];
  else
    highlightTimer = [NSTimer scheduledTimerWithTimeInterval: 0.5 target: self
                        selector: @selector(highlightTimerFired:)
                        userInfo: nil repeats: NO];
  if ([autoCheck state] == NSOnState)
    {
      float delay = [[NSUserDefaults standardUserDefaults] floatForKey: @"RenderDelay"];
      [self scheduleRender: delay > 0 ? delay : 0.6];
    }
}

- (void) textSelectionChanged: (NSNotification *)n
{
  int col, line;
  NSRange sel = [textView selectedRange];
  line = GVLineOfIndex([textView string], sel.location, &col);
  if (sel.length)
    [cursorField setStringValue: [NSString stringWithFormat:
                                   @"Line %d, Col %d (%lu selected)", line, col,
                                   (unsigned long)sel.length]];
  else
    [cursorField setStringValue: [NSString stringWithFormat: @"Line %d, Col %d", line, col]];
  colorInsertActive = NO;
}

/* ---- messages ---------------------------------------------------- */

- (void) note: (NSString *)s
{
  [self log: s color: [NSColor blueColor]];
  keepLog = YES;
  keepLog = YES;
}

- (void) log: (NSString *)s color: (NSColor *)c
{
  NSTextStorage *ts = [messages textStorage];
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 10], NSFontAttributeName,
    c ? c : [NSColor blackColor], NSForegroundColorAttributeName, nil];
  NSAttributedString *as;
  if (![s hasSuffix: @"\n"])
    s = [s stringByAppendingString: @"\n"];
  as = [[[NSAttributedString alloc] initWithString: s attributes: a] autorelease];
  [ts appendAttributedString: as];
  if ([ts length] > 200000)
    [ts deleteCharactersInRange: NSMakeRange(0, [ts length] - 150000)];
  [messages scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) clearLog
{
  [[messages textStorage] deleteCharactersInRange:
                            NSMakeRange(0, [[messages textStorage] length])];
}

/* ---- rendering --------------------------------------------------- */

- (void) scheduleRender: (float)delay
{
  [renderTimer invalidate];
  renderTimer = [NSTimer scheduledTimerWithTimeInterval: delay target: self
                                               selector: @selector(renderTimerFired:)
                                               userInfo: nil repeats: NO];
}

- (void) renderTimerFired: (NSTimer *)t
{
  renderTimer = nil;
  [self render: nil];
}

- (NSString *) documentDirectory
{
  NSString *fn = [self fileName];
  return fn ? [fn stringByDeletingLastPathComponent] : NSHomeDirectory();
}

- (NSString *) effectiveEngine
{
  NSString *l = graph ? [graph->root attr: @"layout"] : nil;
  return [l length] ? l : [self engine];
}

- (NSArray *) extraArgs
{
  NSMutableArray *a = [NSMutableArray arrayWithArray:
                         [GVTools splitArguments: [argsField stringValue]]];
  /* keep neato output coordinates equal to input coordinates so that
     nodes dragged in the view are pinned exactly where they were dropped */
  if ([[self effectiveEngine] isEqualToString: @"neato"])
    [a insertObject: @"-Gnotranslate=true" atIndex: 0];
  return a;
}

- (void) render: (id)sender
{
  NSMutableArray *fmts = [NSMutableArray arrayWithObject: @"json"];
  NSMutableArray *args = [NSMutableArray arrayWithArray: [self extraArgs]];

  [renderTimer invalidate];
  renderTimer = nil;
  if (textView == nil)
    return;
  if (job)
    {
      [job cancel];
      DESTROY(job);
    }
  if ([graphView renderMode] == GVRenderBitmap)
    {
      float dpi = [[NSUserDefaults standardUserDefaults] floatForKey: @"BitmapDPI"];
      BOOL userDPI = NO;
      NSUInteger i;
      for (i = 0; i < [args count]; i++)
        if ([[args objectAtIndex: i] hasPrefix: @"-Gdpi"]
            || [[args objectAtIndex: i] hasPrefix: @"-Gresolution"])
          userDPI = YES;
      if (!userDPI)
        [args insertObject: [NSString stringWithFormat: @"-Gdpi=%g",
                                      dpi > 0 ? dpi : 144.0] atIndex: 0];
      [fmts addObject: @"png"];
    }
  jobHadNotranslate = [args containsObject: @"-Gnotranslate=true"];
  job = [[GVRenderJob alloc] initWithSource: [textView string]
                                     engine: [self engine]
                                    formats: fmts
                                  extraArgs: args
                                  directory: [self documentDirectory]
                                     target: self
                                     action: @selector(renderDone:)];
  [statusField setStringValue: [NSString stringWithFormat: @"Running %@...", [self engine]]];
  [job start];
}

- (NSString *) cleanMessages: (NSString *)s
{
  /* replace temporary file names with the document name */
  NSString *name = [self fileName] ? [[self fileName] lastPathComponent] : [self displayName];
  NSMutableString *out = [NSMutableString string];
  NSArray *lines = [s componentsSeparatedByString: @"\n"];
  NSUInteger i;
  for (i = 0; i < [lines count]; i++)
    {
      NSString *l = [lines objectAtIndex: i];
      NSRange r = [l rangeOfString: @"dotstep-"];
      if (r.location != NSNotFound)
        {
          NSRange start = [l rangeOfString: NSTemporaryDirectory()];
          NSRange end = [l rangeOfString: @".gv" options: 0
                                   range: NSMakeRange(r.location, [l length] - r.location)];
          if (start.location == NSNotFound) start = r;
          if (end.location != NSNotFound)
            l = [NSString stringWithFormat: @"%@%@%@", [l substringToIndex: start.location],
                          name, [l substringFromIndex: NSMaxRange(end)]];
        }
      if ([l length])
        [out appendFormat: @"%@\n", l];
    }
  return out;
}

- (int) parseErrorLine: (NSString *)err
{
  NSRange r = [err rangeOfString: @"in line "];
  if (r.location == NSNotFound)
    r = [err rangeOfString: @"line "];
  if (r.location != NSNotFound)
    return [[err substringFromIndex: NSMaxRange(r)] intValue];
  return -1;
}

- (void) renderDone: (GVRenderJob *)j
{
  NSString *err = [self cleanMessages: j->errors ? j->errors : @""];
  NSData *json = [j outputForFormat: @"json"];
  NSData *png = [j outputForFormat: @"png"];
  int oldErrorLine = errorLine;
  GVGraph *g = nil;
  NSString *perr = nil;

  if (j != job)
    return;
  if (keepLog)
    keepLog = NO;
  else
    [self clearLog];
  errorLine = -1;
  if (j->status == 0 && [json length])
    g = [GVGraph graphWithJSONData: json error: &perr];

  if (g)
    {
      g->imageBase = [[self documentDirectory] retain];
      ASSIGN(graph, g);
      [graphView setGraph: g];
      if (png)
        {
          NSImage *img = [[[NSImage alloc] initWithData: png] autorelease];
          NSImageRep *rep = [[img representations] count]
            ? [[img representations] objectAtIndex: 0] : nil;
          NSSize pad = [g pad];
          float wpt = g->bb.size.width + 2 * pad.width;
          float dpi = (rep && wpt > 0) ? [rep pixelsWide] * 72.0 / wpt : 72.0;
          [graphView setBitmap: img dpi: dpi];
        }
      else
        [graphView setBitmap: nil dpi: 72];
      if (firstRender)
        {
          NSSize vis = [graphScroll contentSize];
          float f = [graphView fitScaleForSize: vis];
          firstRender = NO;
          [self setScale: f < 1 ? f : 1];
        }
      [statusField setStringValue:
        [NSString stringWithFormat: @"%@: %lu nodes, %lu edges, %lu clusters  -  %.0f x %.0f pt  -  %.2fs",
                  [self effectiveEngine], (unsigned long)[g->nodes count],
                  (unsigned long)[g->edges count], (unsigned long)[g->clusters count],
                  g->bb.size.width, g->bb.size.height, j->elapsed]];
      if ([err length])
        [self log: err color: [NSColor colorWithCalibratedRed: 0.6 green: 0.4 blue: 0 alpha: 1]];
      else
        [self log: [NSString stringWithFormat: @"OK (%@, %.2fs)", [self effectiveEngine], j->elapsed]
            color: [NSColor colorWithCalibratedRed: 0 green: 0.45 blue: 0 alpha: 1]];
      [[NSNotificationCenter defaultCenter]
        postNotificationName: GVDocumentGraphDidChangeNotification object: self];
    }
  else
    {
      if ([err length] == 0)
        err = perr ? perr : [NSString stringWithFormat: @"%@ failed (status %d)",
                                      [self engine], j->status];
      if (perr && j->status == 0)
        {
          /* layout succeeded but JSON was unusable: fall back to bitmap */
          [self log: [NSString stringWithFormat: @"%@ - showing bitmap rendering", perr]
              color: [NSColor redColor]];
          if (png)
            [graphView setBitmap: [[[NSImage alloc] initWithData: png] autorelease] dpi: 144];
          else if ([graphView renderMode] != GVRenderBitmap)
            {
              [modePopup selectItemAtIndex: 1];
              [self selectRenderMode: modePopup];
            }
        }
      [self log: err color: [NSColor redColor]];
      errorLine = [self parseErrorLine: err];
      [statusField setStringValue: errorLine > 0
        ? [NSString stringWithFormat: @"Error in line %d (showing last good layout)", errorLine]
        : @"Error (showing last good layout)"];
      if (graph == nil)
        [graphView setMessage: @"Cannot lay out graph - see messages below"];
    }
  if (errorLine != oldErrorLine)
    [self highlightNow];
  DESTROY(job);
  /* the graph's own layout attribute only becomes known after a render */
  if (g && [[self effectiveEngine] isEqualToString: @"neato"] && !jobHadNotranslate)
    [self render: nil];
}

/* ---- zoom -------------------------------------------------------- */

- (void) setScale: (float)s
{
  NSRect vis = [graphView visibleRect];
  NSPoint c = [graphView graphPointForViewPoint:
                           NSMakePoint(NSMidX(vis), NSMidY(vis))];
  [graphView setScale: s];
  {
    NSPoint v = [graphView viewPointForGraphPoint: c];
    NSRect nv = [graphView visibleRect];
    [graphView scrollPoint: NSMakePoint(v.x - nv.size.width / 2,
                                        v.y - nv.size.height / 2)];
  }
  [zoomField setStringValue: [NSString stringWithFormat: @"%.0f%%", [graphView scale] * 100]];
}

- (void) zoomIn: (id)sender { [self setScale: [graphView scale] * 1.25]; }
- (void) zoomOut: (id)sender { [self setScale: [graphView scale] / 1.25]; }
- (void) actualSize: (id)sender { [self setScale: 1.0]; }

- (void) zoomToFit: (id)sender
{
  [self setScale: [graphView fitScaleForSize: [graphScroll contentSize]]];
}

- (void) zoomFieldChanged: (id)sender
{
  float f = [[zoomField stringValue] floatValue];
  if (f > 0)
    [self setScale: f / 100.0];
}

- (void) graphView: (GVGraphView *)v zoomBy: (float)factor
{
  [self setScale: [graphView scale] * factor];
}

- (void) toggleGrid: (id)sender
{
  [graphView setShowGrid: ![graphView showGrid]];
}

/* ---- engine / mode ----------------------------------------------- */

- (void) selectEngine: (id)sender
{
  if ([sender isKindOfClass: [NSMenuItem class]])
    [enginePopup selectItemWithTitle: [sender title]];
  [self render: nil];
}

- (void) selectRenderMode: (id)sender
{
  int m;
  if ([sender isKindOfClass: [NSMenuItem class]])
    {
      m = [sender tag];
      [modePopup selectItemAtIndex: m];
    }
  else
    m = [modePopup indexOfSelectedItem];
  [graphView setRenderMode: m];
  [self render: nil];
}

- (void) toggleLiveCheck: (id)sender
{
  if ([autoCheck state] == NSOnState)
    [self render: nil];
}

- (void) toggleAutoRender: (id)sender
{
  [autoCheck setState: [autoCheck state] == NSOnState ? NSOffState : NSOnState];
  [self toggleLiveCheck: nil];
}

- (BOOL) validateMenuItem: (id)item
{
  SEL a = [item action];
  if (a == @selector(selectEngine:))
    [item setState: [[item title] isEqualToString: [self engine]] ? NSOnState : NSOffState];
  else if (a == @selector(selectRenderMode:))
    [item setState: [item tag] == [modePopup indexOfSelectedItem] ? NSOnState : NSOffState];
  else if (a == @selector(toggleAutoRender:))
    [item setState: [autoCheck state]];
  else if (a == @selector(toggleGrid:))
    [item setState: [graphView showGrid] ? NSOnState : NSOffState];
  else if (a == @selector(goToSource:) || a == @selector(deleteSelection:))
    return [graphView selection] != nil;
  else if (a == @selector(goToError:))
    return errorLine > 0;
  return [super validateMenuItem: item];
}

/* ---- selection / inspector --------------------------------------- */

- (void) graphView: (GVGraphView *)v selectionChanged: (GVObject *)o
{
  if (o)
    [statusField setStringValue: [NSString stringWithFormat: @"Selected %@ %@",
                                           GVKindName(o->kind), [o displayName]]];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: GVDocumentSelectionDidChangeNotification object: self];
}

- (void) selectObject: (GVObject *)o
{
  [graphView setSelection: o];
  [graphView scrollToObject: o];
  [self graphView: graphView selectionChanged: o];
}

- (void) selectSourceRange: (NSRange)r
{
  if (r.location == NSNotFound)
    {
      NSBeep();
      return;
    }
  [window makeFirstResponder: textView];
  [textView setSelectedRange: r];
  [textView scrollRangeToVisible: r];
}

- (NSRange) sourceRangeOfObject: (GVObject *)o
{
  NSString *src = [textView string];
  if (o == nil)
    return NSMakeRange(NSNotFound, 0);
  switch (o->kind)
    {
    case GVKindNode:
      return GVFindNode(src, o->name);
    case GVKindEdge:
      {
        NSRange r = GVFindEdge(src, o->tailName, o->headName);
        if (r.location == NSNotFound && !graph->directed)
          r = GVFindEdge(src, o->headName, o->tailName);
        return r;
      }
    case GVKindCluster:
    case GVKindSubgraph:
      {
        NSUInteger n, i;
        GVToken *t = GVTokenize(src, &n);
        NSRange r = NSMakeRange(NSNotFound, 0);
        for (i = 0; i + 1 < n; i++)
          if (t[i].type == GVTokKeyword
              && [[GVTokenValue(src, t[i]) lowercaseString] isEqualToString: @"subgraph"]
              && [GVTokenValue(src, t[i + 1]) isEqualToString: o->name])
            {
              r = NSMakeRange(t[i].start, t[i + 1].start + t[i + 1].length - t[i].start);
              break;
            }
        free(t);
        return r;
      }
    case GVKindGraph:
      return NSMakeRange(0, 0);
    }
  return NSMakeRange(NSNotFound, 0);
}

- (void) goToSource: (id)sender
{
  [self selectSourceRange: [self sourceRangeOfObject: [graphView selection]]];
}

- (void) goToError: (id)sender
{
  if (errorLine > 0)
    {
      NSRange r = GVRangeOfLine([textView string], errorLine);
      [self selectSourceRange: NSMakeRange(r.location, 0)];
      [textView scrollRangeToVisible: r];
    }
}

- (void) goToLine: (id)sender
{
  NSString *s = GVRunPrompt(@"Go to Line", @"Line number:", @"", NO);
  if (s && [s intValue] > 0)
    {
      NSRange r = GVRangeOfLine([textView string], [s intValue]);
      [self selectSourceRange: r];
    }
}

/* Select in the graph the node whose name is at (or selected in) the
   source cursor. */
- (void) showInGraph: (id)sender
{
  NSString *src = [textView string];
  NSRange sel = [textView selectedRange];
  NSUInteger n, i;
  GVToken *t;
  NSString *name = nil;
  GVObject *o = nil;

  if (graph == nil)
    return;
  t = GVTokenize(src, &n);
  for (i = 0; i < n; i++)
    if (sel.location >= t[i].start && sel.location <= t[i].start + t[i].length
        && (t[i].type == GVTokID || t[i].type == GVTokString || t[i].type == GVTokNumber))
      {
        name = GVTokenValue(src, t[i]);
        break;
      }
  free(t);
  if (name)
    {
      o = [graph objectNamed: name kind: GVKindNode];
      if (o == nil)
        o = [graph objectNamed: name kind: GVKindCluster];
    }
  if (o)
    [self selectObject: o];
  else
    NSBeep();
}

- (void) findInGraph: (id)sender
{
  NSString *q = [[findField stringValue] lowercaseString];
  NSMutableArray *matches = [NSMutableArray array];
  NSUInteger i;
  if (graph == nil || [q length] == 0)
    return;
  for (i = 0; i < [graph->nodes count]; i++)
    {
      GVObject *o = [graph->nodes objectAtIndex: i];
      NSString *label = [[o attr: @"label"] lowercaseString];
      if ([[o->name lowercaseString] rangeOfString: q].location != NSNotFound
          || (label && [label rangeOfString: q].location != NSNotFound))
        [matches addObject: o];
    }
  for (i = 0; i < [graph->clusters count]; i++)
    {
      GVObject *o = [graph->clusters objectAtIndex: i];
      NSString *label = [[o attr: @"label"] lowercaseString];
      if ([[o->name lowercaseString] rangeOfString: q].location != NSNotFound
          || (label && [label rangeOfString: q].location != NSNotFound))
        [matches addObject: o];
    }
  if ([matches count] == 0)
    {
      [statusField setStringValue: [NSString stringWithFormat: @"'%@' not found",
                                             [findField stringValue]]];
      NSBeep();
      return;
    }
  findIndex = (findIndex + 1) % [matches count];
  [self selectObject: [matches objectAtIndex: findIndex]];
  [statusField setStringValue: [NSString stringWithFormat: @"Match %lu of %lu",
                                         (unsigned long)findIndex + 1,
                                         (unsigned long)[matches count]]];
}

/* ---- source editing ---------------------------------------------- */

- (void) replaceRange: (NSRange)r withString: (NSString *)s
{
  if ([textView shouldChangeTextInRange: r replacementString: s])
    {
      [[textView textStorage] replaceCharactersInRange: r withString: s];
      [textView didChangeText];
      [textView setSelectedRange: NSMakeRange(r.location + [s length], 0)];
    }
}

- (void) appendStatement: (NSString *)stmt
{
  NSString *src = [textView string];
  NSUInteger loc = GVAppendLocation(src);
  NSString *ins;
  if (loc == NSNotFound)
    {
      NSBeep();
      [self log: @"Cannot find the closing brace of the graph" color: [NSColor redColor]];
      return;
    }
  /* keep the closing brace on its own line */
  if (loc > 0 && [src characterAtIndex: loc - 1] != '\n')
    ins = [NSString stringWithFormat: @"\n  %@\n", stmt];
  else
    ins = [NSString stringWithFormat: @"  %@\n", stmt];
  [self replaceRange: NSMakeRange(loc, 0) withString: ins];
}

- (void) insertSnippet: (id)sender
{
  NSString *s = nil;
  NSRange sel;
  if ([sender isKindOfClass: [NSString class]])
    s = sender;
  else if ([sender respondsToSelector: @selector(representedObject)])
    s = [sender representedObject];
  if (![s isKindOfClass: [NSString class]] || textView == nil)
    return;
  sel = [textView selectedRange];
  [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: textView];
  {
    NSRange caret = [s rangeOfString: @"$|"];
    NSString *clean = [s stringByReplacingOccurrencesOfString: @"$|" withString: @""];
    [self replaceRange: sel withString: clean];
    if (caret.location != NSNotFound)
      [textView setSelectedRange: NSMakeRange(sel.location + caret.location, 0)];
  }
}

static NSString *quoteValue(NSString *v)
{
  NSUInteger len = [v length];
  if (len > 1 && [v characterAtIndex: 0] == '<' && [v characterAtIndex: len - 1] == '>')
    return v;
  return GVQuoteID(v);
}

/* Rewrites the attribute list starting at token index "open" ('[') so
   that attr=val is set (or removed if val is nil). */
- (BOOL) editAttrListInSource: (NSString *)src tokens: (GVToken *)t count: (NSUInteger)n
                         open: (NSUInteger)open attr: (NSString *)attr value: (NSString *)val
{
  NSUInteger i = open + 1, close = NSNotFound;
  NSMutableArray *keys = [NSMutableArray array], *vals = [NSMutableArray array];
  NSMutableString *out;
  BOOL found = NO;
  NSUInteger k;

  while (i < n)
    {
      if (t[i].type == GVTokPunct && t[i].ch == ']')
        {
          close = i;
          break;
        }
      if (t[i].type == GVTokComment || (t[i].type == GVTokPunct
                                        && (t[i].ch == ',' || t[i].ch == ';')))
        {
          i++;
          continue;
        }
      if (i + 2 < n && t[i + 1].type == GVTokPunct && t[i + 1].ch == '=')
        {
          [keys addObject: GVTokenValue(src, t[i])];
          [vals addObject: [src substringWithRange: NSMakeRange(t[i + 2].start, t[i + 2].length)]];
          i += 3;
        }
      else
        {
          [keys addObject: GVTokenValue(src, t[i])];
          [vals addObject: @"true"];
          i++;
        }
    }
  if (close == NSNotFound)
    return NO;
  for (k = 0; k < [keys count]; k++)
    if ([[keys objectAtIndex: k] isEqualToString: attr])
      {
        if (val)
          [vals replaceObjectAtIndex: k withObject: quoteValue(val)];
        else
          {
            [keys removeObjectAtIndex: k];
            [vals removeObjectAtIndex: k];
          }
        found = YES;
        break;
      }
  if (!found && val)
    {
      [keys addObject: attr];
      [vals addObject: quoteValue(val)];
    }
  out = [NSMutableString stringWithString: @"["];
  for (k = 0; k < [keys count]; k++)
    [out appendFormat: @"%@%@=%@", k ? @", " : @"", [keys objectAtIndex: k],
         [vals objectAtIndex: k]];
  [out appendString: @"]"];
  [self replaceRange: NSMakeRange(t[open].start, t[close].start + 1 - t[open].start)
          withString: out];
  return YES;
}

- (void) setAttribute: (NSString *)attr value: (NSString *)val forObject: (GVObject *)o
{
  NSString *src = [textView string];
  NSUInteger n, i;
  GVToken *t;
  BOOL done = NO;
  NSString *assign;

  if ([attr length] == 0)
    return;
  if (o == nil)
    o = graph ? graph->root : nil;
  if (o == nil)
    return;
  assign = val ? [NSString stringWithFormat: @"%@=%@", attr, quoteValue(val)] : nil;
  t = GVTokenize(src, &n);

  if (o->kind == GVKindNode)
    {
      /* last "name [" node statement wins in DOT; edit that one */
      NSInteger best = -1;
      int depth = 0;
      for (i = 0; i + 1 < n; i++)
        {
          if (t[i].type == GVTokPunct && t[i].ch == '[') depth++;
          if (t[i].type == GVTokPunct && t[i].ch == ']') depth--;
          if (depth == 0 && (t[i].type == GVTokID || t[i].type == GVTokString
                             || t[i].type == GVTokNumber)
              && t[i + 1].type == GVTokPunct && t[i + 1].ch == '['
              && (i == 0 || (t[i - 1].type != GVTokEdgeOp && t[i - 1].type != GVTokKeyword
                             && !(t[i - 1].type == GVTokPunct && t[i - 1].ch == '=')))
              && [GVTokenValue(src, t[i]) isEqualToString: o->name])
            best = i + 1;
        }
      if (best >= 0)
        done = [self editAttrListInSource: src tokens: t count: n open: best
                                     attr: attr value: val];
      if (!done && val)
        {
          [self appendStatement: [NSString stringWithFormat: @"%@ [%@];",
                                           GVQuoteID(o->name), assign]];
          done = YES;
        }
    }
  else if (o->kind == GVKindEdge)
    {
      NSRange r = GVFindEdge(src, o->tailName, o->headName);
      if (r.location == NSNotFound && !graph->directed)
        r = GVFindEdge(src, o->headName, o->tailName);
      if (r.location != NSNotFound)
        {
          NSUInteger end = NSMaxRange(r);
          /* skip the rest of an edge chain and ports */
          for (i = 0; i < n && t[i].start < end; i++)
            ;
          while (i + 1 < n && ((t[i].type == GVTokPunct && t[i].ch == ':')
                               || t[i].type == GVTokEdgeOp))
            {
              i += 2;
              end = t[i - 1].start + t[i - 1].length;
            }
          if (i < n && t[i].type == GVTokPunct && t[i].ch == '[')
            done = [self editAttrListInSource: src tokens: t count: n open: i
                                         attr: attr value: val];
          else if (val)
            {
              [self replaceRange: NSMakeRange(end, 0)
                      withString: [NSString stringWithFormat: @" [%@]", assign]];
              done = YES;
            }
        }
      if (!done)
        [self log: @"Cannot locate this edge in the source" color: [NSColor redColor]];
      done = YES;
    }
  else if (o->kind == GVKindCluster || o->kind == GVKindSubgraph)
    {
      for (i = 0; i + 2 < n; i++)
        if (t[i].type == GVTokKeyword
            && [[GVTokenValue(src, t[i]) lowercaseString] isEqualToString: @"subgraph"]
            && [GVTokenValue(src, t[i + 1]) isEqualToString: o->name]
            && t[i + 2].type == GVTokPunct && t[i + 2].ch == '{')
          {
            NSUInteger j = i + 2;
            int depth = 0;
            for (; j < n; j++)
              {
                if (t[j].type == GVTokPunct && t[j].ch == '{') depth++;
                if (t[j].type == GVTokPunct && t[j].ch == '}')
                  {
                    depth--;
                    if (depth == 0)
                      break;
                  }
              }
            if (j < n && val)
              {
                [self replaceRange: NSMakeRange(t[j].start, 0)
                        withString: [NSString stringWithFormat: @"  %@;\n  ", assign]];
                done = YES;
              }
            break;
          }
      if (!done && val)
        {
          [self appendStatement: [NSString stringWithFormat: @"subgraph %@ { %@ }",
                                           GVQuoteID(o->name), assign]];
          done = YES;
        }
    }
  else if (val)
    {
      [self appendStatement: [NSString stringWithFormat: @"%@;", assign]];
      done = YES;
    }
  free(t);
  if (!done)
    NSBeep();
}

/* ---- graph view interactions ------------------------------------- */

- (BOOL) graphViewCanMoveNodes: (GVGraphView *)v
{
  NSString *e = [self effectiveEngine];
  return [e isEqualToString: @"neato"] || [e isEqualToString: @"fdp"]
    || [e hasPrefix: @"nop"];
}

- (NSString *) posStringFor: (NSPoint)p
{
  NSString *e = [self effectiveEngine];
  if ([e hasPrefix: @"nop"])
    return [NSString stringWithFormat: @"%.1f,%.1f!", p.x, p.y];
  return [NSString stringWithFormat: @"%.3f,%.3f!", p.x / 72.0, p.y / 72.0];
}

- (void) freezeLayout: (id)sender
{
  NSUInteger i;
  NSArray *nodes;
  if (graph == nil)
    return;
  if (![self graphViewCanMoveNodes: graphView])
    {
      [enginePopup selectItemWithTitle: @"neato"];
      [self log: @"Switched the layout engine to neato (dot ignores pos)"
          color: [NSColor blueColor]];
    }
  nodes = [[graph->nodes copy] autorelease];
  for (i = 0; i < [nodes count]; i++)
    {
      GVObject *n = [nodes objectAtIndex: i];
      [self setAttribute: @"pos"
                   value: [self posStringFor: NSMakePoint(NSMidX(n->hitRect), NSMidY(n->hitRect))]
               forObject: n];
    }
  [self note: [NSString stringWithFormat: @"Pinned %lu nodes at their current positions",
                        (unsigned long)[nodes count]]];
  [self render: nil];
}

- (void) graphView: (GVGraphView *)v moveNode: (GVObject *)node to: (NSPoint)gp
{
  [self setAttribute: @"pos" value: [self posStringFor: gp] forObject: node];
  [self render: nil];
}

- (void) graphView: (GVGraphView *)v connect: (GVObject *)tail to: (GVObject *)head
{
  [self appendStatement: [NSString stringWithFormat: @"%@ %@ %@;",
                                   GVQuoteID(tail->name),
                                   graph->directed ? @"->" : @"--",
                                   GVQuoteID(head->name)]];
  [self render: nil];
}

- (void) addNodeAt: (NSPoint)gp named: (NSString *)name
{
  NSString *stmt;
  if (name == nil)
    name = GVUniqueNodeName([textView string], @"node");
  if ([self graphViewCanMoveNodes: graphView] && gp.x != NSNotFound)
    stmt = [NSString stringWithFormat: @"%@ [pos=\"%@\"];", GVQuoteID(name),
                     [self posStringFor: gp]];
  else
    stmt = [NSString stringWithFormat: @"%@;", GVQuoteID(name)];
  [self appendStatement: stmt];
  [self render: nil];
}

- (void) addNode: (id)sender
{
  NSString *name = GVRunPrompt(@"Add Node", @"Name of the new node:",
                               GVUniqueNodeName([textView string], @"node"), NO);
  if ([name length])
    [self addNodeAt: NSMakePoint(NSNotFound, NSNotFound) named: name];
}

- (void) graphView: (GVGraphView *)v doubleClicked: (GVObject *)o at: (NSPoint)gp
{
  if (o == nil || o->kind == GVKindGraph)
    [self addNodeAt: gp named: nil];
  else
    [self goToSource: nil];
}

- (void) deleteSelection: (id)sender
{
  GVObject *o = [graphView selection];
  NSString *prog = nil, *err = nil;
  NSData *out = nil;
  int st;
  if (o == nil)
    return;
  if (o->kind == GVKindNode)
    prog = [NSString stringWithFormat: @"N[$.name==\"%@\"]{delete(root,$)}",
                     [o->name stringByReplacingOccurrencesOfString: @"\"" withString: @"\\\""]];
  else if (o->kind == GVKindEdge)
    prog = [NSString stringWithFormat:
                       @"E[$.tail.name==\"%@\" && $.head.name==\"%@\"]{delete(root,$)}",
                     [o->tailName stringByReplacingOccurrencesOfString: @"\"" withString: @"\\\""],
                     [o->headName stringByReplacingOccurrencesOfString: @"\"" withString: @"\\\""]];
  else if (o->kind == GVKindCluster || o->kind == GVKindSubgraph)
    prog = [NSString stringWithFormat:
                       @"BEG_G { graph_t s = isSubg($G, \"%@\"); if (s) delete($G, s); }",
                     o->name];
  if (prog == nil)
    return;
  st = [GVTools runTool: @"gvpr"
                   args: [NSArray arrayWithObjects: @"-c", prog, nil]
                  input: [textView string] output: &out errors: &err];
  if (st == 0 && [out length])
    {
      NSString *s = [[[NSString alloc] initWithData: out encoding: NSUTF8StringEncoding]
                      autorelease];
      [graphView setSelection: nil];
      [self replaceRange: NSMakeRange(0, [[textView string] length]) withString: s];
      [self highlightNow];
      [self log: [NSString stringWithFormat: @"Deleted %@ %@ (source reformatted by gvpr; "
                           @"use Undo to restore)", GVKindName(o->kind), [o displayName]]
          color: [NSColor blueColor]];
  keepLog = YES;
      [self render: nil];
    }
  else
    [self log: [NSString stringWithFormat: @"gvpr failed: %@", err] color: [NSColor redColor]];
}

- (void) graphViewDeleteSelection: (GVGraphView *)v
{
  [self deleteSelection: nil];
}

- (void) quickAttribute: (id)sender
{
  NSArray *pair = [sender representedObject];
  GVObject *o = [graphView selection];
  NSString *val = [pair objectAtIndex: 1];
  if ([val isEqualToString: @"?"])
    {
      NSString *cur = [o attr: [pair objectAtIndex: 0]];
      val = GVRunPrompt(@"Set Attribute",
                        [NSString stringWithFormat: @"Value of '%@' for %@:",
                                  [pair objectAtIndex: 0], [o displayName]],
                        cur ? cur : @"", NO);
      if (val == nil)
        return;
    }
  [self setAttribute: [pair objectAtIndex: 0] value: val forObject: o];
  [self render: nil];
}

- (NSMenu *) attrSubmenu: (NSString *)attr values: (NSArray *)vals
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: attr] autorelease];
  NSUInteger i;
  for (i = 0; i < [vals count]; i++)
    {
      NSMenuItem *it = [m addItemWithTitle: [vals objectAtIndex: i]
                                    action: @selector(quickAttribute:)
                             keyEquivalent: @""];
      [it setTarget: self];
      [it setRepresentedObject: [NSArray arrayWithObjects: attr, [vals objectAtIndex: i], nil]];
    }
  {
    NSMenuItem *it = [m addItemWithTitle: @"Other..." action: @selector(quickAttribute:)
                           keyEquivalent: @""];
    [it setTarget: self];
    [it setRepresentedObject: [NSArray arrayWithObjects: attr, @"?", nil]];
  }
  return m;
}

- (void) addSub: (NSMenu *)menu title: (NSString *)title attr: (NSString *)attr
         values: (NSArray *)vals
{
  NSMenuItem *it = [menu addItemWithTitle: title action: NULL keyEquivalent: @""];
  [menu setSubmenu: [self attrSubmenu: attr values: vals] forItem: it];
}

- (NSMenu *) graphView: (GVGraphView *)v menuForObject: (GVObject *)o at: (NSPoint)gp
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Graph"] autorelease];
  NSArray *colors = [NSArray arrayWithObjects: @"black", @"red", @"green", @"blue",
                       @"orange", @"purple", @"gray", @"gold", @"lightblue",
                       @"lightyellow", @"pink", @"white", nil];
  NSMenuItem *it;

  if (o && o->kind != GVKindGraph)
    {
      it = [m addItemWithTitle: [NSString stringWithFormat: @"Go to Source of %@",
                                          [o displayName]]
                        action: @selector(goToSource:) keyEquivalent: @""];
      [it setTarget: self];
      it = [m addItemWithTitle: @"Edit Label..." action: @selector(quickAttribute:)
                 keyEquivalent: @""];
      [it setTarget: self];
      [it setRepresentedObject: [NSArray arrayWithObjects: @"label", @"?", nil]];
      if (o->kind == GVKindNode)
        {
          [self addSub: m title: @"Shape" attr: @"shape" values: GVNodeShapes()];
          [self addSub: m title: @"Style" attr: @"style" values: GVNodeStyles()];
          [self addSub: m title: @"Fill Color" attr: @"fillcolor" values: colors];
        }
      else if (o->kind == GVKindEdge)
        {
          [self addSub: m title: @"Style" attr: @"style" values: GVEdgeStyles()];
          [self addSub: m title: @"Arrowhead" attr: @"arrowhead" values: GVArrowShapes()];
          [self addSub: m title: @"Direction" attr: @"dir"
                values: GVValuesForAttribute(@"dir")];
        }
      else
        {
          [self addSub: m title: @"Style" attr: @"style" values: GVClusterStyles()];
          [self addSub: m title: @"Fill Color" attr: @"fillcolor" values: colors];
        }
      [self addSub: m title: @"Color" attr: @"color" values: colors];
      [self addSub: m title: @"Pen Width" attr: @"penwidth"
            values: [NSArray arrayWithObjects: @"0.5", @"1", @"2", @"3", @"5", nil]];
      it = [m addItemWithTitle: @"Delete" action: @selector(deleteSelection:)
                 keyEquivalent: @""];
      [it setTarget: self];
      [m addItem: [NSMenuItem separatorItem]];
    }
  else
    {
      it = [m addItemWithTitle: @"Add Node Here" action: @selector(contextAddNode:)
                 keyEquivalent: @""];
      [it setTarget: self];
      [it setRepresentedObject: [NSValue valueWithPoint: gp]];
      [self addSub: m title: @"Rank Direction" attr: @"rankdir"
            values: GVValuesForAttribute(@"rankdir")];
      [self addSub: m title: @"Splines" attr: @"splines"
            values: GVValuesForAttribute(@"splines")];
      [self addSub: m title: @"Background" attr: @"bgcolor" values: colors];
    }
  it = [m addItemWithTitle: @"Zoom to Fit" action: @selector(zoomToFit:) keyEquivalent: @""];
  [it setTarget: self];
  it = [m addItemWithTitle: @"Render" action: @selector(render:) keyEquivalent: @""];
  [it setTarget: self];
  return m;
}

- (void) contextAddNode: (id)sender
{
  [graphView setSelection: nil];
  [self addNodeAt: [[sender representedObject] pointValue] named: nil];
}

/* ---- export ------------------------------------------------------ */

- (void) exportFormatChanged: (id)sender
{
  NSSavePanel *sp = (NSSavePanel *)[sender window];
  NSString *f = [[sender titleOfSelectedItem]
                  stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
  if ([sp respondsToSelector: @selector(setRequiredFileType:)])
    [sp setRequiredFileType: f];
  if ([sp respondsToSelector: @selector(nameFieldStringValue)]
      && [sp respondsToSelector: @selector(setNameFieldStringValue:)])
    {
      NSString *n = [sp nameFieldStringValue];
      if ([n length])
        [sp setNameFieldStringValue:
              [[n stringByDeletingPathExtension] stringByAppendingPathExtension: f]];
    }
}

- (void) exportGraph: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSView *acc = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 320, 34)] autorelease];
  NSPopUpButton *pop = [[[NSPopUpButton alloc] initWithFrame:
                           NSMakeRect(70, 4, 150, 24)] autorelease];
  NSArray *fmts = [GVTools outputFormats];
  NSString *last = [[NSUserDefaults standardUserDefaults] stringForKey: @"ExportFormat"];
  NSString *base;
  NSString *fmt;

  makeLabel(acc, @"Format:", NSMakeRect(10, 8, 58, 18));
  [pop addItemsWithTitles: fmts];
  if (last && [fmts containsObject: last])
    [pop selectItemWithTitle: last];
  else if ([fmts containsObject: @"png"])
    [pop selectItemWithTitle: @"png"];
  [pop setTarget: self];
  [pop setAction: @selector(exportFormatChanged:)];
  [acc addSubview: pop];
  [sp setAccessoryView: acc];
  [sp setTitle: @"Export Graph"];
  fmt = [pop titleOfSelectedItem];
  [sp setRequiredFileType: fmt];
  base = [self fileName] ? [[[self fileName] lastPathComponent] stringByDeletingPathExtension]
                         : [self displayName];
  if ([sp runModalForDirectory: [self documentDirectory]
                          file: [base stringByAppendingPathExtension: fmt]] != NSOKButton)
    return;
  fmt = [pop titleOfSelectedItem];
  [[NSUserDefaults standardUserDefaults] setObject: fmt forKey: @"ExportFormat"];
  ASSIGN(exportPath, [sp filename]);
  ASSIGN(exportFormat, fmt);
  [exportJob cancel];
  [exportJob release];
  exportJob = [[GVRenderJob alloc] initWithSource: [textView string]
                                           engine: [self engine]
                                          formats: [NSArray arrayWithObject: fmt]
                                        extraArgs: [self extraArgs]
                                        directory: [self documentDirectory]
                                           target: self
                                           action: @selector(exportDone:)];
  [statusField setStringValue: [NSString stringWithFormat: @"Exporting %@...", fmt]];
  [exportJob start];
}

- (void) exportDone: (GVRenderJob *)j
{
  NSData *d = [j outputForFormat: exportFormat];
  if (j->status == 0 && d && [d writeToFile: exportPath atomically: YES])
    {
      [self log: [NSString stringWithFormat: @"Exported %@ (%lu bytes)", exportPath,
                           (unsigned long)[d length]] color: [NSColor blueColor]];
  keepLog = YES;
      [statusField setStringValue: [NSString stringWithFormat: @"Exported %@",
                                             [exportPath lastPathComponent]]];
    }
  else
    {
      [self log: [NSString stringWithFormat: @"Export failed: %@",
                           [self cleanMessages: j->errors]] color: [NSColor redColor]];
      NSRunAlertPanel(@"Export Failed", @"%@", @"OK", nil, nil,
                      [self cleanMessages: j->errors]);
    }
  DESTROY(exportJob);
}

- (NSData *) renderSync: (NSString *)fmt
{
  NSString *err = nil;
  NSData *out = nil;
  NSMutableArray *args = [NSMutableArray arrayWithObjects:
                            [@"-K" stringByAppendingString: [self engine]],
                          [@"-T" stringByAppendingString: fmt], nil];
  [args addObjectsFromArray: [self extraArgs]];
  if ([GVTools runTool: @"dot" args: args input: [textView string]
                output: &out errors: &err] != 0)
    {
      [self log: [self cleanMessages: err] color: [NSColor redColor]];
      return nil;
    }
  return out;
}

- (void) copyImage: (id)sender
{
  NSData *png = [self renderSync: @"png"];
  NSImage *img = png ? [[[NSImage alloc] initWithData: png] autorelease] : nil;
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  if (img == nil)
    {
      NSBeep();
      return;
    }
  [pb declareTypes: [NSArray arrayWithObjects: NSTIFFPboardType, @"image/png", nil]
             owner: nil];
  [pb setData: [img TIFFRepresentation] forType: NSTIFFPboardType];
  [pb setData: png forType: @"image/png"];
  [statusField setStringValue: @"Image copied to the pasteboard"];
}

- (void) copySVG: (id)sender
{
  NSData *svg = [self renderSync: @"svg"];
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  NSString *s;
  if (svg == nil)
    {
      NSBeep();
      return;
    }
  s = [[[NSString alloc] initWithData: svg encoding: NSUTF8StringEncoding] autorelease];
  [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
  [pb setString: s forType: NSStringPboardType];
  [statusField setStringValue: @"SVG copied to the pasteboard"];
}

- (void) printDocument: (id)sender
{
  NSPrintOperation *op = [NSPrintOperation printOperationWithView: graphView];
  [op runOperation];
}

/* ---- tools ------------------------------------------------------- */

- (void) openNewDocumentWithText: (NSString *)s
{
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  GVDocument *d = [dc openUntitledDocumentOfType: [dc defaultType] display: NO];
  [d setSourceText: s];
  [d makeWindowControllers];
  [d showWindows];
}

- (void) runFilter: (id)sender
{
  NSString *tool = [sender representedObject];
  NSMutableArray *args = [NSMutableArray array];
  NSString *err = nil;
  NSData *out = nil;
  NSString *res;
  int st;
  BOOL newDoc = NO, report = NO;

  if (tool == nil)
    return;
  if ([tool isEqualToString: @"unflatten"])
    {
      NSString *a = GVRunPrompt(@"unflatten",
        @"Options: -l N (stagger leaves over N ranks), -f (fan-out), -c N (chains):",
        @"-f -l 3 -c 4", NO);
      if (a == nil) return;
      [args addObjectsFromArray: [GVTools splitArguments: a]];
    }
  else if ([tool isEqualToString: @"ccomps"])
    {
      [args addObject: @"-x"];
      newDoc = YES;
    }
  else if ([tool isEqualToString: @"sccmap"] || [tool isEqualToString: @"bcomps"])
    newDoc = YES;
  else if ([tool isEqualToString: @"gvpack"])
    {
      [args addObject: @"-u"];
      newDoc = YES;
    }
  else if ([tool isEqualToString: @"gc"])
    {
      [args addObjectsFromArray: [NSArray arrayWithObjects: @"-a", nil]];
      report = YES;
    }
  else if ([tool isEqualToString: @"nop"])
    [args addObject: @"-p"];
  else if ([tool isEqualToString: @"canon"])
    {
      tool = @"dot";
      [args addObject: @"-Tcanon"];
    }

  st = [GVTools runTool: tool args: args input: [textView string] output: &out errors: &err];
  res = out ? [[[NSString alloc] initWithData: out encoding: NSUTF8StringEncoding] autorelease]
            : @"";
  if ([err length])
    [self log: [NSString stringWithFormat: @"%@: %@", tool, [self cleanMessages: err]]
        color: st == 0 ? [NSColor darkGrayColor] : [NSColor redColor]];
  if (report)
    {
      [self log: [NSString stringWithFormat: @"Statistics (gc -a):\n%@", res]
          color: [NSColor blackColor]];
      return;
    }
  /* acyclic returns 1 when the input had cycles but still writes output */
  if ([res length] == 0 || (st != 0 && !([tool isEqualToString: @"acyclic"] && st == 1)))
    {
      [self log: [NSString stringWithFormat: @"%@ failed (status %d)", tool, st]
          color: [NSColor redColor]];
      NSBeep();
      return;
    }
  if (newDoc)
    [self openNewDocumentWithText: res];
  else
    {
      [self replaceRange: NSMakeRange(0, [[textView string] length]) withString: res];
      [self highlightNow];
      [self log: [NSString stringWithFormat: @"Applied %@ (Undo restores the original)", tool]
          color: [NSColor blueColor]];
  keepLog = YES;
    }
}

- (void) runGvpr: (id)sender
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSString *def = [ud stringForKey: @"LastGvprProgram"];
  NSString *prog, *err = nil;
  NSData *out = nil;
  int st;
  if (def == nil)
    def = @"// gvpr program, run with -c (output = modified input graph)\n"
          @"// Example: colour nodes by out-degree\n"
          @"N [outdegree($) > 1] { color = \"red\"; style = \"filled\"; fillcolor = \"mistyrose\"; }\n"
          @"E [$.head.name == $.tail.name] { style = \"dashed\"; }\n";
  prog = GVRunPrompt(@"gvpr", @"gvpr program (applied with -c; Undo restores the source):",
                     def, YES);
  if (prog == nil)
    return;
  [ud setObject: prog forKey: @"LastGvprProgram"];
  st = [GVTools runTool: @"gvpr" args: [NSArray arrayWithObjects: @"-c", prog, nil]
                  input: [textView string] output: &out errors: &err];
  if ([err length])
    [self log: [NSString stringWithFormat: @"gvpr: %@", [self cleanMessages: err]]
        color: st ? [NSColor redColor] : [NSColor darkGrayColor]];
  if (st == 0 && [out length])
    {
      NSString *s = [[[NSString alloc] initWithData: out encoding: NSUTF8StringEncoding]
                      autorelease];
      [self replaceRange: NSMakeRange(0, [[textView string] length]) withString: s];
      [self highlightNow];
      [self log: @"gvpr program applied" color: [NSColor blueColor]];
  keepLog = YES;
    }
  else if (st != 0)
    NSBeep();
}

- (void) reindentSource: (id)sender
{
  NSString *s = GVReindent([textView string], 2);
  NSRange sel = [textView selectedRange];
  if (![s isEqualToString: [textView string]])
    {
      [self replaceRange: NSMakeRange(0, [[textView string] length]) withString: s];
      [self highlightNow];
      if (sel.location <= [s length])
        [textView setSelectedRange: NSMakeRange(sel.location, 0)];
    }
}

/* ---- colour insertion -------------------------------------------- */

- (void) insertColor: (id)sender
{
  NSColorPanel *cp = [NSColorPanel sharedColorPanel];
  colorInsertActive = NO;
  [cp setTarget: self];
  [cp setAction: @selector(colorPanelChanged:)];
  [cp setContinuous: YES];
  [cp orderFront: nil];
}

- (void) colorPanelChanged: (id)sender
{
  NSColor *c = [[[NSColorPanel sharedColorPanel] color]
                 colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  NSString *hex;
  NSRange sel;
  if (c == nil || textView == nil)
    return;
  if ([c alphaComponent] < 1.0)
    hex = [NSString stringWithFormat: @"\"#%02x%02x%02x%02x\"",
                    (int)([c redComponent] * 255 + 0.5), (int)([c greenComponent] * 255 + 0.5),
                    (int)([c blueComponent] * 255 + 0.5), (int)([c alphaComponent] * 255 + 0.5)];
  else
    hex = [NSString stringWithFormat: @"\"#%02x%02x%02x\"",
                    (int)([c redComponent] * 255 + 0.5), (int)([c greenComponent] * 255 + 0.5),
                    (int)([c blueComponent] * 255 + 0.5)];
  sel = colorInsertActive ? colorRange : [textView selectedRange];
  if (NSMaxRange(sel) > [[textView string] length])
    sel = [textView selectedRange];
  [self replaceRange: sel withString: hex];
  colorRange = NSMakeRange(sel.location, [hex length]);
  [textView setSelectedRange: colorRange];
  colorInsertActive = YES;
}

- (void) changeColor: (id)sender
{
  [self colorPanelChanged: sender];
}

/* ---- editor font ------------------------------------------------- */

- (void) applyEditorFont
{
  [[NSUserDefaults standardUserDefaults] setFloat: editorFontSize forKey: @"EditorFontSize"];
  [textView setFont: [NSFont userFixedPitchFontOfSize: editorFontSize]];
  [self highlightNow];
}

- (void) biggerFont: (id)sender
{
  editorFontSize += 1;
  [self applyEditorFont];
}

- (void) smallerFont: (id)sender
{
  if (editorFontSize > 7)
    editorFontSize -= 1;
  [self applyEditorFont];
}
@end
