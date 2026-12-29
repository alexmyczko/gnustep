#import "GPDocument.h"
#import "GPModel.h"
#import "GPEngine.h"
#import "GPPlotView.h"

#define ROW 28

/* ------------------------------------------------------------------ */
/* layout helpers: label + control on a flipped page                  */

static NSTextField *LF(NSView *v, GPBinder *b, NSString *label, NSString *key,
                       float x, float y, float lw, float fw)
{
  NSTextField *f;
  if (label)
    GPLabel(v, label, NSMakeRect(x, y + 3, lw - 4, 18));
  f = GPField(v, @"", NSMakeRect(x + lw, y, fw, 22));
  if (b && key)
    [b bind: f key: key];
  return f;
}

static NSButton *SW(NSView *v, GPBinder *b, NSString *title, NSString *key,
                    float x, float y, float w)
{
  NSButton *s = GPSwitch(v, title, NSMakeRect(x, y + 1, w, 20), nil, NULL);
  if (b && key)
    [b bind: s key: key];
  return s;
}

static NSPopUpButton *PU(NSView *v, GPBinder *b, NSString *label, NSArray *items,
                         NSString *key, float x, float y, float lw, float pw)
{
  NSPopUpButton *p;
  if (label)
    GPLabel(v, label, NSMakeRect(x, y + 3, lw - 4, 18));
  p = GPPopup(v, items, NSMakeRect(x + lw, y, pw, 22), nil, NULL);
  if (b && key)
    [b bind: p key: key];
  return p;
}

static NSColorWell *CW(NSView *v, GPBinder *b, NSString *title, NSString *onKey,
                       NSString *key, float x, float y, float sw)
{
  NSColorWell *w;
  SW(v, b, title, onKey, x, y, sw);
  w = GPColorWell(v, NSMakeRect(x + sw, y, 40, 22), nil, NULL);
  if (b && key)
    [b bind: w key: key];
  return w;
}

static NSTextView *TA(NSView *v, GPBinder *b, NSString *key, NSRect r)
{
  NSTextView *t = GPTextArea(v, r, YES, YES);
  [[t enclosingScrollView] setAutoresizingMask: NSViewWidthSizable];
  if (b && key)
    [b bind: t key: key];
  return t;
}

static NSString *defaultExtension(NSString *term)
{
  static NSDictionary *d = nil;
  if (d == nil)
    d = [[NSDictionary alloc] initWithObjectsAndKeys:
      @"png", @"png", @"png", @"pngcairo", @"pdf", @"pdfcairo", @"pdf", @"pdf",
      @"svg", @"svg", @"eps", @"epscairo", @"ps", @"postscript",
      @"jpg", @"jpeg", @"gif", @"gif", @"webp", @"webp",
      @"tex", @"tikz", @"tex", @"epslatex", @"tex", @"cairolatex",
      @"tex", @"pslatex", @"tex", @"pstex", @"tex", @"pstricks",
      @"tex", @"texdraw", @"tex", @"pict2e", @"tex", @"context",
      @"tex", @"lua", @"txt", @"dumb", @"txt", @"block", @"html", @"canvas",
      @"emf", @"emf", @"cgm", @"cgm", @"fig", @"fig", @"dxf", @"dxf",
      @"pbm", @"pbm", @"six", @"sixelgd", @"hpgl", @"hpgl", @"pcl", @"pcl5",
      nil];
  return [d objectForKey: term] ? [d objectForKey: term] : @"out";
}

static NSString *defaultSize(NSString *term)
{
  if ([term hasPrefix: @"png"] || [term isEqual: @"jpeg"] || [term isEqual: @"gif"]
      || [term isEqual: @"webp"] || [term isEqual: @"svg"] || [term isEqual: @"canvas"]
      || [term hasPrefix: @"sixel"] || [term isEqual: @"emf"])
    return @"800,600";
  if ([term isEqual: @"dumb"] || [term isEqual: @"block"])
    return @"100,35";
  if ([term hasSuffix: @"latex"] || [term isEqual: @"tikz"] || [term isEqual: @"context"]
      || [term isEqual: @"lua"])
    return @"5in,3in";
  if ([term isEqual: @"pdfcairo"] || [term isEqual: @"epscairo"]
      || [term isEqual: @"postscript"] || [term isEqual: @"pdf"])
    return @"5in,3.5in";
  return @"";
}

/* ------------------------------------------------------------------ */

@interface GPDocument (Private)
- (void) buildWindow;
- (void) buildPlotTab;
- (void) buildAxesTab;
- (void) buildStyleTab;
- (void) build3DTab;
- (void) buildObjectsTab;
- (void) buildDataTab;
- (void) buildFitTab;
- (void) buildScriptTab;
- (void) loadPanel;
- (NSMutableDictionary *) panel;
- (NSMutableArray *) elements;
- (NSMutableArray *) objects;
- (NSMutableArray *) blocks;
- (void) markDirty;
- (void) scheduleReplot;
- (void) updateTitle;
- (void) appendConsole: (NSString *)s color: (NSColor *)c;
- (void) runConsoleCommand: (NSString *)cmd;
- (void) selectElement: (NSInteger)i;
- (void) selectObject: (NSInteger)i;
- (void) selectBlock: (NSInteger)i;
- (void) updateElementControls;
- (void) updateObjectLabels;
- (void) refreshPanelPopup;
- (void) addBlock: (id)sender;
@end

@implementation GPDocument

- (id) initWithPath: (NSString *)p
{
  if ((self = [super init]) != nil)
    {
      doc = [GPNewDocument() retain];
      history = [NSMutableArray new];
      dataOnlyControls = [NSMutableArray new];
      engine = [[GPEngine alloc] initWithDelegate: self];
      [self applyPreferences];
      [self buildWindow];
      if (p && ![self loadFile: p])
        {
          [self release];
          return nil;
        }
      [self loadPanel];
      [self updateTitle];
      [window makeKeyAndOrderFront: nil];
      [self performSelector: @selector(replot:) withObject: nil afterDelay: 0.2];
#ifdef GP_SELFTEST
      if ([[NSUserDefaults standardUserDefaults] boolForKey: @"GPSelfTest"])
        [self performSelector: @selector(selfTest:) withObject: nil afterDelay: 3];
#endif
    }
  return self;
}

- (void) dealloc
{
  [NSObject cancelPreviousPerformRequestsWithTarget: self];
  [replotTimer invalidate];
  [engine stop];
  [engine release];
  [doc release];
  [path release];
  [sourcePath release];
  [zoom release];
  [history release];
  [dataOnlyControls release];
  [plotBinder release]; [axisBinder release]; [styleBinder release];
  [threeDBinder release]; [elementBinder release]; [objectBinder release];
  [blockBinder release]; [fitBinder release]; [scriptBinder release];
  [mpBinder release];
  [mpPanel release];
  [exportPanel release];
  [scriptPanel release];
  [window setDelegate: nil];
  [window release];
  [super dealloc];
}

- (NSWindow *) window { return window; }
- (NSString *) path { return path; }
- (NSString *) sourcePath { return sourcePath; }
- (BOOL) isDirty { return dirty; }

- (void) applyPreferences
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  [engine setPreviewTerminal: [ud stringForKey: @"PreviewTerminal"]
                        font: [ud stringForKey: @"PreviewFont"]
                              ? [ud stringForKey: @"PreviewFont"] : @"Sans,10"];
}

/* ------------------------------------------------------------------ */
/* model access                                                       */

- (NSMutableDictionary *) panel
{
  NSMutableArray *panels = [doc objectForKey: @"panels"];
  NSUInteger i = [[doc objectForKey: @"panel.index"] intValue];
  if ([panels count] == 0)
    [panels addObject: GPNewPanel()];
  if (i >= [panels count])
    i = 0;
  return [panels objectAtIndex: i];
}

- (NSMutableArray *) elements { return [[self panel] objectForKey: @"elements"]; }
- (NSMutableArray *) objects { return [[self panel] objectForKey: @"objects"]; }
- (NSMutableArray *) blocks { return [doc objectForKey: @"datablocks"]; }

- (void) markDirty
{
  dirty = YES;
  [window setDocumentEdited: YES];
}

- (void) updateTitle
{
  if (path)
    [window setTitle: [path lastPathComponent]];
  else if (sourcePath)
    [window setTitle: [NSString stringWithFormat: @"%@ (unsaved)", [sourcePath lastPathComponent]]];
  else
    [window setTitle: @"Untitled"];
  if (path)
    [window setRepresentedFilename: path];
}

/* ------------------------------------------------------------------ */
/* window                                                             */

- (GPFlippedView *) addTab: (NSString *)title height: (float)h
{
  NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier: title];
  GPFlippedView *content;
  NSScrollView *sv = GPScrollingPage([tabs contentRect], h, &content);
  [item setLabel: title];
  [item setView: sv];
  [tabs addTabViewItem: item];
  [item release];
  return content;
}

- (void) buildWindow
{
  NSRect frame = NSMakeRect(60, 60, 1200, 800);
  NSView *cv;
  GPFlippedView *bar;
  NSSplitView *hsplit, *vsplit;
  NSView *left, *right, *bottom;
  float W = frame.size.width, H = frame.size.height;
  NSButton *b;

  window = [[NSWindow alloc] initWithContentRect: frame
             styleMask: NSTitledWindowMask | NSClosableWindowMask
                        | NSMiniaturizableWindowMask | NSResizableWindowMask
             backing: NSBackingStoreBuffered defer: NO];
  [window setReleasedWhenClosed: NO];
  [window setDelegate: self];
  [window setMinSize: NSMakeSize(800, 560)];
  /* Tiling WMs may force the window below minSize; lay out inside a
     container clamped to the minimum so autoresizing stays sane. */
  rootView = [[[NSView alloc] initWithFrame: [[window contentView] bounds]] autorelease];
  [rootView setAutoresizingMask: NSViewNotSizable];
  [rootView setAutoresizesSubviews: YES];
  [[window contentView] addSubview: rootView];
  cv = rootView;
  W = [rootView bounds].size.width;
  H = [rootView bounds].size.height;

  /* ---- toolbar ---- */
  bar = [[[GPFlippedView alloc] initWithFrame: NSMakeRect(0, H - 38, W, 38)] autorelease];
  [bar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [cv addSubview: bar];
  b = GPButton(bar, @"Plot", NSMakeRect(8, 6, 70, 26), self, @selector(replot:));
  [b setKeyEquivalent: @"r"];
  [b setKeyEquivalentModifierMask: NSControlKeyMask];
  autoSwitch = GPSwitch(bar, @"Auto", NSMakeRect(84, 9, 60, 20), self, @selector(toggleAuto:));
  [autoSwitch setState: [[NSUserDefaults standardUserDefaults] objectForKey: @"AutoReplot"]
     ? ([[NSUserDefaults standardUserDefaults] boolForKey: @"AutoReplot"] ? NSOnState : NSOffState)
     : NSOnState];
  GPLabel(bar, @"Panel:", NSMakeRect(156, 11, 44, 18));
  panelPopup = GPPopup(bar, [NSArray array], NSMakeRect(200, 7, 150, 24),
                       self, @selector(choosePanel:));
  GPButton(bar, @"+", NSMakeRect(354, 6, 28, 26), self, @selector(addPanel:));
  GPButton(bar, @"-", NSMakeRect(384, 6, 28, 26), self, @selector(removePanel:));
  GPButton(bar, @"Rename", NSMakeRect(414, 6, 66, 26), self, @selector(renamePanel:));
  mpSwitch = GPSwitch(bar, @"Multiplot", NSMakeRect(492, 9, 84, 20), self, @selector(toggleMultiplot:));
  GPButton(bar, @"Layout...", NSMakeRect(580, 6, 76, 26), self, @selector(showMultiplotPanel:));
  GPButton(bar, @"Unzoom", NSMakeRect(668, 6, 70, 26), self, @selector(unzoom:));
  GPButton(bar, @"Keep Zoom", NSMakeRect(740, 6, 84, 26), self, @selector(keepZoom:));
  GPButton(bar, @"Export...", NSMakeRect(836, 6, 76, 26), self, @selector(exportPlot:));
  GPButton(bar, @"Script...", NSMakeRect(914, 6, 70, 26), self, @selector(showGeneratedScript:));

  /* ---- splits ---- */
  hsplit = [[[NSSplitView alloc] initWithFrame: NSMakeRect(0, 0, W, H - 38)] autorelease];
  [hsplit setVertical: NO];
  [hsplit setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [cv addSubview: hsplit];

  vsplit = [[[NSSplitView alloc] initWithFrame: NSMakeRect(0, 0, W, H - 38 - 180)] autorelease];
  [vsplit setVertical: YES];
  [vsplit setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

  left = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 510, H - 38 - 180)] autorelease];
  [left setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  tabs = [[[NSTabView alloc] initWithFrame: [left bounds]] autorelease];
  [tabs setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [tabs setFont: [NSFont systemFontOfSize: 11]];
  [left addSubview: tabs];

  right = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, W - 520, H - 38 - 180)] autorelease];
  [right setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  plotView = [[[GPPlotView alloc] initWithFrame:
                 NSMakeRect(0, 22, W - 520, H - 38 - 180 - 22)] autorelease];
  [plotView setDelegate: self];
  [right addSubview: plotView];
  readout = GPLabel(right, @"", NSMakeRect(4, 2, 420, 18));
  [readout setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [readout setAutoresizingMask: NSViewMaxXMargin | NSViewMaxYMargin];
  statusField = GPLabel(right, @"", NSMakeRect(W - 520 - 260, 2, 254, 18));
  [statusField setAlignment: NSRightTextAlignment];
  [statusField setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];

  [vsplit addSubview: left];
  [vsplit addSubview: right];

  /* console */
  bottom = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, W, 180)] autorelease];
  [bottom setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  console = GPTextArea(bottom, NSMakeRect(0, 30, W, 150), NO, YES);
  GPLabel(bottom, @"gnuplot>", NSMakeRect(4, 6, 60, 18));
  commandField = GPField(bottom, @"", NSMakeRect(66, 3, W - 66 - 150, 24));
  [commandField setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [commandField setTarget: self];
  [commandField setAction: @selector(consoleEnter:)];
  [commandField setDelegate: (id)self];
  [commandField setFont: [NSFont userFixedPitchFontOfSize: 11]];
  b = GPButton(bottom, @"Run", NSMakeRect(W - 144, 2, 66, 26), self, @selector(consoleEnter:));
  [b setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
  b = GPButton(bottom, @"Clear", NSMakeRect(W - 74, 2, 66, 26), self, @selector(clearConsole:));
  [b setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];

  [hsplit addSubview: vsplit];
  [hsplit addSubview: bottom];
  [hsplit adjustSubviews];
  [vsplit adjustSubviews];
  [left setFrameSize: NSMakeSize(510, [left frame].size.height)];
  [vsplit adjustSubviews];

  /* ---- tabs ---- */
  plotBinder = [[GPBinder alloc] initWithDelegate: self];
  axisBinder = [[GPBinder alloc] initWithDelegate: self];
  styleBinder = [[GPBinder alloc] initWithDelegate: self];
  threeDBinder = [[GPBinder alloc] initWithDelegate: self];
  elementBinder = [[GPBinder alloc] initWithDelegate: self];
  objectBinder = [[GPBinder alloc] initWithDelegate: self];
  blockBinder = [[GPBinder alloc] initWithDelegate: self];
  fitBinder = [[GPBinder alloc] initWithDelegate: self];
  scriptBinder = [[GPBinder alloc] initWithDelegate: self];
  mpBinder = [[GPBinder alloc] initWithDelegate: self];

  [self buildPlotTab];
  [self buildAxesTab];
  [self buildStyleTab];
  [self build3DTab];
  [self buildObjectsTab];
  [self buildDataTab];
  [self buildFitTab];
  [self buildScriptTab];

  [fitBinder setDictionary: doc prefix: @""];
  [scriptBinder setDictionary: doc prefix: @""];
  [self appendConsole: @"GnuPlotter - type gnuplot commands below; they run in this "
                       @"document's gnuplot session.\n" color: [NSColor darkGrayColor]];
}

/* ---------------- Plot tab ---------------- */

- (void) buildPlotTab
{
  GPFlippedView *v = [self addTab: @"Plot" height: 720];
  NSMutableArray *styles = [NSMutableArray arrayWithArray: GPPlotStyles2D()];
  NSEnumerator *e = [GPPlotStyles3D() objectEnumerator];
  NSString *s;
  NSBox *box;
  float y;
  NSButton *b;

  while ((s = [e nextObject]) != nil)
    if (![styles containsObject: s])
      [styles addObject: s];

  PU(v, plotBinder, @"Command:", [NSArray arrayWithObjects: @"plot (2D)", @"splot", nil],
     @"kind", 8, 8, 80, 110);
  LF(v, plotBinder, @"Ranges:", @"plot.ranges", 210, 8, 60, 190);

  elementTable = GPTable(v, NSMakeRect(8, 38, 450, 120),
                         [NSArray arrayWithObjects: @"on", @"On", @"30",
                                  @"what", @"Plot elements", @"400", nil], self);
  y = 162;
  GPButton(v, @"+ Function", NSMakeRect(8, y, 84, 24), self, @selector(addFunction:));
  GPButton(v, @"+ File...", NSMakeRect(94, y, 70, 24), self, @selector(addDataFile:));
  GPButton(v, @"+ Block", NSMakeRect(166, y, 64, 24), self, @selector(addBlockElement:));
  GPButton(v, @"Copy", NSMakeRect(232, y, 48, 24), self, @selector(duplicateElement:));
  GPButton(v, @"Del", NSMakeRect(282, y, 40, 24), self, @selector(removeElement:));
  GPButton(v, @"Up", NSMakeRect(324, y, 40, 24), self, @selector(moveElementUp:));
  GPButton(v, @"Dn", NSMakeRect(366, y, 40, 24), self, @selector(moveElementDown:));
  GPButton(v, @"Stats", NSMakeRect(408, y, 50, 24), self, @selector(elementStats:));

  box = GPBox(v, @"Element", NSMakeRect(4, 192, 458, 520));
  v = (GPFlippedView *)[[[GPFlippedView alloc] initWithFrame:
                          [[box contentView] bounds]] autorelease];
  [box setContentView: v];
  y = 4;
  SW(v, elementBinder, @"Enabled", @"on", 4, y, 80);
  exprLabel = GPLabel(v, @"Function:", NSMakeRect(4, y + 29, 70, 18));
  LF(v, elementBinder, nil, @"expr", 4, y + 26, 70, 290);
  b = GPButton(v, @"Browse", NSMakeRect(368, y + 25, 68, 24), self, @selector(browseElementFile:));
  [dataOnlyControls addObject: b];
  y += 56;
  LF(v, elementBinder, @"Iterate:", @"iter", 4, y, 70, 140);
  LF(v, elementBinder, @"Range:", @"range", 222, y, 54, 160);
  y += ROW;
  [dataOnlyControls addObject: LF(v, elementBinder, @"Index:", @"index", 4, y, 70, 60)];
  [dataOnlyControls addObject: LF(v, elementBinder, @"Every:", @"every", 142, y, 46, 80)];
  [dataOnlyControls addObject: LF(v, elementBinder, @"Skip:", @"skip", 276, y, 40, 50)];
  y += ROW;
  [dataOnlyControls addObject: LF(v, elementBinder, @"Using:", @"using", 4, y, 70, 140)];
  [dataOnlyControls addObject: PU(v, elementBinder, @"Smooth:", GPSmoothOptions(),
                                  @"smooth", 222, y, 60, 150)];
  y += ROW;
  [dataOnlyControls addObject: PU(v, elementBinder, @"Matrix:",
     [NSArray arrayWithObjects: @"(no)", @"matrix", @"nonuniform matrix", @"sparse matrix", nil],
     @"matrix", 4, y, 70, 140)];
  [dataOnlyControls addObject: LF(v, elementBinder, @"Binary:", @"binary", 222, y, 60, 150)];
  y += ROW;
  [dataOnlyControls addObject: LF(v, elementBinder, @"Data opts:", @"dataextra", 4, y, 70, 362)];
  y += ROW + 6;
  PU(v, elementBinder, @"Title:", [NSArray arrayWithObjects: @"auto", @"custom",
     @"notitle", @"columnheader", nil], @"title.mode", 4, y, 70, 110);
  LF(v, elementBinder, nil, @"title", 190, y, 0, 246);
  y += ROW;
  PU(v, elementBinder, @"Axes:", [NSArray arrayWithObjects: @"(default)", @"x1y1",
     @"x1y2", @"x2y1", @"x2y2", nil], @"axes", 4, y, 70, 100);
  y += ROW + 6;
  PU(v, elementBinder, @"With:", styles, @"style", 4, y, 70, 130);
  LF(v, elementBinder, @"Options:", @"styleopts", 214, y, 60, 162);
  y += ROW;
  PU(v, elementBinder, @"Colour:", [NSArray arrayWithObjects: @"(default)", @"rgb",
     @"palette", @"variable", @"rgb variable", @"linetype", nil], @"lc.mode", 4, y, 70, 110);
  [elementBinder bind: GPColorWell(v, NSMakeRect(190, y, 44, 22), nil, NULL) key: @"lc"];
  LF(v, elementBinder, @"lt:", @"lt", 244, y, 22, 40);
  LF(v, elementBinder, @"ls:", @"ls", 316, y, 22, 40);
  y += ROW;
  LF(v, elementBinder, @"Width:", @"lw", 4, y, 70, 44);
  LF(v, elementBinder, @"Dash:", @"dt", 126, y, 40, 60);
  LF(v, elementBinder, @"Point:", @"pt", 234, y, 42, 36);
  LF(v, elementBinder, @"Size:", @"ps", 320, y, 36, 36);
  y += ROW;
  LF(v, elementBinder, @"Pt int.:", @"pi", 4, y, 70, 44);
  y += ROW;
  PU(v, elementBinder, @"Fill:", [NSArray arrayWithObjects: @"(default)", @"empty",
     @"solid", @"transparent solid", @"pattern", @"transparent pattern", nil],
     @"fill", 4, y, 70, 130);
  LF(v, elementBinder, @"Dens.:", @"fill.density", 210, y, 44, 40);
  PU(v, elementBinder, nil, [NSArray arrayWithObjects: @"(border)", @"border",
     @"noborder", nil], @"fill.border", 300, y, 0, 100);
  y += ROW;
  LF(v, elementBinder, @"Extra:", @"extra", 4, y, 70, 362);
  y += ROW;
  GPSmallLabel(v, @"Extra options are appended verbatim, e.g. 'lc rgb \"red\" pointinterval 5'.",
               NSMakeRect(4, y, 430, 14));
}

/* ---------------- Axes tab ---------------- */

- (void) buildAxesTab
{
  GPFlippedView *v = [self addTab: @"Axes" height: 560];
  NSMutableArray *names = [NSMutableArray array];
  float y = 8;
  int i;
  for (i = 0; i < GPAxisCount; i++)
    [names addObject: GPAxisNames[i]];
  GPLabel(v, @"Axis:", NSMakeRect(8, y + 3, 40, 18));
  axisPopup = GPPopup(v, names, NSMakeRect(52, y, 80, 22), self, @selector(chooseAxis:));
  GPSmallLabel(v, @"(r, t, u, v only use the range settings)", NSMakeRect(142, y + 5, 300, 14));
  y += 36;
  GPBox(v, @"Range", NSMakeRect(4, y - 14, 458, 92));
  LF(v, axisBinder, @"Min:", @"min", 12, y + 6, 36, 120);
  LF(v, axisBinder, @"Max:", @"max", 180, y + 6, 36, 120);
  y += 34;
  SW(v, axisBinder, @"Reverse", @"reverse", 12, y, 80);
  SW(v, axisBinder, @"No extend", @"noextend", 100, y, 90);
  SW(v, axisBinder, @"Log, base", @"log", 200, y, 88);
  LF(v, axisBinder, nil, @"logbase", 290, y, 0, 40);
  SW(v, axisBinder, @"Time", @"time", 340, y, 60);
  y += 54;
  GPBox(v, @"Label", NSMakeRect(4, y - 14, 458, 76));
  LF(v, axisBinder, @"Text:", @"label", 12, y + 6, 46, 382);
  y += 30;
  LF(v, axisBinder, @"Font:", @"labelfont", 12, y + 4, 46, 90);
  LF(v, axisBinder, @"Offs:", @"labeloffset", 150, y + 4, 36, 50);
  LF(v, axisBinder, @"Rot:", @"labelrotate", 240, y + 4, 30, 36);
  CW(v, axisBinder, @"", @"labelcolorOn", @"labelcolor", 312, y + 4, 22);
  y += 54;
  GPBox(v, @"Tics", NSMakeRect(4, y - 14, 458, 196));
  PU(v, axisBinder, @"Show:", [NSArray arrayWithObjects: @"(default)", @"on", @"off", nil],
     @"tics", 12, y + 6, 46, 90);
  PU(v, axisBinder, nil, [NSArray arrayWithObjects: @"(mirror)", @"mirror", @"nomirror", nil],
     @"mirror", 154, y + 6, 0, 100);
  PU(v, axisBinder, nil, [NSArray arrayWithObjects: @"(in/out)", @"in", @"out", nil],
     @"ticsdir", 260, y + 6, 0, 84);
  y += 32;
  LF(v, axisBinder, @"Incr:", @"ticsincr", 12, y, 46, 120);
  GPSmallLabel(v, @"start,incr,end  or  incr", NSMakeRect(186, y + 5, 150, 14));
  y += ROW;
  LF(v, axisBinder, @"List:", @"ticslist", 12, y, 46, 382);
  y += ROW;
  LF(v, axisBinder, @"Format:", @"format", 12, y, 52, 80);
  LF(v, axisBinder, @"Rot:", @"ticsrot", 150, y, 30, 36);
  LF(v, axisBinder, @"Offs:", @"ticsoffset", 222, y, 36, 50);
  LF(v, axisBinder, @"Scale:", @"ticsscale", 314, y, 42, 50);
  y += ROW;
  LF(v, axisBinder, @"Font:", @"ticsfont", 12, y, 46, 90);
  CW(v, axisBinder, @"Colour", @"ticscolorOn", @"ticscolor", 154, y, 70);
  y += ROW;
  SW(v, axisBinder, @"Minor tics, freq.", @"mtics", 12, y, 130);
  LF(v, axisBinder, nil, @"mticsn", 146, y, 0, 40);
  y += 46;
  GPBox(v, @"Grid & misc", NSMakeRect(4, y - 14, 458, 104));
  SW(v, axisBinder, @"Major grid", @"grid", 12, y + 6, 100);
  SW(v, axisBinder, @"Minor grid", @"mgrid", 120, y + 6, 100);
  SW(v, axisBinder, @"Zero axis", @"zeroaxis", 230, y + 6, 100);
  y += 32;
  LF(v, axisBinder, @"Link:", @"link", 12, y, 46, 382);
  y += ROW;
  LF(v, axisBinder, @"Extra:", @"extra", 12, y, 46, 382);
  y += 36;
  GPSmallLabel(v, @"Link (x2/y2): '1', or 'via 2*x inverse x/2'. Extra: any set command.",
               NSMakeRect(8, y, 450, 14));
}

/* ---------------- Style tab ---------------- */

- (void) buildStyleTab
{
  GPFlippedView *v = [self addTab: @"Style" height: 1180];
  NSMutableArray *styles = [NSMutableArray arrayWithArray: GPPlotStyles2D()];
  float y = 22;

  GPBox(v, @"Title", NSMakeRect(4, y - 18, 458, 76));
  LF(v, styleBinder, @"Title:", @"title", 12, y, 44, 386);
  y += ROW;
  LF(v, styleBinder, @"Font:", @"title.font", 12, y, 44, 90);
  LF(v, styleBinder, @"Offs:", @"title.offset", 150, y, 36, 50);
  CW(v, styleBinder, @"", @"title.colorOn", @"title.color", 244, y, 22);
  SW(v, styleBinder, @"No enhanced", @"title.enhancedOff", 320, y, 110);
  y += 60;

  GPBox(v, @"Key (legend)", NSMakeRect(4, y - 18, 458, 148));
  SW(v, styleBinder, @"Hide key", @"key.off", 12, y, 90);
  PU(v, styleBinder, @"Position:", GPKeyPositions(), @"key.pos", 120, y, 64, 130);
  SW(v, styleBinder, @"Outside", @"key.outside", 330, y, 80);
  y += ROW;
  SW(v, styleBinder, @"Box", @"key.box", 12, y, 54);
  SW(v, styleBinder, @"Horizontal", @"key.horizontal", 70, y, 96);
  SW(v, styleBinder, @"Left-justify", @"key.left", 170, y, 96);
  SW(v, styleBinder, @"Reverse", @"key.reverse", 270, y, 76);
  SW(v, styleBinder, @"Opaque", @"key.opaque", 350, y, 76);
  y += ROW;
  LF(v, styleBinder, @"Title:", @"key.title", 12, y, 44, 150);
  LF(v, styleBinder, @"Font:", @"key.font", 214, y, 36, 80);
  LF(v, styleBinder, @"Cols:", @"key.columns", 336, y, 36, 50);
  y += ROW;
  LF(v, styleBinder, @"Samplen:", @"key.samplen", 12, y, 60, 40);
  LF(v, styleBinder, @"Spacing:", @"key.spacing", 120, y, 60, 40);
  LF(v, styleBinder, @"Extra:", @"key.extra", 230, y, 44, 168);
  y += 54;

  GPBox(v, @"Grid", NSMakeRect(4, y - 18, 458, 64));
  PU(v, styleBinder, @"Layer:", [NSArray arrayWithObjects: @"(default)", @"front",
     @"back", @"layerdefault", nil], @"grid.layer", 12, y, 44, 100);
  LF(v, styleBinder, @"Style:", @"grid.style", 164, y, 44, 234);
  y += ROW;
  SW(v, styleBinder, @"Polar grid, angle", @"grid.polar", 12, y, 130);
  LF(v, styleBinder, nil, @"grid.polarangle", 146, y, 0, 50);
  GPSmallLabel(v, @"Enable per-axis grids on the Axes tab.", NSMakeRect(206, y + 5, 240, 14));
  y += 52;

  GPBox(v, @"Border, size, margins", NSMakeRect(4, y - 18, 458, 148));
  SW(v, styleBinder, @"No border", @"border.off", 12, y, 90);
  LF(v, styleBinder, @"Bits:", @"border.bits", 110, y, 34, 40);
  CW(v, styleBinder, @"", @"border.colorOn", @"border.color", 194, y, 22);
  LF(v, styleBinder, @"Extra:", @"border.extra", 270, y, 44, 128);
  y += ROW;
  LF(v, styleBinder, @"Ratio:", @"size.ratio", 12, y, 44, 50);
  SW(v, styleBinder, @"Square", @"size.square", 116, y, 70);
  CW(v, styleBinder, @"Background", @"bg.on", @"bg.color", 200, y, 100);
  y += ROW;
  LF(v, styleBinder, @"Size w,h:", @"size.w", 12, y, 64, 44);
  LF(v, styleBinder, nil, @"size.h", 124, y, 0, 44);
  LF(v, styleBinder, @"Origin x,y:", @"origin.x", 190, y, 72, 44);
  LF(v, styleBinder, nil, @"origin.y", 310, y, 0, 44);
  y += ROW;
  LF(v, styleBinder, @"Margins l:", @"margin.l", 12, y, 70, 44);
  LF(v, styleBinder, @"r:", @"margin.r", 130, y, 18, 44);
  LF(v, styleBinder, @"t:", @"margin.t", 196, y, 18, 44);
  LF(v, styleBinder, @"b:", @"margin.b", 262, y, 18, 44);
  y += 54;

  GPBox(v, @"Default styles", NSMakeRect(4, y - 18, 458, 120));
  PU(v, styleBinder, @"Data:", styles, @"style.data", 12, y, 44, 120);
  PU(v, styleBinder, @"Function:", styles, @"style.function", 200, y, 64, 120);
  y += ROW;
  LF(v, styleBinder, @"Fill:", @"style.fill", 12, y, 44, 140);
  LF(v, styleBinder, @"Box width:", @"boxwidth", 210, y, 70, 118);
  y += ROW;
  PU(v, styleBinder, @"Hist.:", [NSArray arrayWithObjects: @"(default)", @"clustered",
     @"rowstacked", @"columnstacked", @"errorbars", nil], @"style.hist", 12, y, 44, 120);
  LF(v, styleBinder, @"Gap:", @"hist.gap", 186, y, 34, 36);
  LF(v, styleBinder, @"Bars:", @"bars", 268, y, 38, 92);
  y += ROW;
  LF(v, styleBinder, @"Pt size:", @"pointsize", 12, y, 54, 40);
  LF(v, styleBinder, @"Offsets:", @"offsets", 116, y, 56, 100);
  PU(v, styleBinder, @"Clip:", [NSArray arrayWithObjects: @"(default)", @"one", @"two",
     @"radial", nil], @"clip", 284, y, 36, 90);
  y += 54;

  GPBox(v, @"Modes & data files", NSMakeRect(4, y - 18, 458, 120));
  SW(v, styleBinder, @"Polar", @"polar", 12, y, 60);
  SW(v, styleBinder, @"Parametric", @"parametric", 76, y, 96);
  SW(v, styleBinder, @"Degrees", @"angles.deg", 176, y, 76);
  LF(v, styleBinder, @"Samples:", @"samples", 256, y, 58, 40);
  LF(v, styleBinder, @"Iso:", @"isosamples", 360, y, 28, 40);
  y += ROW;
  PU(v, styleBinder, @"Separator:", [NSArray arrayWithObjects: @"(default)", @"comma",
     @"tab", @"whitespace", @"semicolon", nil], @"df.sep", 12, y, 70, 100);
  LF(v, styleBinder, @"Missing:", @"df.missing", 190, y, 56, 40);
  LF(v, styleBinder, @"Comment:", @"df.comments", 292, y, 64, 40);
  y += ROW;
  LF(v, styleBinder, @"Timefmt:", @"timefmt", 12, y, 60, 110);
  SW(v, styleBinder, @"Column headers", @"df.columnheaders", 190, y, 124);
  SW(v, styleBinder, @"Locale decimal", @"decimal.locale", 316, y, 120);
  y += ROW;
  GPSmallLabel(v, @"e.g. timefmt %Y-%m-%d; set an axis to 'Time' and its format to %d/%m.",
               NSMakeRect(12, y, 430, 14));
  y += 40;

  GPBox(v, @"Line styles / line types", NSMakeRect(4, y - 18, 458, 124));
  TA(v, styleBinder, @"linestyles", NSMakeRect(12, y, 440, 70));
  y += 74;
  GPSmallLabel(v, @"e.g. set style line 1 lc rgb '#0060ad' lw 2 pt 7 ps 1.5",
               NSMakeRect(12, y, 430, 14));
  y += 44;

  GPBox(v, @"Extra commands for this panel (before plot)", NSMakeRect(4, y - 18, 458, 140));
  TA(v, styleBinder, @"extra", NSMakeRect(12, y, 440, 110));
}

/* ---------------- 3D tab ---------------- */

- (void) build3DTab
{
  GPFlippedView *v = [self addTab: @"3D" height: 640];
  float y = 22;
  NSSlider *s;

  GPBox(v, @"View", NSMakeRect(4, y - 18, 458, 148));
  GPLabel(v, @"Rot x:", NSMakeRect(12, y + 3, 50, 18));
  s = GPSlider(v, NSMakeRect(62, y + 2, 300, 20), 0, 180, 60, nil, NULL);
  [threeDBinder bind: s key: @"view.rotx"];
  LF(v, threeDBinder, nil, @"view.rotx", 370, y, 0, 60);
  y += ROW;
  GPLabel(v, @"Rot z:", NSMakeRect(12, y + 3, 50, 18));
  s = GPSlider(v, NSMakeRect(62, y + 2, 300, 20), 0, 360, 30, nil, NULL);
  [threeDBinder bind: s key: @"view.rotz"];
  LF(v, threeDBinder, nil, @"view.rotz", 370, y, 0, 60);
  y += ROW;
  LF(v, threeDBinder, @"Scale:", @"view.scale", 12, y, 50, 50);
  LF(v, threeDBinder, @"Z scale:", @"view.scalez", 124, y, 56, 50);
  SW(v, threeDBinder, @"Map (top view)", @"view.map", 250, y, 130);
  y += ROW;
  PU(v, threeDBinder, @"Equal:", [NSArray arrayWithObjects: @"(no)", @"xy", @"xyz", nil],
     @"view.equal", 12, y, 50, 70);
  LF(v, threeDBinder, @"xyplane:", @"xyplane", 150, y, 60, 90);
  GPSmallLabel(v, @"e.g. 'at 0' / 'relative 0'", NSMakeRect(306, y + 5, 150, 14));
  y += 54;

  GPBox(v, @"Surface", NSMakeRect(4, y - 18, 458, 64));
  SW(v, threeDBinder, @"Hidden3d", @"hidden3d", 12, y, 90);
  LF(v, threeDBinder, @"opts:", @"hidden3d.opts", 104, y, 36, 100);
  SW(v, threeDBinder, @"No surface", @"surface.off", 260, y, 100);
  y += ROW;
  SW(v, threeDBinder, @"dgrid3d", @"dgrid3d", 12, y, 80);
  LF(v, threeDBinder, nil, @"dgrid3d.spec", 104, y, 0, 140);
  GPSmallLabel(v, @"e.g. 30,30 qnorm 2 / splines", NSMakeRect(252, y + 5, 200, 14));
  y += 52;

  GPBox(v, @"pm3d (colour surfaces & maps)", NSMakeRect(4, y - 18, 458, 64));
  SW(v, threeDBinder, @"pm3d", @"pm3d", 12, y, 64);
  PU(v, threeDBinder, @"at:", [NSArray arrayWithObjects: @"(s)", @"s", @"b", @"t",
     @"bs", @"st", @"bst", nil], @"pm3d.at", 84, y, 24, 64);
  LF(v, threeDBinder, @"Interp.:", @"pm3d.interp", 180, y, 54, 50);
  SW(v, threeDBinder, @"Implicit", @"pm3d.implicit", 294, y, 80);
  y += ROW;
  LF(v, threeDBinder, @"Extra:", @"pm3d.extra", 12, y, 44, 386);
  y += 52;

  GPBox(v, @"Palette & colour box", NSMakeRect(4, y - 18, 458, 64));
  PU(v, threeDBinder, @"Palette:", GPPaletteNames(), @"palette", 12, y, 58, 130);
  SW(v, threeDBinder, @"Negative", @"palette.neg", 206, y, 84);
  SW(v, threeDBinder, @"Hide colour box", @"colorbox.off", 296, y, 140);
  y += ROW;
  LF(v, threeDBinder, @"Palette:", @"palette.extra", 12, y, 58, 160);
  LF(v, threeDBinder, @"Box:", @"colorbox.extra", 236, y, 32, 162);
  y += 52;

  GPBox(v, @"Contours", NSMakeRect(4, y - 18, 458, 64));
  PU(v, threeDBinder, @"Contour:", [NSArray arrayWithObjects: @"(none)", @"base",
     @"surface", @"both", nil], @"contour", 12, y, 60, 90);
  LF(v, threeDBinder, @"Levels:", @"cntr.levels", 170, y, 50, 176);
  y += ROW;
  PU(v, threeDBinder, @"Smooth:", [NSArray arrayWithObjects: @"(default)", @"linear",
     @"cubicspline", @"bspline", nil], @"cntr.smooth", 12, y, 60, 110);
  LF(v, threeDBinder, @"Label fmt:", @"cntr.label", 190, y, 70, 80);
  y += 40;
  GPSmallLabel(v, @"Levels: a number (auto N), 'incremental 0,0.5,5' or 'discrete 1,2,4'.",
               NSMakeRect(8, y, 450, 14));
  y += 16;
  GPSmallLabel(v, @"Drag in the preview to rotate a 3D plot; colour-box axis = 'cb' on the Axes tab.",
               NSMakeRect(8, y, 450, 14));
}

/* ---------------- Objects tab ---------------- */

- (void) buildObjectsTab
{
  GPFlippedView *v = [self addTab: @"Objects" height: 600];
  NSBox *box;
  float y;
  NSArray *types = GPObjectTypes();
  NSUInteger i;

  objectTable = GPTable(v, NSMakeRect(8, 8, 450, 140),
                        [NSArray arrayWithObjects: @"on", @"On", @"30",
                                 @"type", @"Type", @"70",
                                 @"what", @"Definition", @"330", nil], self);
  y = 152;
  for (i = 0; i < [types count]; i++)
    {
      NSButton *b = GPButton(v, [NSString stringWithFormat: @"+%@", [types objectAtIndex: i]],
                             NSMakeRect(8 + i * 75, y, 73, 24), self, @selector(addObject:));
      [b setTag: i];
      [b setFont: [NSFont systemFontOfSize: 10]];
    }
  y += 28;
  GPButton(v, @"Remove", NSMakeRect(8, y, 70, 24), self, @selector(removeObject:));
  GPButton(v, @"Up", NSMakeRect(80, y, 44, 24), self, @selector(moveObjectUp:));
  GPButton(v, @"Down", NSMakeRect(126, y, 50, 24), self, @selector(moveObjectDown:));
  GPSmallLabel(v, @"Tip: double-click the preview to drop a label there.",
               NSMakeRect(186, y + 6, 270, 14));

  box = GPBox(v, @"Object", NSMakeRect(4, 214, 458, 300));
  v = (GPFlippedView *)[[[GPFlippedView alloc] initWithFrame:
                          [[box contentView] bounds]] autorelease];
  [box setContentView: v];
  y = 4;
  SW(v, objectBinder, @"Enabled", @"on", 4, y, 80);
  y += ROW;
  LF(v, objectBinder, @"Text:", @"text", 4, y, 70, 362);
  y += ROW;
  pos1Label = GPLabel(v, @"At:", NSMakeRect(4, y + 3, 66, 18));
  LF(v, objectBinder, nil, @"pos1", 4, y, 70, 362);
  y += ROW;
  pos2Label = GPLabel(v, @"To:", NSMakeRect(4, y + 3, 66, 18));
  LF(v, objectBinder, nil, @"pos2", 4, y, 70, 362);
  y += ROW;
  angleLabel = GPLabel(v, @"Rotate:", NSMakeRect(4, y + 3, 66, 18));
  LF(v, objectBinder, nil, @"angle", 4, y, 70, 70);
  PU(v, objectBinder, @"Align:", [NSArray arrayWithObjects: @"(default)", @"left",
     @"center", @"right", nil], @"align", 160, y, 44, 90);
  y += ROW;
  LF(v, objectBinder, @"Font:", @"font", 4, y, 70, 100);
  CW(v, objectBinder, @"Colour", @"colorOn", @"color", 190, y, 70);
  LF(v, objectBinder, @"Width:", @"width", 320, y, 46, 40);
  y += ROW;
  PU(v, objectBinder, @"Layer:", [NSArray arrayWithObjects: @"(default)", @"front",
     @"back", @"behind", nil], @"layer", 4, y, 70, 100);
  PU(v, objectBinder, @"Head:", [NSArray arrayWithObjects: @"(default)", @"head",
     @"heads", @"backhead", @"nohead", @"head filled", @"heads filled",
     @"head empty", @"head nofilled", nil], @"head", 190, y, 44, 130);
  y += ROW;
  LF(v, objectBinder, @"Fill:", @"fill", 4, y, 70, 140);
  GPSmallLabel(v, @"density, 'empty', 'pattern 2'", NSMakeRect(220, y + 5, 200, 14));
  y += ROW;
  LF(v, objectBinder, @"Extra:", @"extra", 4, y, 70, 362);
  y += ROW + 4;
  GPSmallLabel(v, @"Positions: x,y in first/second/graph/screen/character coords, "
               @"e.g. 'graph 0.1, first 3'.", NSMakeRect(4, y, 440, 14));
}

/* ---------------- Data tab ---------------- */

- (void) buildDataTab
{
  GPFlippedView *v = [self addTab: @"Data" height: 560];
  float y;
  NSTextView *t;
  blockTable = GPTable(v, NSMakeRect(8, 8, 450, 110),
                       [NSArray arrayWithObjects: @"name", @"Datablock", @"200",
                                @"lines", @"Lines", @"200", nil], self);
  y = 122;
  GPButton(v, @"New", NSMakeRect(8, y, 56, 24), self, @selector(addBlock:));
  GPButton(v, @"Import...", NSMakeRect(66, y, 74, 24), self, @selector(importBlock:));
  GPButton(v, @"Rename", NSMakeRect(142, y, 66, 24), self, @selector(renameBlock:));
  GPButton(v, @"Remove", NSMakeRect(210, y, 66, 24), self, @selector(removeBlock:));
  GPButton(v, @"Plot it", NSMakeRect(278, y, 60, 24), self, @selector(plotBlock:));
  GPButton(v, @"Export...", NSMakeRect(340, y, 70, 24), self, @selector(exportBlock:));
  y += 30;
  GPSmallLabel(v, @"Inline data ($name << EOD). Blank lines separate data sets.",
               NSMakeRect(8, y, 450, 14));
  y += 18;
  t = TA(v, blockBinder, @"text", NSMakeRect(8, y, 450, 380));
  [[t enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
}

/* ---------------- Fit tab ---------------- */

- (void) buildFitTab
{
  GPFlippedView *v = [self addTab: @"Fit" height: 600];
  float y = 8;
  LF(v, fitBinder, @"Function:", @"fit.func", 8, y, 70, 380);
  y += ROW;
  GPSmallLabel(v, @"e.g.  f(x) = a*exp(-b*x) + c", NSMakeRect(78, y - 4, 300, 14));
  y += 14;
  LF(v, fitBinder, @"Start vals:", @"fit.params", 8, y, 70, 380);
  y += ROW;
  LF(v, fitBinder, @"Data:", @"fit.source", 8, y, 70, 300);
  GPButton(v, @"Browse", NSMakeRect(382, y - 1, 74, 24), self, @selector(browseFitFile:));
  y += ROW;
  LF(v, fitBinder, @"Using:", @"fit.using", 8, y, 70, 90);
  LF(v, fitBinder, @"Index:", @"fit.index", 172, y, 44, 40);
  LF(v, fitBinder, @"Range:", @"fit.range", 262, y, 46, 146);
  y += ROW;
  PU(v, fitBinder, @"Errors:", [NSArray arrayWithObjects: @"(none)", @"yerror",
     @"xyerror", @"zerror", @"errors x,y", @"errors z", nil], @"fit.errors", 8, y, 70, 110);
  LF(v, fitBinder, @"Via:", @"fit.via", 200, y, 30, 224);
  y += ROW;
  LF(v, fitBinder, @"Limit:", @"fit.limit", 8, y, 70, 70);
  LF(v, fitBinder, @"Max iter:", @"fit.maxiter", 160, y, 60, 50);
  y += ROW + 4;
  SW(v, fitBinder, @"Run the fit as part of every plot (keeps the script self-contained)",
     @"fit.include", 8, y, 440);
  y += ROW + 4;
  GPButton(v, @"Run Fit", NSMakeRect(8, y, 90, 26), self, @selector(runFit:));
  GPButton(v, @"Add fitted curve to plot", NSMakeRect(104, y, 180, 26), self,
           @selector(addFitCurve:));
  y += 34;
  GPLabel(v, @"Results:", NSMakeRect(8, y, 80, 18));
  y += 20;
  fitResults = GPTextArea(v, NSMakeRect(8, y, 450, 300), NO, YES);
  [[fitResults enclosingScrollView] setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
}

/* ---------------- Script tab ---------------- */

- (void) buildScriptTab
{
  GPFlippedView *v = [self addTab: @"Script" height: 620];
  float y = 8;
  GPLabel(v, @"Preamble (after reset: variables, functions, set linetype, macros...):",
          NSMakeRect(8, y, 450, 18));
  y += 20;
  TA(v, scriptBinder, @"preamble", NSMakeRect(8, y, 450, 130));
  y += 140;
  SW(v, scriptBinder, @"Use the custom script below instead of the GUI settings",
     @"useRaw", 8, y, 440);
  y += 24;
  TA(v, scriptBinder, @"rawScript", NSMakeRect(8, y, 450, 340));
  y += 346;
  GPButton(v, @"Copy generated script here", NSMakeRect(8, y, 200, 26), self,
           @selector(copyGeneratedToRaw:));
  GPButton(v, @"Load .gp...", NSMakeRect(212, y, 100, 26), self, @selector(loadScriptFile:));
  y += 30;
  GPSmallLabel(v, @"set terminal / set output / pause lines are disabled for the preview; "
               @"use Export instead.", NSMakeRect(8, y, 450, 14));
}

/* ------------------------------------------------------------------ */
/* panel handling                                                     */

- (void) refreshPanelPopup
{
  NSArray *panels = [doc objectForKey: @"panels"];
  NSUInteger i;
  [panelPopup removeAllItems];
  for (i = 0; i < [panels count]; i++)
    {
      NSString *n = GPStr([[panels objectAtIndex: i] objectForKey: @"name"]);
      if (![n length])
        n = [NSString stringWithFormat: @"Panel %u", (unsigned)i + 1];
      /* titles must be unique for NSPopUpButton */
      [panelPopup addItemWithTitle: [NSString stringWithFormat: @"%u: %@", (unsigned)i + 1, n]];
    }
  [panelPopup selectItemAtIndex: [[doc objectForKey: @"panel.index"] intValue]];
  [mpSwitch setState: GPBool([doc objectForKey: @"mp.on"]) ? NSOnState : NSOffState];
}

- (void) loadPanel
{
  NSMutableDictionary *p = [self panel];
  [self refreshPanelPopup];
  [plotBinder setDictionary: p prefix: @""];
  [styleBinder setDictionary: p prefix: @""];
  [threeDBinder setDictionary: p prefix: @""];
  [axisBinder setDictionary: p prefix:
     [NSString stringWithFormat: @"%@.", [axisPopup titleOfSelectedItem]]];
  [fitBinder setDictionary: doc prefix: @""];
  [scriptBinder setDictionary: doc prefix: @""];
  [mpBinder setDictionary: doc prefix: @""];
  [elementTable reloadData];
  [objectTable reloadData];
  [blockTable reloadData];
  [self selectElement: [[self elements] count] ? 0 : -1];
  [self selectObject: [[self objects] count] ? 0 : -1];
  [self selectBlock: [[self blocks] count] ? 0 : -1];
  DESTROY(zoom);
}

- (void) choosePanel: (id)sender
{
  [doc setObject: [NSString stringWithFormat: @"%d", (int)[panelPopup indexOfSelectedItem]]
          forKey: @"panel.index"];
  [self loadPanel];
  [self scheduleReplot];
}

- (void) addPanel: (id)sender
{
  NSMutableArray *panels = [doc objectForKey: @"panels"];
  NSMutableDictionary *p = GPMutableDeepCopy([self panel]);
  [p setObject: [NSString stringWithFormat: @"Panel %u", (unsigned)[panels count] + 1]
        forKey: @"name"];
  [panels addObject: p];
  [doc setObject: [NSString stringWithFormat: @"%u", (unsigned)[panels count] - 1]
          forKey: @"panel.index"];
  if ([panels count] > 1 && !GPBool([doc objectForKey: @"mp.on"]))
    {
      [doc setObject: @"1" forKey: @"mp.on"];
      [doc setObject: [NSString stringWithFormat: @"%u", (unsigned)[panels count]]
              forKey: @"mp.rows"];
      [doc setObject: @"1" forKey: @"mp.cols"];
    }
  [self loadPanel];
  [self markDirty];
  [self scheduleReplot];
}

- (void) removePanel: (id)sender
{
  NSMutableArray *panels = [doc objectForKey: @"panels"];
  NSUInteger i = [[doc objectForKey: @"panel.index"] intValue];
  if ([panels count] <= 1)
    return;
  [panels removeObjectAtIndex: i];
  [doc setObject: [NSString stringWithFormat: @"%u", (unsigned)(i > 0 ? i - 1 : 0)]
          forKey: @"panel.index"];
  [self loadPanel];
  [self markDirty];
  [self scheduleReplot];
}

- (void) renamePanel: (id)sender
{
  NSString *n = GPAskString(@"Rename Panel", @"Name of this panel:",
                            [[self panel] objectForKey: @"name"]);
  if (n)
    {
      [[self panel] setObject: n forKey: @"name"];
      [self refreshPanelPopup];
      [self markDirty];
    }
}

- (void) toggleMultiplot: (id)sender
{
  [doc setObject: [mpSwitch state] == NSOnState ? @"1" : @"" forKey: @"mp.on"];
  DESTROY(zoom);
  [self markDirty];
  [self scheduleReplot];
}

- (void) showMultiplotPanel: (id)sender
{
  if (mpPanel == nil)
    {
      GPFlippedView *v = [[[GPFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 420, 270)] autorelease];
      float y = 10;
      mpPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 420, 270)
                   styleMask: NSTitledWindowMask | NSClosableWindowMask
                     backing: NSBackingStoreBuffered defer: NO];
      [mpPanel setTitle: @"Multiplot Layout"];
      [mpPanel setContentView: v];
      [mpPanel setReleasedWhenClosed: NO];
      SW(v, mpBinder, @"Multiplot enabled (all panels on one page)", @"mp.on", 10, y, 360);
      y += ROW;
      LF(v, mpBinder, @"Rows:", @"mp.rows", 10, y, 70, 40);
      LF(v, mpBinder, @"Columns:", @"mp.cols", 140, y, 64, 40);
      y += ROW;
      SW(v, mpBinder, @"Columns first", @"mp.columnsfirst", 10, y, 120);
      SW(v, mpBinder, @"Upwards", @"mp.upwards", 140, y, 90);
      SW(v, mpBinder, @"No layout (use origin/size)", @"mp.nolayout", 236, y, 170);
      y += ROW;
      LF(v, mpBinder, @"Scale:", @"mp.scale", 10, y, 70, 80);
      LF(v, mpBinder, @"Offset:", @"mp.offset", 180, y, 50, 80);
      y += ROW;
      LF(v, mpBinder, @"Margins:", @"mp.margins", 10, y, 70, 120);
      LF(v, mpBinder, @"Spacing:", @"mp.spacing", 210, y, 60, 80);
      y += ROW;
      LF(v, mpBinder, @"Title:", @"mp.title", 10, y, 70, 200);
      LF(v, mpBinder, @"Font:", @"mp.font", 290, y, 36, 80);
      y += ROW + 4;
      GPSmallLabel(v, @"Margins: l,r,b,t in screen coords, e.g. 0.1,0.95,0.1,0.9.  "
                   @"Spacing: x,y.", NSMakeRect(10, y, 400, 14));
      y += 16;
      GPSmallLabel(v, @"Each panel has its own settings; with 'No layout', set Size/Origin "
                   @"on the Style tab.", NSMakeRect(10, y, 400, 14));
      [mpBinder setDictionary: doc prefix: @""];
      [mpPanel center];
    }
  [mpBinder reload];
  [mpPanel makeKeyAndOrderFront: nil];
}

- (void) chooseAxis: (id)sender
{
  [axisBinder setDictionary: [self panel] prefix:
     [NSString stringWithFormat: @"%@.", [axisPopup titleOfSelectedItem]]];
}

/* ------------------------------------------------------------------ */
/* binder delegate                                                    */

- (void) binderDidChange: (GPBinder *)b key: (NSString *)key
{
  [self markDirty];
  if (b == elementBinder)
    {
      [elementTable reloadData];
      if ([key isEqual: @"kind"])
        [self updateElementControls];
    }
  else if (b == objectBinder)
    [objectTable reloadData];
  else if (b == blockBinder)
    [blockTable reloadData];
  else if (b == threeDBinder && [key hasPrefix: @"view."])
    [threeDBinder reload];
  else if (b == mpBinder)
    [mpSwitch setState: GPBool([doc objectForKey: @"mp.on"]) ? NSOnState : NSOffState];
  if (b == plotBinder && [key isEqual: @"kind"])
    DESTROY(zoom);
  if (b == axisBinder && ([key isEqual: @"min"] || [key isEqual: @"max"]))
    DESTROY(zoom);
  if (b == fitBinder && !GPBool([doc objectForKey: @"fit.include"]))
    return;
  [self scheduleReplot];
}

/* ------------------------------------------------------------------ */
/* tables                                                             */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  if (tv == elementTable) return [[self elements] count];
  if (tv == objectTable) return [[self objects] count];
  if (tv == blockTable) return [[self blocks] count];
  return 0;
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col
             row: (NSInteger)row
{
  NSString *ident = [col identifier];
  NSDictionary *d;
  if (tv == elementTable)
    {
      d = [[self elements] objectAtIndex: row];
      if ([ident isEqual: @"on"])
        return GPBool([d objectForKey: @"on"]) ? @"  x" : @"";
      return GPElementSummary(d);
    }
  if (tv == objectTable)
    {
      d = [[self objects] objectAtIndex: row];
      if ([ident isEqual: @"on"])
        return GPBool([d objectForKey: @"on"]) ? @"  x" : @"";
      if ([ident isEqual: @"type"])
        return [d objectForKey: @"type"];
      return GPObjectSummary(d);
    }
  if (tv == blockTable)
    {
      d = [[self blocks] objectAtIndex: row];
      if ([ident isEqual: @"name"])
        return [@"$" stringByAppendingString: GPStr([d objectForKey: @"name"])];
      return [NSString stringWithFormat: @"%u",
               (unsigned)[[GPStr([d objectForKey: @"text"]) componentsSeparatedByString: @"\n"] count]];
    }
  return @"";
}

- (BOOL) tableView: (NSTableView *)tv shouldEditTableColumn: (NSTableColumn *)c row: (NSInteger)r
{
  return NO;
}

- (void) tableViewSelectionDidChange: (NSNotification *)n
{
  NSTableView *tv = [n object];
  NSInteger r = [tv selectedRow];
  if (tv == elementTable)
    {
      [elementBinder setDictionary: r >= 0 ? [[self elements] objectAtIndex: r] : nil prefix: @""];
      [elementBinder setEnabled: r >= 0];
      [self updateElementControls];
    }
  else if (tv == objectTable)
    {
      [objectBinder setDictionary: r >= 0 ? [[self objects] objectAtIndex: r] : nil prefix: @""];
      [objectBinder setEnabled: r >= 0];
      [self updateObjectLabels];
    }
  else if (tv == blockTable)
    {
      [blockBinder setDictionary: r >= 0 ? [[self blocks] objectAtIndex: r] : nil prefix: @""];
      [blockBinder setEnabled: r >= 0];
    }
}

static void selectRow(NSTableView *tv, NSInteger i)
{
  [tv reloadData];
  if (i >= 0 && i < [tv numberOfRows])
    [tv selectRow: i byExtendingSelection: NO];
  else
    [tv deselectAll: nil];
  /* GNUstep may not post the notification on programmatic changes */
  [[tv delegate] tableViewSelectionDidChange:
     [NSNotification notificationWithName: NSTableViewSelectionDidChangeNotification
                                   object: tv]];
}

- (void) selectElement: (NSInteger)i { selectRow(elementTable, i); }
- (void) selectObject: (NSInteger)i { selectRow(objectTable, i); }
- (void) selectBlock: (NSInteger)i { selectRow(blockTable, i); }

- (void) updateElementControls
{
  NSDictionary *e = [elementBinder dictionary];
  BOOL isData = [GPStr([e objectForKey: @"kind"]) isEqual: @"data"];
  NSEnumerator *en = [dataOnlyControls objectEnumerator];
  id c;
  while ((c = [en nextObject]) != nil)
    [c setEnabled: e != nil && isData];
  [exprLabel setStringValue: isData ? @"Data:" : @"Function:"];
}

- (void) updateObjectLabels
{
  NSString *t = GPStr([[objectBinder dictionary] objectForKey: @"type"]);
  NSString *p1 = @"At:", *p2 = @"To:", *an = @"Rotate:";
  if ([t isEqual: @"arrow"] || [t isEqual: @"rectangle"])
    p1 = @"From:";
  else if ([t isEqual: @"circle"])
    { p1 = @"Center:"; p2 = @"Radius:"; an = @"Arc:"; }
  else if ([t isEqual: @"ellipse"])
    { p1 = @"Center:"; p2 = @"Size w,h:"; an = @"Angle:"; }
  else if ([t isEqual: @"polygon"])
    { p1 = @"From:"; p2 = @"to ... to:"; }
  else if ([t isEqual: @"label"])
    p2 = @"(unused)";
  [pos1Label setStringValue: p1];
  [pos2Label setStringValue: p2];
  [angleLabel setStringValue: an];
}

/* ---------------- element actions ---------------- */

- (void) insertElement: (NSMutableDictionary *)e
{
  NSInteger r = [elementTable selectedRow];
  NSMutableArray *a = [self elements];
  NSInteger at = r >= 0 ? r + 1 : (NSInteger)[a count];
  [a insertObject: e atIndex: at];
  [self selectElement: at];
  [self markDirty];
  [self scheduleReplot];
}

- (void) addFunction: (id)sender
{
  [self insertElement: GPNewFunctionElement(@"cos(x)")];
  [tabs selectTabViewItemAtIndex: 0];
}

- (void) addDataFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSMutableDictionary *e;
  NSString *f;
  [op setAllowsMultipleSelection: NO];
  if ([op runModalForTypes: nil] != NSOKButton)
    return;
  f = [[op filenames] objectAtIndex: 0];
  e = GPNewDataElement(f);
  if ([[[f pathExtension] lowercaseString] isEqual: @"csv"])
    [[self panel] setObject: @"comma" forKey: @"df.sep"];
  [styleBinder reload];
  [self insertElement: e];
}

- (void) addBlockElement: (id)sender
{
  NSArray *b = [self blocks];
  NSString *name;
  if ([b count] == 0)
    {
      [self addBlock: nil];
      b = [self blocks];
    }
  name = GPStr([[b objectAtIndex: MAX([blockTable selectedRow], 0)] objectForKey: @"name"]);
  [self insertElement: GPNewDataElement([@"$" stringByAppendingString: name])];
}

- (void) duplicateElement: (id)sender
{
  NSInteger r = [elementTable selectedRow];
  if (r < 0)
    return;
  [self insertElement: GPMutableDeepCopy([[self elements] objectAtIndex: r])];
}

- (void) removeElement: (id)sender
{
  NSInteger r = [elementTable selectedRow];
  if (r < 0)
    return;
  [[self elements] removeObjectAtIndex: r];
  [self selectElement: MIN(r, (NSInteger)[[self elements] count] - 1)];
  [self markDirty];
  [self scheduleReplot];
}

- (void) moveIn: (NSMutableArray *)a table: (NSTableView *)tv by: (int)d
{
  NSInteger r = [tv selectedRow], n = r + d;
  id o;
  if (r < 0 || n < 0 || n >= (NSInteger)[a count])
    return;
  o = [[a objectAtIndex: r] retain];
  [a removeObjectAtIndex: r];
  [a insertObject: o atIndex: n];
  [o release];
  selectRow(tv, n);
  [self markDirty];
  [self scheduleReplot];
}

- (void) moveElementUp: (id)sender { [self moveIn: [self elements] table: elementTable by: -1]; }
- (void) moveElementDown: (id)sender { [self moveIn: [self elements] table: elementTable by: 1]; }

- (void) browseElementFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSMutableDictionary *e = [elementBinder dictionary];
  if (e == nil || [op runModalForTypes: nil] != NSOKButton)
    return;
  [e setObject: [[op filenames] objectAtIndex: 0] forKey: @"expr"];
  [elementBinder reload];
  [elementTable reloadData];
  [self markDirty];
  [self scheduleReplot];
}

- (void) elementStats: (id)sender
{
  NSDictionary *e = [elementBinder dictionary];
  NSMutableString *c;
  NSString *src, *u;
  if (e == nil || ![GPStr([e objectForKey: @"kind"]) isEqual: @"data"])
    {
      GPAlert(@"Statistics", @"Select a data element to compute statistics.");
      return;
    }
  src = GPStr([e objectForKey: @"expr"]);
  if (![src hasPrefix: @"$"])
    src = GPSQuote(src);
  c = [NSMutableString stringWithFormat: @"stats %@", src];
  if ([GPStr([e objectForKey: @"index"]) length])
    [c appendFormat: @" index %@", GPStr([e objectForKey: @"index"])];
  if ([GPStr([e objectForKey: @"every"]) length])
    [c appendFormat: @" every %@", GPStr([e objectForKey: @"every"])];
  u = GPStr([e objectForKey: @"using"]);
  if ([u length])
    {
      /* stats takes at most two columns */
      NSArray *cols = [u componentsSeparatedByString: @":"];
      if ([cols count] > 2)
        u = [NSString stringWithFormat: @"%@:%@", [cols objectAtIndex: 0], [cols objectAtIndex: 1]];
      [c appendFormat: @" using %@", u];
    }
  /* datablocks and separators must be defined for stats to work */
  {
    NSMutableString *pre = [NSMutableString string];
    NSEnumerator *en = [[self blocks] objectEnumerator];
    NSDictionary *b;
    while ((b = [en nextObject]) != nil)
      if ([GPStr([b objectForKey: @"name"]) length])
        [pre appendFormat: @"$%@ << EOD\n%@\nEOD\n", GPStr([b objectForKey: @"name"]),
           [b objectForKey: @"text"]];
    if ([GPStr([[self panel] objectForKey: @"df.sep"]) length])
      [pre appendFormat: @"set datafile separator %@\n",
         [[[self panel] objectForKey: @"df.sep"] isEqual: @"semicolon"]
         ? @"\";\"" : [[self panel] objectForKey: @"df.sep"]];
    [self appendConsole: [NSString stringWithFormat: @"gnuplot> %@\n", c]
                  color: [NSColor blueColor]];
    [engine runCommands: [pre stringByAppendingFormat: @"%@\n", c]
                   kind: GPRequestCommand size: NSZeroSize context: @"stats"];
  }
}

/* ---------------- object actions ---------------- */

- (void) addObject: (id)sender
{
  NSString *type = [GPObjectTypes() objectAtIndex: [sender tag]];
  [[self objects] addObject: GPNewObject(type)];
  [self selectObject: [[self objects] count] - 1];
  [self markDirty];
  [self scheduleReplot];
}

- (void) removeObject: (id)sender
{
  NSInteger r = [objectTable selectedRow];
  if (r < 0)
    return;
  [[self objects] removeObjectAtIndex: r];
  [self selectObject: MIN(r, (NSInteger)[[self objects] count] - 1)];
  [self markDirty];
  [self scheduleReplot];
}

- (void) moveObjectUp: (id)sender { [self moveIn: [self objects] table: objectTable by: -1]; }
- (void) moveObjectDown: (id)sender { [self moveIn: [self objects] table: objectTable by: 1]; }

/* ---------------- datablock actions ---------------- */

- (NSString *) uniqueBlockName: (NSString *)base
{
  NSString *n = base;
  int i = 2;
  BOOL clash = YES;
  while (clash)
    {
      NSEnumerator *e = [[self blocks] objectEnumerator];
      NSDictionary *b;
      clash = NO;
      while ((b = [e nextObject]) != nil)
        if ([GPStr([b objectForKey: @"name"]) isEqual: n])
          clash = YES;
      if (clash)
        n = [NSString stringWithFormat: @"%@%d", base, i++];
    }
  return n;
}

- (void) addBlockNamed: (NSString *)name text: (NSString *)text
{
  NSMutableDictionary *b = [NSMutableDictionary dictionary];
  [b setObject: [self uniqueBlockName: name] forKey: @"name"];
  [b setObject: text forKey: @"text"];
  [[self blocks] addObject: b];
  [self selectBlock: [[self blocks] count] - 1];
  [self markDirty];
}

- (void) addBlock: (id)sender
{
  [self addBlockNamed: @"data"
                 text: @"# x   y\n1  1.2\n2  3.9\n3  9.1\n4  15.8\n5  25.3\n"];
}

- (void) importBlock: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSString *f, *text, *name;
  if ([op runModalForTypes: nil] != NSOKButton)
    return;
  f = [[op filenames] objectAtIndex: 0];
  text = [NSString stringWithContentsOfFile: f];
  if (text == nil)
    {
      GPAlert(@"Import", @"Cannot read that file as text.");
      return;
    }
  name = [[[f lastPathComponent] stringByDeletingPathExtension]
           stringByReplacingOccurrencesOfString: @" " withString: @"_"];
  name = [name stringByReplacingOccurrencesOfString: @"-" withString: @"_"];
  [self addBlockNamed: [name length] ? name : @"data" text: text];
}

- (void) renameBlock: (id)sender
{
  NSInteger r = [blockTable selectedRow];
  NSString *n;
  if (r < 0)
    return;
  n = GPAskString(@"Rename Datablock", @"New name (letters, digits, underscore):",
                  [[[self blocks] objectAtIndex: r] objectForKey: @"name"]);
  if ([n hasPrefix: @"$"])
    n = [n substringFromIndex: 1];
  if ([n length])
    {
      [[[self blocks] objectAtIndex: r] setObject: n forKey: @"name"];
      [blockTable reloadData];
      [self markDirty];
      [self scheduleReplot];
    }
}

- (void) removeBlock: (id)sender
{
  NSInteger r = [blockTable selectedRow];
  if (r < 0)
    return;
  [[self blocks] removeObjectAtIndex: r];
  [self selectBlock: MIN(r, (NSInteger)[[self blocks] count] - 1)];
  [self markDirty];
  [self scheduleReplot];
}

- (void) plotBlock: (id)sender
{
  NSInteger r = [blockTable selectedRow];
  if (r < 0)
    return;
  [self insertElement: GPNewDataElement([@"$" stringByAppendingString:
           GPStr([[[self blocks] objectAtIndex: r] objectForKey: @"name"])])];
  [tabs selectTabViewItemAtIndex: 0];
}

- (void) exportBlock: (id)sender
{
  NSInteger r = [blockTable selectedRow];
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSDictionary *b;
  if (r < 0)
    return;
  b = [[self blocks] objectAtIndex: r];
  if ([sp runModalForDirectory: nil file: [GPStr([b objectForKey: @"name"])
                                            stringByAppendingPathExtension: @"dat"]] == NSOKButton)
    [[b objectForKey: @"text"] writeToFile: [sp filename] atomically: YES];
}

/* ---------------- fit ---------------- */

- (void) browseFitFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  if ([op runModalForTypes: nil] != NSOKButton)
    return;
  [doc setObject: [[op filenames] objectAtIndex: 0] forKey: @"fit.source"];
  [fitBinder reload];
  [self markDirty];
}

- (NSString *) datablockCommands
{
  NSMutableString *s = [NSMutableString string];
  NSEnumerator *e = [[self blocks] objectEnumerator];
  NSDictionary *b;
  while ((b = [e nextObject]) != nil)
    if ([GPStr([b objectForKey: @"name"]) length])
      [s appendFormat: @"$%@ << EOD\n%@\nEOD\n", GPStr([b objectForKey: @"name"]),
         [b objectForKey: @"text"]];
  return s;
}

- (void) runFit: (id)sender
{
  NSString *cmds = GPFitCommands(doc, NO);
  NSMutableString *s;
  NSArray *params;
  NSEnumerator *e;
  NSString *p;
  if (![cmds length])
    {
      GPAlert(@"Fit", @"Please enter a function definition (f(x) = ...), a data source "
              @"and the parameters to vary (via).");
      return;
    }
  s = [NSMutableString stringWithString: [self datablockCommands]];
  if ([GPStr([[self panel] objectForKey: @"df.sep"]) length])
    {
      NSString *sep = [[self panel] objectForKey: @"df.sep"];
      [s appendFormat: @"set datafile separator %@\n",
         [sep isEqual: @"semicolon"] ? @"\";\"" : sep];
    }
  [s appendString: GPStr([doc objectForKey: @"preamble"])];
  [s appendString: @"\n"];
  [s appendString: cmds];
  [s appendString: @"print \"@@FIT-RESULTS\"\n"];
  params = [GPStr([doc objectForKey: @"fit.via"]) componentsSeparatedByString: @","];
  e = [params objectEnumerator];
  while ((p = [e nextObject]) != nil)
    {
      p = GPStr(p);
      if ([p length] && ![p hasPrefix: @"'"] && ![p hasPrefix: @"\""])
        [s appendFormat: @"print sprintf(\"%%-10s = %%-16.8g +/- %%-12.6g (%%.3g%%%%)\", "
                         @"\"%@\", %@, %@_err, abs(%@)>0 ? 100*abs(%@_err/%@) : 0)\n",
           p, p, p, p, p, p];
    }
  [s appendString: @"print sprintf(\"chisq/ndf  = %g   (ndf = %d)\", FIT_WSSR/(FIT_NDF>0?FIT_NDF:1), FIT_NDF)\n"];
  [fitResults setString: @"Fitting...\n"];
  [engine runCommands: s kind: GPRequestCommand size: NSZeroSize context: @"fit"];
}

- (void) addFitCurve: (id)sender
{
  NSString *func = GPStr([doc objectForKey: @"fit.func"]);
  NSRange r = [func rangeOfString: @"="];
  NSMutableDictionary *e;
  if (r.location == NSNotFound)
    return;
  e = GPNewFunctionElement(GPStr([func substringToIndex: r.location]));
  [e setObject: @"custom" forKey: @"title.mode"];
  [e setObject: [NSString stringWithFormat: @"fit: %@", GPStr([func substringToIndex: r.location])]
        forKey: @"title"];
  [e setObject: @"lines" forKey: @"style"];
  [e setObject: @"2" forKey: @"lw"];
  if (!GPBool([doc objectForKey: @"fit.include"]))
    {
      [doc setObject: @"1" forKey: @"fit.include"];
      [fitBinder reload];
    }
  [self insertElement: e];
  [tabs selectTabViewItemAtIndex: 0];
}

/* ---------------- script tab ---------------- */

- (void) copyGeneratedToRaw: (id)sender
{
  NSMutableDictionary *copy = [[doc mutableCopy] autorelease];
  NSString *gen;
  [copy setObject: @"" forKey: @"useRaw"];
  [copy setObject: @"" forKey: @"preamble"];
  gen = GPScriptForDocument(copy, nil);
  if ([gen hasPrefix: @"reset\n"])
    gen = [gen substringFromIndex: 6];
  [doc setObject: gen forKey: @"rawScript"];
  [scriptBinder reload];
  [self markDirty];
}

- (void) loadScriptFile: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSString *s;
  if ([op runModalForTypes: nil] != NSOKButton)
    return;
  s = [NSString stringWithContentsOfFile: [[op filenames] objectAtIndex: 0]];
  if (s == nil)
    return;
  [doc setObject: s forKey: @"rawScript"];
  [doc setObject: @"1" forKey: @"useRaw"];
  [scriptBinder reload];
  [self markDirty];
  [self scheduleReplot];
}

/* ------------------------------------------------------------------ */
/* plotting                                                           */

- (void) toggleAuto: (id)sender
{
  if (sender != autoSwitch)
    [autoSwitch setState: [autoSwitch state] == NSOnState ? NSOffState : NSOnState];
  if ([autoSwitch state] == NSOnState)
    [self replot: nil];
}

- (void) scheduleReplot
{
  if ([autoSwitch state] != NSOnState)
    return;
  [replotTimer invalidate];
  replotTimer = [NSTimer scheduledTimerWithTimeInterval: 0.5 target: self
                   selector: @selector(replotTimerFired:) userInfo: nil repeats: NO];
}

- (void) replotTimerFired: (NSTimer *)t
{
  replotTimer = nil;
  [self replot: nil];
}

- (NSSize) previewSize
{
  NSSize s = [plotView bounds].size;
  return NSMakeSize(floor(MAX(s.width, 100)), floor(MAX(s.height, 80)));
}

- (void) replot: (id)sender
{
  NSString *script = GPScriptForDocument(doc, zoom);
  [replotTimer invalidate];
  replotTimer = nil;
  [plotView setBusy: YES];
  [statusField setStringValue: @""];
  [engine runCommands: script kind: GPRequestPreview size: [self previewSize]
              context: @"preview"];
}

- (void) showImageFromRequest: (GPRequest *)r
{
  NSImage *img = [[[NSImage alloc] initWithData: [r image]] autorelease];
  NSDictionary *p = [self panel];
  BOOL mp = GPBool([doc objectForKey: @"mp.on"]) || GPBool([doc objectForKey: @"useRaw"]);
  BOOL is3D = [GPStr([p objectForKey: @"kind"]) isEqual: @"splot"];
  if (img == nil)
    return;
  [plotView setIs3D: is3D && !mp];
  [plotView setLogX: GPBool([p objectForKey: @"x.log"])
                       ? ([GPStr([p objectForKey: @"x.logbase"]) length]
                          ? [[p objectForKey: @"x.logbase"] doubleValue] : 10) : 0
               logY: GPBool([p objectForKey: @"y.log"])
                       ? ([GPStr([p objectForKey: @"y.logbase"]) length]
                          ? [[p objectForKey: @"y.logbase"] doubleValue] : 10) : 0];
  [plotView setImage: img geometry: (mp || is3D) ? nil : [r geometry]];
  [plotView setMessage: nil];
}

- (void) plotViewDidResize: (id)v
{
  if ([plotView image] != nil)
    [self scheduleReplot];
}

- (void) plotView: (id)v readout: (NSString *)text
{
  [readout setStringValue: text];
}

- (void) plotView: (id)v zoomX: (double)x1 : (double)x2 y: (double)y1 : (double)y2
{
  if (zoom == nil)
    zoom = [NSMutableDictionary new];
  [zoom setObject: [NSString stringWithFormat: @"%.10g", x1] forKey: @"x.min"];
  [zoom setObject: [NSString stringWithFormat: @"%.10g", x2] forKey: @"x.max"];
  [zoom setObject: [NSString stringWithFormat: @"%.10g", y1] forKey: @"y.min"];
  [zoom setObject: [NSString stringWithFormat: @"%.10g", y2] forKey: @"y.max"];
  [self replot: nil];
}

- (void) plotViewUnzoom: (id)v
{
  NSMutableDictionary *p = [self panel];
  if (zoom == nil && [GPStr([p objectForKey: @"kind"]) isEqual: @"splot"])
    {
      /* right-click in 3D resets the view */
      [p removeObjectForKey: @"view.rotx"];
      [p removeObjectForKey: @"view.rotz"];
      [threeDBinder reload];
      [self markDirty];
    }
  [self unzoom: nil];
}

- (void) unzoom: (id)sender
{
  DESTROY(zoom);
  [self replot: nil];
}

- (void) keepZoom: (id)sender
{
  NSMutableDictionary *p = [self panel];
  NSEnumerator *e;
  NSString *k;
  if (zoom == nil)
    return;
  e = [zoom keyEnumerator];
  while ((k = [e nextObject]) != nil)
    if ([k hasPrefix: @"x."] || [k hasPrefix: @"y."])
      [p setObject: [zoom objectForKey: k] forKey: k];
  DESTROY(zoom);
  [axisBinder reload];
  [self markDirty];
  [self replot: nil];
}

- (void) plotView: (id)v rotateBy: (NSSize)d finished: (BOOL)done
{
  NSMutableDictionary *p = [self panel];
  double rx = [GPStr([p objectForKey: @"view.rotx"]) length]
    ? [[p objectForKey: @"view.rotx"] doubleValue] : 60;
  double rz = [GPStr([p objectForKey: @"view.rotz"]) length]
    ? [[p objectForKey: @"view.rotz"] doubleValue] : 30;
  if (done)
    {
      [self replot: nil];
      return;
    }
  rx = fmod(rx - d.height * 0.5 + 360, 360);
  if (rx > 180) rx = rx > 270 ? 0 : 180;
  rz = fmod(rz - d.width * 0.5 + 360, 360);
  [p setObject: [NSString stringWithFormat: @"%.0f", rx] forKey: @"view.rotx"];
  [p setObject: [NSString stringWithFormat: @"%.0f", rz] forKey: @"view.rotz"];
  [p removeObjectForKey: @"view.map"];
  [threeDBinder reload];
  [self markDirty];
  if (![engine isBusy])
    [self replot: nil];
}

- (void) plotView: (id)v addLabelAtX: (double)x y: (double)y
{
  NSString *t = GPAskString(@"Add Label",
                            [NSString stringWithFormat: @"Label text at (%.4g, %.4g):", x, y], @"");
  NSMutableDictionary *o;
  if (![t length])
    return;
  o = GPNewObject(@"label");
  [o setObject: t forKey: @"text"];
  [o setObject: [NSString stringWithFormat: @"first %.6g, first %.6g", x, y] forKey: @"pos1"];
  [[self objects] addObject: o];
  [self selectObject: [[self objects] count] - 1];
  [self markDirty];
  [self replot: nil];
}

/* ------------------------------------------------------------------ */
/* engine delegate                                                    */

static BOOL looksLikeError(NSString *line)
{
  NSString *t = GPStr(line);
  NSRange r = [t rangeOfString: @"line "];
  if ([t hasPrefix: @"^"] || [t hasPrefix: @"***"])
    return YES;
  if ([t rangeOfString: @"warning:" options: NSCaseInsensitiveSearch].location != NSNotFound)
    return YES;
  if (r.location != NSNotFound && [t rangeOfString: @": "].location > r.location)
    {
      NSScanner *sc = [NSScanner scannerWithString: [t substringFromIndex: NSMaxRange(r)]];
      int n;
      if ([sc scanInt: &n] && [sc scanString: @":" intoString: NULL])
        return YES;
    }
  return NO;
}

- (void) engine: (id)e output: (NSString *)text isError: (BOOL)err
{
  if ([text hasPrefix: @"@@FIT-RESULTS"])
    return;
  [self appendConsole: text color: looksLikeError(text) ? [NSColor redColor] : nil];
}

- (void) engine: (id)e finished: (GPRequest *)r
{
  id ctx = [r context];
  if ([ctx isEqual: @"init"])
    {
      [self appendConsole: [NSString stringWithFormat: @"gnuplot %@ running (%@)\n",
                              [engine version] ? [engine version] : @"?",
                              [GPEngine gnuplotPath]]
                    color: [NSColor darkGrayColor]];
      return;
    }
  if ([ctx isEqual: @"preview"])
    {
      [plotView setBusy: NO];
      if ([r image])
        [self showImageFromRequest: r];
      else if ([r errors] != 0)
        [plotView setMessage: @"gnuplot reported an error - see the console below"];
      [statusField setStringValue: [r errors] != 0 ? @"error - see console" : @""];
      [statusField setTextColor: [NSColor redColor]];
    }
  else if ([ctx isEqual: @"console"])
    {
      if ([r image])
        {
          [self showImageFromRequest: r];
          [plotView setIs3D: NO];
        }
    }
  else if ([ctx isEqual: @"fit"])
    {
      NSString *out = [r output];
      NSRange rr = [out rangeOfString: @"@@FIT-RESULTS\n"];
      NSString *summary = rr.location == NSNotFound ? out
        : [NSString stringWithFormat: @"%@\n--- full output ---\n%@",
             [out substringFromIndex: NSMaxRange(rr)], [out substringToIndex: rr.location]];
      [fitResults setString: summary];
      if (GPBool([doc objectForKey: @"fit.include"]))
        [self scheduleReplot];
    }
  else if ([ctx isKindOfClass: [NSDictionary class]])
    {
      NSDictionary *c = ctx;
      NSString *kind = [c objectForKey: @"kind"];
      if ([kind isEqual: @"export"])
        {
          NSString *file = [c objectForKey: @"file"];
          NSDictionary *attr = [[NSFileManager defaultManager]
                                 fileAttributesAtPath: file traverseLink: YES];
          if ([r errors] == 0 && attr && [attr fileSize] > 0)
            [self appendConsole: [NSString stringWithFormat: @"Exported to %@ (%llu bytes)\n",
                                    file, [attr fileSize]]
                          color: [NSColor colorWithCalibratedRed: 0 green: 0.5 blue: 0 alpha: 1]];
          else
            {
              [self appendConsole: [NSString stringWithFormat: @"Export to %@ failed.\n", file]
                            color: [NSColor redColor]];
              GPAlert(@"Export", @"gnuplot could not export the plot; see the console.");
            }
        }
      else if ([kind isEqual: @"print"] && [r image])
        {
          NSImage *img = [[[NSImage alloc] initWithData: [r image]] autorelease];
          NSImageView *iv = [[[NSImageView alloc] initWithFrame:
                                NSMakeRect(0, 0, 720, 540)] autorelease];
          [iv setImageScaling: NSScaleProportionally];
          [iv setImage: img];
          [[NSPrintOperation printOperationWithView: iv] runOperation];
        }
    }
}

- (void) engineDidTerminate: (id)e
{
  [plotView setBusy: NO];
}

/* ------------------------------------------------------------------ */
/* console                                                            */

- (void) appendConsole: (NSString *)s color: (NSColor *)c
{
  NSTextStorage *ts = [console textStorage];
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont userFixedPitchFontOfSize: 11], NSFontAttributeName,
    c ? c : [NSColor blackColor], NSForegroundColorAttributeName, nil];
  NSAttributedString *as = [[[NSAttributedString alloc] initWithString: s attributes: a] autorelease];
  [ts appendAttributedString: as];
  if ([ts length] > 400000)
    [ts deleteCharactersInRange: NSMakeRange(0, [ts length] - 300000)];
  [console scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) clearConsole: (id)sender
{
  [console setString: @""];
}

- (void) runConsoleCommand: (NSString *)cmd
{
  [self appendConsole: [NSString stringWithFormat: @"gnuplot> %@\n", cmd]
                color: [NSColor blueColor]];
  {
    NSString *t = GPStr(cmd);
    if ([t isEqual: @"help"] || [t hasPrefix: @"help "] || [t isEqual: @"?"]
        || [t hasPrefix: @"? "])
      {
        /* gnuplot's pager would read our pipe: use the help browser */
        NSRange r = [t rangeOfString: @" "];
        [[NSApp delegate] performSelector: @selector(showHelpTopic:)
                               withObject: r.location == NSNotFound ? @""
                                          : GPStr([t substringFromIndex: r.location])];
        return;
      }
  }
  if ([GPStr(cmd) hasPrefix: @"pause"])
    {
      [self appendConsole: @"(pause is not supported in the GUI console)\n"
                    color: [NSColor redColor]];
      return;
    }
  [engine runCommands: cmd kind: GPRequestCommand size: [self previewSize]
              context: @"console"];
}

- (void) consoleEnter: (id)sender
{
  NSString *cmd = [commandField stringValue];
  if (![GPStr(cmd) length])
    return;
  [history removeObject: cmd];
  [history addObject: cmd];
  historyPos = [history count];
  [commandField setStringValue: @""];
  [self runConsoleCommand: cmd];
}

- (BOOL) control: (NSControl *)c textView: (NSTextView *)tv doCommandBySelector: (SEL)sel
{
  if (c != commandField || [history count] == 0)
    return NO;
  if (sel == @selector(moveUp:))
    {
      if (historyPos > 0)
        historyPos--;
      [commandField setStringValue: [history objectAtIndex: historyPos]];
      return YES;
    }
  if (sel == @selector(moveDown:))
    {
      if (historyPos < (NSInteger)[history count] - 1)
        {
          historyPos++;
          [commandField setStringValue: [history objectAtIndex: historyPos]];
        }
      else
        {
          historyPos = [history count];
          [commandField setStringValue: @""];
        }
      return YES;
    }
  return NO;
}

/* ------------------------------------------------------------------ */
/* files                                                              */

- (BOOL) loadFile: (NSString *)p
{
  NSString *ext = [[p pathExtension] lowercaseString];
  ASSIGN(sourcePath, p);
  if ([ext isEqual: @"gpproj"])
    {
      NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile: p];
      if (d == nil || ![[d objectForKey: @"panels"] isKindOfClass: [NSArray class]])
        {
          GPAlert(@"Open", [NSString stringWithFormat: @"%@ is not a GnuPlotter document.", p]);
          return NO;
        }
      ASSIGN(doc, GPMutableDeepCopy(d));
      if (![doc objectForKey: @"datablocks"])
        [doc setObject: [NSMutableArray array] forKey: @"datablocks"];
      ASSIGN(path, p);
      /* relative data file names are relative to the project */
      if (![GPStr([doc objectForKey: @"cwd"]) length])
        [doc setObject: [p stringByDeletingLastPathComponent] forKey: @"cwd"];
    }
  else if ([ext isEqual: @"gp"] || [ext isEqual: @"plt"] || [ext isEqual: @"gnuplot"]
           || [ext isEqual: @"gpi"] || [ext isEqual: @"plot"] || [ext isEqual: @"gnu"])
    {
      NSString *s = [NSString stringWithContentsOfFile: p];
      if (s == nil)
        return NO;
      [doc setObject: s forKey: @"rawScript"];
      [doc setObject: @"1" forKey: @"useRaw"];
      [doc setObject: [p stringByDeletingLastPathComponent] forKey: @"cwd"];
      [tabs selectTabViewItemWithIdentifier: @"Script"];
    }
  else
    {
      /* treat as a data file */
      NSMutableDictionary *pn = [self panel];
      NSMutableDictionary *e = GPNewDataElement(p);
      [[pn objectForKey: @"elements"] removeAllObjects];
      [[pn objectForKey: @"elements"] addObject: e];
      if ([ext isEqual: @"csv"])
        [pn setObject: @"comma" forKey: @"df.sep"];
      else if ([ext isEqual: @"tsv"])
        [pn setObject: @"tab" forKey: @"df.sep"];
      [pn setObject: [p lastPathComponent] forKey: @"title"];
    }
  dirty = NO;
  [window setDocumentEdited: NO];
  return YES;
}

- (BOOL) writeToPath: (NSString *)p
{
  if (![[[p pathExtension] lowercaseString] isEqual: @"gpproj"])
    p = [p stringByAppendingPathExtension: @"gpproj"];
  if (![doc writeToFile: p atomically: YES])
    {
      GPAlert(@"Save", [NSString stringWithFormat: @"Could not write %@.", p]);
      return NO;
    }
  ASSIGN(path, p);
  dirty = NO;
  [window setDocumentEdited: NO];
  [self updateTitle];
  return YES;
}

- (void) saveDocument: (id)sender
{
  if (path == nil)
    [self saveDocumentAs: sender];
  else
    [self writeToPath: path];
}

- (void) saveDocumentAs: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  [sp setRequiredFileType: @"gpproj"];
  if ([sp runModalForDirectory: nil file: path ? [path lastPathComponent] : @"Untitled.gpproj"]
      == NSOKButton)
    [self writeToPath: [sp filename]];
}

- (void) saveGeneratedScript: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *name = path ? [[[path lastPathComponent] stringByDeletingPathExtension]
                            stringByAppendingPathExtension: @"gp"] : @"plot.gp";
  [sp setRequiredFileType: @"gp"];
  if ([sp runModalForDirectory: nil file: name] == NSOKButton)
    {
      NSString *s = [NSString stringWithFormat:
        @"# Generated by GnuPlotter\n"
        @"# Choose an output, e.g.:\n"
        @"#   set terminal pngcairo size 800,600; set output 'plot.png'\n\n%@",
        GPScriptForDocument(doc, nil)];
      [s writeToFile: [sp filename] atomically: YES];
    }
}

- (void) showGeneratedScript: (id)sender
{
  if (scriptPanel == nil)
    {
      NSView *v;
      scriptPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 560, 480)
                       styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                         backing: NSBackingStoreBuffered defer: NO];
      [scriptPanel setTitle: @"Generated gnuplot script"];
      [scriptPanel setReleasedWhenClosed: NO];
      v = [scriptPanel contentView];
      scriptView = GPTextArea(v, NSMakeRect(0, 0, 560, 480), NO, YES);
      [scriptPanel center];
    }
  [scriptView setString: GPScriptForDocument(doc, zoom)];
  [scriptPanel makeKeyAndOrderFront: nil];
}

/* ---------------- export / print ---------------- */

- (void) exportTermChanged: (id)sender
{
  [exportSize setStringValue: defaultSize([exportTerm titleOfSelectedItem])];
}

- (void) exportOK: (id)sender { [NSApp stopModalWithCode: NSOKButton]; }
- (void) exportCancel: (id)sender { [NSApp stopModalWithCode: NSCancelButton]; }

- (void) exportPlot: (id)sender
{
  NSArray *terms = [engine terminals];
  NSString *term, *file;
  NSSavePanel *sp;
  NSInteger code;

  if (exportPanel == nil)
    {
      GPFlippedView *v = [[[GPFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 420, 210)] autorelease];
      NSButton *ok;
      exportPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 420, 210)
                       styleMask: NSTitledWindowMask backing: NSBackingStoreBuffered defer: NO];
      [exportPanel setTitle: @"Export Plot"];
      [exportPanel setContentView: v];
      GPLabel(v, @"Terminal:", NSMakeRect(12, 15, 70, 18));
      exportTerm = GPPopup(v, [NSArray array], NSMakeRect(90, 12, 160, 24),
                           self, @selector(exportTermChanged:));
      exportSize = LF(v, nil, @"Size:", nil, 12, 46, 78, 120);
      GPSmallLabel(v, @"pixels, or 5in,3in / 12cm,8cm", NSMakeRect(216, 51, 190, 14));
      exportFont = LF(v, nil, @"Font:", nil, 12, 76, 78, 120);
      [exportFont setStringValue: @"Sans,12"];
      exportOpts = LF(v, nil, @"Options:", nil, 12, 106, 78, 316);
      [exportOpts setStringValue: @"enhanced"];
      GPSmallLabel(v, @"e.g. 'enhanced transparent', 'color solid', 'standalone', 'animate delay 10'",
                   NSMakeRect(12, 134, 400, 14));
      GPButton(v, @"Cancel", NSMakeRect(210, 172, 94, 26), self, @selector(exportCancel:));
      ok = GPButton(v, @"Export...", NSMakeRect(312, 172, 94, 26), self, @selector(exportOK:));
      [ok setKeyEquivalent: @"\r"];
    }
  if ([terms count] == 0)
    terms = [NSArray arrayWithObjects: @"pngcairo", @"png", @"pdfcairo", @"svg",
                     @"epscairo", @"postscript", @"jpeg", @"gif", nil];
  term = [exportTerm numberOfItems] ? [exportTerm titleOfSelectedItem] : @"pngcairo";
  [exportTerm removeAllItems];
  [exportTerm addItemsWithTitles: terms];
  if ([exportTerm indexOfItemWithTitle: term] >= 0)
    [exportTerm selectItemWithTitle: term];
  if (![[exportSize stringValue] length])
    [self exportTermChanged: nil];
  [exportPanel center];
  code = [NSApp runModalForWindow: exportPanel];
  [exportPanel orderOut: nil];
  if (code != NSOKButton)
    return;

  term = [exportTerm titleOfSelectedItem];
  sp = [NSSavePanel savePanel];
  [sp setRequiredFileType: defaultExtension(term)];
  if ([sp runModalForDirectory: nil
                          file: [(path ? [[path lastPathComponent] stringByDeletingPathExtension]
                                  : @"plot") stringByAppendingPathExtension: defaultExtension(term)]]
      != NSOKButton)
    return;
  file = [sp filename];

  [self exportToFile: file terminal: term size: GPStr([exportSize stringValue])
                font: GPStr([exportFont stringValue]) options: GPStr([exportOpts stringValue])];
}

- (void) exportToFile: (NSString *)file terminal: (NSString *)term size: (NSString *)size
                 font: (NSString *)font options: (NSString *)opts
{
  NSMutableString *cmd = [NSMutableString stringWithFormat: @"set terminal %@", term];
  if ([size length])
    [cmd appendFormat: @" size %@", size];
  if ([font length] && ![term isEqual: @"dumb"] && ![term isEqual: @"block"])
    [cmd appendFormat: @" font %@", GPQuote(font)];
  if ([opts length])
    [cmd appendFormat: @" %@", opts];
  [cmd appendFormat: @"\nset output %@\n%@\nunset output\n", GPSQuote(file),
     GPScriptForDocument(doc, zoom)];
  [self appendConsole: [NSString stringWithFormat: @"Exporting with terminal %@...\n", term]
                color: [NSColor darkGrayColor]];
  [engine runCommands: cmd kind: GPRequestExport size: NSZeroSize
              context: [NSDictionary dictionaryWithObjectsAndKeys:
                          @"export", @"kind", file, @"file", nil]];
}

- (void) printPlot: (id)sender
{
  [engine runCommands: GPScriptForDocument(doc, zoom) kind: GPRequestCommand
                 size: NSMakeSize(2000, 1500)
              context: [NSDictionary dictionaryWithObject: @"print" forKey: @"kind"]];
}

- (void) openInGnuplotWindow: (id)sender
{
  NSString *gp = [GPEngine interactiveGnuplotPath];
  NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                    [NSString stringWithFormat: @"GnuPlotter-%d.gp",
                              [[NSProcessInfo processInfo] processIdentifier]]];
  NSTask *t;
  if (gp == nil)
    {
      GPAlert(@"gnuplot", @"gnuplot was not found.");
      return;
    }
  [GPScriptForDocument(doc, zoom) writeToFile: tmp atomically: YES];
  t = [[NSTask new] autorelease];
  [t setLaunchPath: gp];
  [t setArguments: [NSArray arrayWithObjects: @"-persist", tmp, nil]];
  NS_DURING
    [t launch];
    [self appendConsole: [NSString stringWithFormat:
                            @"Opened in an interactive gnuplot window (%@).\n", gp]
                  color: [NSColor darkGrayColor]];
  NS_HANDLER
    GPAlert(@"gnuplot", [localException reason]);
  NS_ENDHANDLER
  if ([[engine terminals] count]
      && ![[engine terminals] containsObject: @"qt"]
      && ![[engine terminals] containsObject: @"x11"]
      && ![[engine terminals] containsObject: @"wxt"]
      && [gp isEqual: [GPEngine gnuplotPath]])
    [self appendConsole: @"Note: this gnuplot has no interactive (qt/wxt/x11) terminal; "
                         @"install gnuplot-qt or gnuplot-x11 for native windows.\n"
                  color: [NSColor redColor]];
}

- (void) restartGnuplot: (id)sender
{
  [engine restart];
  [self appendConsole: @"gnuplot restarted.\n" color: [NSColor darkGrayColor]];
}

- (void) interruptGnuplot: (id)sender
{
  [engine interrupt];
}

/* ------------------------------------------------------------------ */
/* window delegate                                                    */

- (void) layoutRootView
{
  NSRect cb = [[window contentView] bounds];
  float w = MAX(cb.size.width, 800), h = MAX(cb.size.height, 560);
  [rootView setFrame: NSMakeRect(0, cb.size.height - h, w, h)];
  [rootView setNeedsDisplay: YES];
}

- (void) windowDidResize: (NSNotification *)n
{
  [self layoutRootView];
}

- (BOOL) windowShouldClose: (id)sender
{
  if (dirty)
    {
      NSInteger r = NSRunAlertPanel(@"Close", @"Save changes to %@?", @"Save",
                                    @"Don't Save", @"Cancel",
                                    path ? [path lastPathComponent] : @"Untitled");
      if (r == NSAlertDefaultReturn)
        {
          [self saveDocument: nil];
          return !dirty;
        }
      if (r == NSAlertOtherReturn)
        return NO;
    }
  return YES;
}

- (void) windowWillClose: (NSNotification *)n
{
  [replotTimer invalidate];
  replotTimer = nil;
  [mpPanel orderOut: nil];
  [scriptPanel orderOut: nil];
  [engine stop];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: @"GPDocumentClosed" object: self];
}

@end
