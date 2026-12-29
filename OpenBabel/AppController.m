/* AppController - main window of OpenBabel.app, a GNUstep front-end
   for Open Babel's obabel(1). */
#import "AppController.h"
#import "BabelRunner.h"
#include <unistd.h>

/* Check-box options on the "Options" box. */
typedef struct {
  NSString *title;
  NSString *flag;
} BabelOption;

static BabelOption optionTable[] = {
  { @"Add hydrogens (-h)",          @"-h" },
  { @"Delete hydrogens (-d)",       @"-d" },
  { @"Generate 2D coords",          @"--gen2D" },
  { @"Generate 3D coords",          @"--gen3D" },
  { @"Minimize energy",             @"--minimize" },
  { @"Canonical atom order",        @"--canonical" },
  { @"Remove duplicates",           @"--unique" },
  { @"Separate fragments",          @"--separate" },
  { @"Keep largest fragment (-r)",  @"-r" },
  { @"Neutralize charges",          @"--neutralize" },
  { @"Center coordinates (-c)",     @"-c" },
  { @"Continue on errors (-e)",     @"-e" },
};
#define OPTION_COUNT (sizeof(optionTable) / sizeof(optionTable[0]))

/* Output formats that cannot sensibly be shown as text. */
static BOOL isImageFormat(NSString *fmt)
{
  return [fmt isEqualToString: @"png"];
}

static NSString *AutoFormat = @"Auto (from file extension)";
static NSString *CtxRun = @"run";
static NSString *CtxDepict = @"depict";
static NSString *CtxHelp = @"help";

/* ------------------------------------------------------------------ */
/* Small view helpers                                                  */

static NSTextField *makeLabel(NSString *text, NSRect frame)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: frame] autorelease];
  [f setStringValue: text];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  /* GNUstep hides text that does not fit; never make labels too narrow */
  if ([[f cell] cellSize].width > frame.size.width)
    {
      frame.size.width = ceil([[f cell] cellSize].width);
      [f setFrame: frame];
    }
  return f;
}

static NSTextField *makeField(NSRect frame)
{
  NSTextField *f = [[[NSTextField alloc] initWithFrame: frame] autorelease];
  [f setEditable: YES];
  [f setBezeled: YES];
  return f;
}

static NSButton *makeButton(NSString *title, NSRect frame, id target,
                            SEL action)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: frame] autorelease];
  [b setTitle: title];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: action];
  return b;
}

static NSButton *makeCheck(NSString *title, NSRect frame, id target,
                           SEL action)
{
  NSButton *b = [[[NSButton alloc] initWithFrame: frame] autorelease];
  [b setButtonType: NSSwitchButton];
  [b setTitle: title];
  [b setTarget: target];
  [b setAction: action];
  return b;
}

static NSBox *makeBox(NSString *title, NSRect frame, NSView *parent)
{
  NSBox *b = [[[NSBox alloc] initWithFrame: frame] autorelease];
  [b setTitle: title];
  [b setTitlePosition: NSAtTop];
  [b setBorderType: NSGrooveBorder];
  [b setContentViewMargins: NSMakeSize(6, 4)];
  [b setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [parent addSubview: b];
  return b;
}

static NSScrollView *makeTextScroll(NSRect frame, BOOL editable,
                                    NSTextView **tvOut)
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: frame]
                       autorelease];
  NSSize cs;
  NSTextView *tv;

  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: NO];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  cs = [sv contentSize];
  tv = [[[NSTextView alloc] initWithFrame:
           NSMakeRect(0, 0, cs.width, cs.height)] autorelease];
  [tv setMinSize: NSMakeSize(0, cs.height)];
  [tv setMaxSize: NSMakeSize(1e7, 1e7)];
  [tv setVerticallyResizable: YES];
  [tv setHorizontallyResizable: NO];
  [tv setAutoresizingMask: NSViewWidthSizable];
  [[tv textContainer] setContainerSize: NSMakeSize(cs.width, 1e7)];
  [[tv textContainer] setWidthTracksTextView: YES];
  [tv setEditable: editable];
  [tv setRichText: NO];
  [tv setFont: [NSFont userFixedPitchFontOfSize: 0]];
  [sv setDocumentView: tv];
  *tvOut = tv;
  return sv;
}

/* Quote an argument for display as a shell command. */
static NSString *shellQuote(NSString *s)
{
  static NSCharacterSet *unsafe = nil;
  if (unsafe == nil)
    unsafe = [[[NSCharacterSet characterSetWithCharactersInString:
                 @"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
                 @"0123456789_-./=:,+@%"] invertedSet] retain];
  if ([s length] > 0 && [s rangeOfCharacterFromSet: unsafe].location
      == NSNotFound)
    return s;
  return [NSString stringWithFormat: @"'%@'",
                   [s stringByReplacingString: @"'"
                                   withString: @"'\\''"]];
}

/* Split a string into arguments, honouring '...', "..." and \x. */
static NSArray *splitArguments(NSString *s)
{
  NSMutableArray *out = [NSMutableArray array];
  NSMutableString *cur = [NSMutableString string];
  BOOL inArg = NO;
  unichar quote = 0;
  unsigned i, n = [s length];

  for (i = 0; i < n; i++)
    {
      unichar c = [s characterAtIndex: i];
      if (quote != 0)
        {
          if (c == quote)
            quote = 0;
          else if (c == '\\' && quote == '"' && i + 1 < n)
            [cur appendFormat: @"%C", [s characterAtIndex: ++i]];
          else
            [cur appendFormat: @"%C", c];
        }
      else if (c == '\'' || c == '"')
        {
          quote = c;
          inArg = YES;
        }
      else if (c == '\\' && i + 1 < n)
        {
          [cur appendFormat: @"%C", [s characterAtIndex: ++i]];
          inArg = YES;
        }
      else if (c == ' ' || c == '\t' || c == '\n')
        {
          if (inArg)
            {
              [out addObject: [[cur copy] autorelease]];
              [cur setString: @""];
              inArg = NO;
            }
        }
      else
        {
          [cur appendFormat: @"%C", c];
          inArg = YES;
        }
    }
  if (inArg)
    [out addObject: cur];
  return out;
}

static NSString *trimmed(NSString *s)
{
  return [s stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/* ------------------------------------------------------------------ */
@interface AppController (Private)
- (void) setStatus: (NSString *)s;
- (void) setInputFile: (NSString *)path;
- (void) sourceChanged: (id)sender;
- (NSArray *) argumentsWithInput: (NSString *)tempInput
                          output: (NSString *)outPath;
@end

@implementation AppController

- (id) init
{
  if ((self = [super init]) != nil)
    {
      readFormats = [NSMutableArray new];
      writeFormats = [NSMutableArray new];
      optionChecks = [NSMutableArray new];
      tempFiles = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  [readFormats release];
  [writeFormats release];
  [optionChecks release];
  [tempFiles release];
  [lastOutput release];
  [lastOutputFormat release];
  [window release];
  [super dealloc];
}

/* ---------------------------- formats ----------------------------- */

- (void) loadFormats
{
  NSString *list = [BabelRunner runSync:
                      [NSArray arrayWithObjects: @"-L", @"formats", nil]];
  NSEnumerator *e = [[list componentsSeparatedByString: @"\n"]
                      objectEnumerator];
  NSString *line;

  while ((line = [e nextObject]) != nil)
    {
      NSRange r = [line rangeOfString: @" -- "];
      NSString *code, *desc;
      BOOL readOnly, writeOnly;
      NSArray *entry;

      if (r.location == NSNotFound)
        continue;
      code = trimmed([line substringToIndex: r.location]);
      desc = trimmed([line substringFromIndex: NSMaxRange(r)]);
      readOnly = [desc hasSuffix: @"[Read-only]"];
      writeOnly = [desc hasSuffix: @"[Write-only]"];
      if (readOnly || writeOnly)
        desc = trimmed([desc substringToIndex: [desc length] - 12]);
      entry = [NSArray arrayWithObjects: code, desc, nil];
      if (!writeOnly)
        [readFormats addObject: entry];
      if (!readOnly)
        [writeFormats addObject: entry];
    }
}

- (void) fillPopUp: (NSPopUpButton *)p with: (NSArray *)formats
{
  NSEnumerator *e = [formats objectEnumerator];
  NSArray *f;
  while ((f = [e nextObject]) != nil)
    {
      [p addItemWithTitle: [NSString stringWithFormat: @"%@  -  %@",
                                     [f objectAtIndex: 0],
                                     [f objectAtIndex: 1]]];
      [[p lastItem] setRepresentedObject: [f objectAtIndex: 0]];
    }
}

- (BOOL) selectFormat: (NSString *)code inPopUp: (NSPopUpButton *)p
{
  int i, n = [p numberOfItems];
  for (i = 0; i < n; i++)
    if ([[[p itemAtIndex: i] representedObject] isEqual: code])
      {
        [p selectItemAtIndex: i];
        return YES;
      }
  return NO;
}

/* nil means "auto". */
- (NSString *) inputFormat
{
  return [[inputFormatPopUp selectedItem] representedObject];
}

- (NSString *) outputFormat
{
  NSString *f = [[outputFormatPopUp selectedItem] representedObject];
  return f ? f : @"smi";
}

- (BOOL) textMode
{
  return [sourceMatrix selectedColumn] == 1;
}

/* ----------------------------- menus ------------------------------ */

- (void) buildMenu
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"OpenBabel"] autorelease];
  NSMenu *m;
  NSMenuItem *item;

  [main addItemWithTitle: @"Info..."
                  action: @selector(orderFrontStandardInfoPanel:)
           keyEquivalent: @""];

  item = [main addItemWithTitle: @"File" action: NULL keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"File"] autorelease];
  [[m addItemWithTitle: @"Open Input..." action: @selector(openDocument:)
         keyEquivalent: @"o"] setTarget: self];
  [[m addItemWithTitle: @"Choose Output File..."
                action: @selector(chooseOutput:)
         keyEquivalent: @""] setTarget: self];
  [[m addItemWithTitle: @"Save Output As..." action: @selector(saveOutput:)
         keyEquivalent: @"s"] setTarget: self];
  [main setSubmenu: m forItem: item];

  item = [main addItemWithTitle: @"Edit" action: NULL keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"Edit"] autorelease];
  [m addItemWithTitle: @"Cut" action: @selector(cut:) keyEquivalent: @"x"];
  [m addItemWithTitle: @"Copy" action: @selector(copy:) keyEquivalent: @"c"];
  [m addItemWithTitle: @"Paste" action: @selector(paste:)
        keyEquivalent: @"v"];
  [m addItemWithTitle: @"Select All" action: @selector(selectAll:)
        keyEquivalent: @"a"];
  [[m addItemWithTitle: @"Copy Command Line" action: @selector(copyCommand:)
         keyEquivalent: @""] setTarget: self];
  [main setSubmenu: m forItem: item];

  item = [main addItemWithTitle: @"Convert" action: NULL keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"Convert"] autorelease];
  [[m addItemWithTitle: @"Run" action: @selector(run:)
         keyEquivalent: @"r"] setTarget: self];
  [[m addItemWithTitle: @"Stop" action: @selector(stop:)
         keyEquivalent: @"."] setTarget: self];
  [[m addItemWithTitle: @"Depict Input" action: @selector(depict:)
         keyEquivalent: @"d"] setTarget: self];
  [[m addItemWithTitle: @"Input Format Help" action: @selector(formatHelp:)
         keyEquivalent: @""] setTarget: self];
  [[m itemAtIndex: [m numberOfItems] - 1] setTag: 1];
  [[m addItemWithTitle: @"Output Format Help" action: @selector(formatHelp:)
         keyEquivalent: @""] setTarget: self];
  [main setSubmenu: m forItem: item];

  item = [main addItemWithTitle: @"Windows" action: NULL keyEquivalent: @""];
  m = [[[NSMenu alloc] initWithTitle: @"Windows"] autorelease];
  [m addItemWithTitle: @"Arrange In Front"
               action: @selector(arrangeInFront:) keyEquivalent: @""];
  [m addItemWithTitle: @"Miniaturize Window"
               action: @selector(performMiniaturize:) keyEquivalent: @"m"];
  [m addItemWithTitle: @"Close Window"
               action: @selector(performClose:) keyEquivalent: @"w"];
  [main setSubmenu: m forItem: item];
  [NSApp setWindowsMenu: m];

  [main addItemWithTitle: @"Hide" action: @selector(hide:)
           keyEquivalent: @"h"];
  [main addItemWithTitle: @"Quit" action: @selector(terminate:)
           keyEquivalent: @"q"];
  [NSApp setMainMenu: main];
}

/* ----------------------------- window ----------------------------- */

- (void) buildInputBox: (NSView *)cv
{
  NSBox *box = makeBox(@"Input", NSMakeRect(10, 640, 780, 150), cv);
  NSView *v = [box contentView];
  float W = NSWidth([v bounds]), H = NSHeight([v bounds]);
  NSButtonCell *proto = [[NSButtonCell new] autorelease];
  NSScrollView *sv;

  [v addSubview: makeLabel(@"Source:", NSMakeRect(0, H - 26, 56, 20))];
  [proto setButtonType: NSRadioButton];
  sourceMatrix = [[[NSMatrix alloc] initWithFrame:
                     NSMakeRect(60, H - 26, 150, 20)
                                             mode: NSRadioModeMatrix
                                        prototype: proto
                                     numberOfRows: 1
                                  numberOfColumns: 2] autorelease];
  [sourceMatrix setCellSize: NSMakeSize(75, 20)];
  [[sourceMatrix cellAtRow: 0 column: 0] setTitle: @"File"];
  [[sourceMatrix cellAtRow: 0 column: 1] setTitle: @"Text"];
  [sourceMatrix setTarget: self];
  [sourceMatrix setAction: @selector(sourceChanged:)];
  [v addSubview: sourceMatrix];

  [v addSubview: makeLabel(@"Format:", NSMakeRect(240, H - 26, 52, 20))];
  inputFormatPopUp = [[[NSPopUpButton alloc] initWithFrame:
                         NSMakeRect(296, H - 28, W - 296, 24)
                                                 pullsDown: NO]
                       autorelease];
  [inputFormatPopUp addItemWithTitle: AutoFormat];
  [self fillPopUp: inputFormatPopUp with: readFormats];
  [inputFormatPopUp setTarget: self];
  [inputFormatPopUp setAction: @selector(optionsChanged:)];
  [inputFormatPopUp setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: inputFormatPopUp];

  [v addSubview: makeLabel(@"File:", NSMakeRect(0, H - 56, 56, 20))];
  inputPathField = makeField(NSMakeRect(60, H - 57, W - 60 - 108, 22));
  [inputPathField setDelegate: self];
  [inputPathField setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: inputPathField];
  browseButton = makeButton(@"Browse...",
                            NSMakeRect(W - 100, H - 58, 100, 24),
                            self, @selector(browseInput:));
  [browseButton setAutoresizingMask: NSViewMinXMargin];
  [v addSubview: browseButton];

  [v addSubview: makeLabel(@"Text:", NSMakeRect(0, H - 84, 56, 20))];
  sv = makeTextScroll(NSMakeRect(60, 0, W - 60, H - 64), YES,
                      &inputTextView);
  [inputTextView setDelegate: self];
  [inputTextView setString: @"c1ccccc1C(=O)O benzoic acid\n"
                 @"CC(=O)Oc1ccccc1C(=O)O aspirin\n"];
  [v addSubview: sv];
}

- (void) buildOutputBox: (NSView *)cv
{
  NSBox *box = makeBox(@"Output", NSMakeRect(10, 545, 780, 90), cv);
  NSView *v = [box contentView];
  float W = NSWidth([v bounds]), H = NSHeight([v bounds]);

  [v addSubview: makeLabel(@"Format:", NSMakeRect(0, H - 26, 56, 20))];
  outputFormatPopUp = [[[NSPopUpButton alloc] initWithFrame:
                          NSMakeRect(60, H - 28, 400, 24)
                                                  pullsDown: NO]
                        autorelease];
  [self fillPopUp: outputFormatPopUp with: writeFormats];
  [outputFormatPopUp setTarget: self];
  [outputFormatPopUp setAction: @selector(outputFormatChanged:)];
  [v addSubview: outputFormatPopUp];

  splitCheck = makeCheck(@"One file per molecule (-m)",
                         NSMakeRect(480, H - 26, 220, 20),
                         self, @selector(optionsChanged:));
  [v addSubview: splitCheck];

  toFileCheck = makeCheck(@"Write to file:",
                          NSMakeRect(0, H - 56, 112, 20),
                          self, @selector(optionsChanged:));
  [v addSubview: toFileCheck];
  outputPathField = makeField(NSMakeRect(118, H - 57, W - 118 - 108, 22));
  [outputPathField setDelegate: self];
  [outputPathField setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: outputPathField];
  chooseButton = makeButton(@"Choose...",
                            NSMakeRect(W - 100, H - 58, 100, 24),
                            self, @selector(chooseOutput:));
  [chooseButton setAutoresizingMask: NSViewMinXMargin];
  [v addSubview: chooseButton];
}

- (void) buildOptionsBox: (NSView *)cv
{
  NSBox *box = makeBox(@"Options", NSMakeRect(10, 375, 780, 165), cv);
  NSView *v = [box contentView];
  float W = NSWidth([v bounds]), H = NSHeight([v bounds]);
  float colW = floor(W / 4);
  unsigned i;
  float x;

  for (i = 0; i < OPTION_COUNT; i++)
    {
      NSButton *b = makeCheck(optionTable[i].title,
                              NSMakeRect((i % 4) * colW,
                                         H - 24 - (i / 4) * 22,
                                         colW - 4, 20),
                              self, @selector(optionsChanged:));
      [b setTag: i];
      [optionChecks addObject: b];
      [v addSubview: b];
    }

  x = 0;
  phCheck = makeCheck(@"pH (-p):", NSMakeRect(x, H - 100, 80, 20),
                      self, @selector(optionsChanged:));
  [v addSubview: phCheck];
  phField = makeField(NSMakeRect(x + 84, H - 101, 46, 22));
  [phField setStringValue: @"7.4"];
  [phField setDelegate: self];
  [v addSubview: phField];

  x = 150;
  [v addSubview: makeLabel(@"First:", NSMakeRect(x, H - 100, 38, 20))];
  firstField = makeField(NSMakeRect(x + 40, H - 101, 50, 22));
  [firstField setDelegate: self];
  [v addSubview: firstField];
  x += 104;
  [v addSubview: makeLabel(@"Last:", NSMakeRect(x, H - 100, 36, 20))];
  lastField = makeField(NSMakeRect(x + 38, H - 101, 50, 22));
  [lastField setDelegate: self];
  [v addSubview: lastField];
  x += 104;
  [v addSubview: makeLabel(@"Title:", NSMakeRect(x, H - 100, 36, 20))];
  titleField = makeField(NSMakeRect(x + 38, H - 101, 120, 22));
  [titleField setDelegate: self];
  [v addSubview: titleField];
  x += 172;
  [v addSubview: makeLabel(@"SMARTS (-s):",
                           NSMakeRect(x, H - 100, 86, 20))];
  smartsField = makeField(NSMakeRect(x + 90, H - 101, W - x - 90, 22));
  [smartsField setDelegate: self];
  [smartsField setAutoresizingMask: NSViewWidthSizable];
  [v addSubview: smartsField];

  [v addSubview: makeLabel(@"Extra arguments:",
                           NSMakeRect(0, H - 130, 110, 20))];
  extraField = makeField(NSMakeRect(114, H - 131, W - 114, 22));
  [extraField setDelegate: self];
  [extraField setAutoresizingMask: NSViewWidthSizable];
  [extraField setToolTip: @"Any further obabel options, e.g. "
              @"--append \"MW logP\" -xb --filter \"MW<300\""];
  [v addSubview: extraField];
}

- (NSView *) addTab: (NSString *)label
{
  NSTabViewItem *item = [[[NSTabViewItem alloc] initWithIdentifier: label]
                          autorelease];
  NSRect r = [tabView contentRect];
  NSView *v = [[[NSView alloc] initWithFrame:
                 NSMakeRect(0, 0, NSWidth(r), NSHeight(r))] autorelease];
  [v setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [item setLabel: label];
  [item setView: v];
  [tabView addTabViewItem: item];
  return v;
}

- (void) buildWindow
{
  NSView *cv, *v;
  NSRect r;
  NSScrollView *sv;
  NSButton *copyButton;

  window = [[NSWindow alloc]
             initWithContentRect: NSMakeRect(100, 100, 800, 800)
                       styleMask: (NSTitledWindowMask | NSClosableWindowMask
                                   | NSMiniaturizableWindowMask
                                   | NSResizableWindowMask)
                         backing: NSBackingStoreBuffered
                           defer: NO];
  [window setTitle: @"Open Babel"];
  [window setMinSize: NSMakeSize(780, 640)];
  [window setFrameAutosaveName: @"OpenBabelMainWindow"];
  cv = [window contentView];

  [self buildInputBox: cv];
  [self buildOutputBox: cv];
  [self buildOptionsBox: cv];

  /* command line row */
  v = makeLabel(@"Command:", NSMakeRect(10, 344, 66, 20));
  [v setAutoresizingMask: NSViewMinYMargin];
  [cv addSubview: v];
  commandField = makeField(NSMakeRect(80, 343, 600, 22));
  [commandField setEditable: NO];
  [commandField setSelectable: YES];
  [commandField setFont: [NSFont userFixedPitchFontOfSize: 0]];
  [commandField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [cv addSubview: commandField];
  copyButton = makeButton(@"Copy", NSMakeRect(690, 342, 100, 24),
                          self, @selector(copyCommand:));
  [copyButton setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [cv addSubview: copyButton];

  /* action buttons */
  runButton = makeButton(@"Convert", NSMakeRect(10, 308, 110, 26),
                         self, @selector(run:));
  [runButton setKeyEquivalent: @"\r"];
  depictButton = makeButton(@"Depict Input", NSMakeRect(126, 308, 110, 26),
                            self, @selector(depict:));
  helpButton = makeButton(@"Format Help", NSMakeRect(242, 308, 110, 26),
                          self, @selector(formatHelp:));
  v = makeButton(@"Stop", NSMakeRect(358, 308, 80, 26),
                 self, @selector(stop:));
  [runButton setAutoresizingMask: NSViewMinYMargin];
  [depictButton setAutoresizingMask: NSViewMinYMargin];
  [helpButton setAutoresizingMask: NSViewMinYMargin];
  [v setAutoresizingMask: NSViewMinYMargin];
  [cv addSubview: runButton];
  [cv addSubview: depictButton];
  [cv addSubview: helpButton];
  [cv addSubview: v];

  /* results */
  tabView = [[[NSTabView alloc] initWithFrame:
                NSMakeRect(10, 30, 780, 272)] autorelease];
  [tabView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [cv addSubview: tabView];

  v = [self addTab: @"Output"];
  r = [v bounds];
  sv = makeTextScroll(r, NO, &outputTextView);
  [outputTextView setSelectable: YES];
  [v addSubview: sv];

  v = [self addTab: @"Messages"];
  sv = makeTextScroll([v bounds], NO, &messagesTextView);
  [messagesTextView setSelectable: YES];
  [v addSubview: sv];

  v = [self addTab: @"Depiction"];
  imageView = [[[NSImageView alloc] initWithFrame: [v bounds]]
                autorelease];
  [imageView setImageScaling: NSScaleProportionally];
  [imageView setImageFrameStyle: NSImageFrameGrayBezel];
  [imageView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [v addSubview: imageView];

  statusField = makeLabel(@"", NSMakeRect(10, 6, 780, 20));
  [statusField setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [cv addSubview: statusField];
}

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSString *s;

  [self buildMenu];
  if ([BabelRunner obabelPath] != nil)
    [self loadFormats];
  [self buildWindow];

  s = [ud stringForKey: @"OutputFormat"];
  if (s == nil || ![self selectFormat: s inPopUp: outputFormatPopUp])
    [self selectFormat: @"sdf" inPopUp: outputFormatPopUp];
  s = [ud stringForKey: @"InputFormat"];
  if (s != nil)
    [self selectFormat: s inPopUp: inputFormatPopUp];
  [sourceMatrix selectCellAtRow: 0 column: [ud boolForKey: @"TextMode"]];
  [self sourceChanged: nil];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSString *path = [BabelRunner obabelPath];

  [window makeKeyAndOrderFront: self];
  if (path == nil)
    {
      [self setStatus: @"obabel not found in PATH"];
      NSRunAlertPanel(@"Open Babel not found",
                      @"The obabel program could not be found. Install "
                      @"Open Babel (e.g. 'apt install openbabel') and "
                      @"restart OpenBabel.", @"OK", nil, nil);
      [runButton setEnabled: NO];
      [depictButton setEnabled: NO];
      [helpButton setEnabled: NO];
      return;
    }
  [self setStatus: [NSString stringWithFormat: @"%@ - %@",
                             path,
                             trimmed([BabelRunner runSync:
                                        [NSArray arrayWithObject: @"-V"]])]];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  [self setInputFile: file];
  return YES;
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)a
{
  return YES;
}

- (void) applicationWillTerminate: (NSNotification *)n
{
  NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSEnumerator *e = [tempFiles objectEnumerator];
  NSString *f;

  [ud setObject: [self outputFormat] forKey: @"OutputFormat"];
  if ([self inputFormat] != nil)
    [ud setObject: [self inputFormat] forKey: @"InputFormat"];
  else
    [ud removeObjectForKey: @"InputFormat"];
  [ud setBool: [self textMode] forKey: @"TextMode"];
  [ud synchronize];
  [self stop: nil];
  while ((f = [e nextObject]) != nil)
    [fm removeFileAtPath: f handler: nil];
}

/* --------------------------- state sync --------------------------- */

- (void) setStatus: (NSString *)s
{
  [statusField setStringValue: s ? s : @""];
}

- (void) appendMessage: (NSString *)s
{
  NSTextStorage *ts = [messagesTextView textStorage];
  NSDictionary *attrs = [NSDictionary dictionaryWithObject:
                                        [NSFont userFixedPitchFontOfSize: 0]
                                                    forKey: NSFontAttributeName];
  NSAttributedString *as = [[[NSAttributedString alloc]
                              initWithString: s attributes: attrs]
                             autorelease];
  [ts appendAttributedString: as];
  [messagesTextView scrollRangeToVisible: NSMakeRange([ts length], 0)];
}

- (void) setInputFile: (NSString *)path
{
  [inputPathField setStringValue: path];
  [sourceMatrix selectCellAtRow: 0 column: 0];
  [self sourceChanged: nil];
}

- (void) sourceChanged: (id)sender
{
  BOOL text = [self textMode];
  [inputPathField setEnabled: !text];
  [browseButton setEnabled: !text];
  [inputTextView setEditable: text];
  [inputTextView setTextColor: text ? [NSColor textColor]
                                    : [NSColor disabledControlTextColor]];
  [self optionsChanged: sender];
}

- (void) outputFormatChanged: (id)sender
{
  /* keep the output file's extension in step with the format */
  NSString *path = trimmed([outputPathField stringValue]);
  if ([path length] > 0)
    {
      NSString *base = [path stringByDeletingPathExtension];
      [outputPathField setStringValue:
                         [base stringByAppendingPathExtension:
                                 [self outputFormat]]];
    }
  [self optionsChanged: sender];
}

- (void) optionsChanged: (id)sender
{
  BOOL toFile = [toFileCheck state] == NSOnState;
  NSArray *args;
  NSMutableArray *shown;
  NSEnumerator *e;
  NSString *a;

  [outputPathField setEnabled: toFile];
  [chooseButton setEnabled: toFile];
  [splitCheck setEnabled: toFile];
  [phField setEnabled: [phCheck state] == NSOnState];

  args = [self argumentsWithInput: nil output: nil];
  shown = [NSMutableArray arrayWithObject: @"obabel"];
  e = [args objectEnumerator];
  while ((a = [e nextObject]) != nil)
    [shown addObject: shellQuote(a)];
  [commandField setStringValue: [shown componentsJoinedByString: @" "]];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  [self optionsChanged: [n object]];
}

- (void) textDidChange: (NSNotification *)n
{
  [self optionsChanged: [n object]];
}

/* ------------------------ argument building ----------------------- */

- (NSString *) inputText
{
  return [inputTextView string];
}

/* Is the typed text a single SMILES line that can be passed with -: ? */
- (BOOL) canUseInlineSmiles
{
  NSString *fmt = [self inputFormat];
  NSString *t = trimmed([self inputText]);
  return (fmt == nil || [fmt isEqualToString: @"smi"]
          || [fmt isEqualToString: @"smiles"])
    && [t length] > 0
    && [t rangeOfString: @"\n"].location == NSNotFound;
}

/* Arguments describing the input.  If tempInput is non-nil it is the
   path of a file holding the typed text. */
- (NSMutableArray *) inputArgumentsWithTemp: (NSString *)tempInput
{
  NSMutableArray *args = [NSMutableArray array];
  NSString *fmt = [self inputFormat];

  if ([self textMode])
    {
      if ([self canUseInlineSmiles])
        {
          [args addObject: [@"-:" stringByAppendingString:
                                    trimmed([self inputText])]];
        }
      else
        {
          [args addObject: [@"-i" stringByAppendingString:
                                    fmt ? fmt : @"smi"]];
          [args addObject: tempInput ? tempInput : @"<typed-text>"];
        }
    }
  else
    {
      if (fmt != nil)
        [args addObject: [@"-i" stringByAppendingString: fmt]];
      NSString *p = trimmed([inputPathField stringValue]);
      [args addObject: [p length] ? p : @"<input-file>"];
    }
  return args;
}

- (void) addSelectionArgs: (NSMutableArray *)args
{
  NSString *s;
  s = trimmed([firstField stringValue]);
  if ([s length] > 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"-f", s, nil]];
  s = trimmed([lastField stringValue]);
  if ([s length] > 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"-l", s, nil]];
}

/* Full argument list.  tempInput: file for typed text (nil = show a
   placeholder); outPath: overrides the output destination. */
- (NSArray *) argumentsWithInput: (NSString *)tempInput
                          output: (NSString *)outPath
{
  NSMutableArray *args = [self inputArgumentsWithTemp: tempInput];
  NSString *fmt = [self outputFormat];
  NSString *s;
  NSEnumerator *e;
  NSButton *b;

  [args addObject: [@"-o" stringByAppendingString: fmt]];
  if (outPath != nil)
    {
      [args addObject: [@"-O" stringByAppendingString: outPath]];
    }
  else if ([toFileCheck state] == NSOnState)
    {
      s = trimmed([outputPathField stringValue]);
      [args addObject: [@"-O" stringByAppendingString: s]];
      if ([splitCheck state] == NSOnState)
        [args addObject: @"-m"];
    }

  e = [optionChecks objectEnumerator];
  while ((b = [e nextObject]) != nil)
    if ([b state] == NSOnState)
      [args addObject: optionTable[[b tag]].flag];

  if ([phCheck state] == NSOnState)
    {
      s = trimmed([phField stringValue]);
      [args addObject: @"-p"];
      [args addObject: [s length] ? s : @"7.4"];
    }
  [self addSelectionArgs: args];
  s = [titleField stringValue];
  if ([s length] > 0)
    [args addObjectsFromArray:
            [NSArray arrayWithObjects: @"--title", s, nil]];
  s = trimmed([smartsField stringValue]);
  if ([s length] > 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"-s", s, nil]];
  [args addObjectsFromArray: splitArguments([extraField stringValue])];
  return args;
}

- (NSString *) tempFileWithExtension: (NSString *)ext
{
  static unsigned counter = 0;
  NSString *p = [NSTemporaryDirectory() stringByAppendingPathComponent:
                   [NSString stringWithFormat: @"obabel-gui-%d-%u.%@",
                             (int)getpid(), ++counter, ext]];
  [tempFiles addObject: p];
  return p;
}

/* Writes typed text to a temp file if needed; returns nil on success,
   or an error message. */
- (NSString *) prepareInput: (NSString **)tempOut
{
  *tempOut = nil;
  if ([self textMode])
    {
      if ([trimmed([self inputText]) length] == 0)
        return @"Type some input (e.g. a SMILES string) first.";
      if (![self canUseInlineSmiles])
        {
          NSString *fmt = [self inputFormat];
          NSString *p = [self tempFileWithExtension: fmt ? fmt : @"smi"];
          if (![[self inputText] writeToFile: p atomically: YES])
            return @"Could not write a temporary input file.";
          *tempOut = p;
        }
    }
  else
    {
      NSString *p = trimmed([inputPathField stringValue]);
      if ([p length] == 0)
        return @"Choose an input file first.";
      if (![[NSFileManager defaultManager] fileExistsAtPath:
                                             [p stringByExpandingTildeInPath]])
        return [NSString stringWithFormat: @"Input file %@ does not exist.",
                         p];
    }
  return nil;
}

/* ---------------------------- running ----------------------------- */

- (void) setRunning: (BOOL)running
{
  [runButton setEnabled: !running];
  [depictButton setEnabled: !running];
  [helpButton setEnabled: !running];
}

- (void) startJob: (NSArray *)args context: (NSDictionary *)ctx
{
  NSMutableArray *shown = [NSMutableArray arrayWithObject: @"obabel"];
  NSEnumerator *e = [args objectEnumerator];
  NSString *a;

  while ((a = [e nextObject]) != nil)
    [shown addObject: shellQuote(a)];
  [self appendMessage: [NSString stringWithFormat: @"$ %@\n",
                                 [shown componentsJoinedByString: @" "]]];
  [self setStatus: @"Running obabel..."];
  [self setRunning: YES];
  currentJob = [BabelRunner run: args target: self
                       selector: @selector(jobFinished:) context: ctx];
}

- (BOOL) checkReady
{
  if (currentJob != nil)
    return NO;
  if ([BabelRunner obabelPath] == nil)
    {
      NSRunAlertPanel(@"OpenBabel", @"obabel was not found.", @"OK", nil, nil);
      return NO;
    }
  return YES;
}

- (void) run: (id)sender
{
  NSString *err, *temp = nil, *outPath = nil, *fmt = [self outputFormat];
  NSMutableDictionary *ctx;

  if (![self checkReady])
    return;
  if ((err = [self prepareInput: &temp]) != nil)
    {
      NSRunAlertPanel(@"OpenBabel", @"%@", @"OK", nil, nil, err);
      return;
    }
  ctx = [NSMutableDictionary dictionaryWithObject: CtxRun forKey: @"kind"];
  [ctx setObject: fmt forKey: @"format"];
  if ([toFileCheck state] == NSOnState)
    {
      NSString *p = trimmed([outputPathField stringValue]);
      if ([p length] == 0)
        {
          NSRunAlertPanel(@"OpenBabel", @"Choose an output file, or untick "
                          @"\"Write to file\" to see the result here.",
                          @"OK", nil, nil);
          return;
        }
      if ([[NSFileManager defaultManager] fileExistsAtPath:
                                            [p stringByExpandingTildeInPath]]
          && NSRunAlertPanel(@"OpenBabel", @"%@ already exists. Replace it?",
                             @"Replace", @"Cancel", nil, p)
             != NSAlertDefaultReturn)
        return;
      [ctx setObject: p forKey: @"file"];
    }
  else if (isImageFormat(fmt))
    {
      outPath = [self tempFileWithExtension: fmt];
      [ctx setObject: outPath forKey: @"image"];
    }
  [self startJob: [self argumentsWithInput: temp output: outPath]
         context: ctx];
}

- (void) depict: (id)sender
{
  NSString *err, *temp = nil, *png;
  NSMutableArray *args;

  if (![self checkReady])
    return;
  if ((err = [self prepareInput: &temp]) != nil)
    {
      NSRunAlertPanel(@"OpenBabel", @"%@", @"OK", nil, nil, err);
      return;
    }
  png = [self tempFileWithExtension: @"png"];
  args = [self inputArgumentsWithTemp: temp];
  [self addSelectionArgs: args];
  if ([trimmed([lastField stringValue]) length] == 0)
    [args addObjectsFromArray: [NSArray arrayWithObjects: @"-l", @"24", nil]];
  [args addObject: @"-opng"];
  [args addObject: [@"-O" stringByAppendingString: png]];
  [args addObject: @"-xp"];
  [args addObject: @"800"];
  [self startJob: args
         context: [NSDictionary dictionaryWithObjectsAndKeys:
                                  CtxDepict, @"kind", png, @"image", nil]];
}

- (void) formatHelp: (id)sender
{
  NSString *fmt = ([sender tag] == 1) ? [self inputFormat]
                                      : [self outputFormat];
  if (fmt == nil)
    {
      NSString *p = trimmed([inputPathField stringValue]);
      fmt = [[p pathExtension] lowercaseString];
      if ([self textMode] || [fmt length] == 0)
        fmt = @"smi";
    }
  if (![self checkReady])
    return;
  [self startJob: [NSArray arrayWithObject: [@"-H" stringByAppendingString:
                                                       fmt]]
         context: [NSDictionary dictionaryWithObject: CtxHelp
                                              forKey: @"kind"]];
}

- (void) stop: (id)sender
{
  if (currentJob != nil)
    [BabelRunner cancel: currentJob];
}

/* The last non-empty line of obabel's stderr ("N molecules converted"). */
static NSString *lastLine(NSString *s)
{
  NSArray *lines = [trimmed(s) componentsSeparatedByString: @"\n"];
  return [lines count] ? trimmed([lines lastObject]) : @"";
}

- (void) showImage: (NSString *)path
{
  NSImage *img = [[[NSImage alloc] initWithContentsOfFile: path]
                   autorelease];
  [imageView setImage: img];
  if (img != nil)
    [tabView selectTabViewItemWithIdentifier: @"Depiction"];
}

- (void) jobFinished: (NSDictionary *)result
{
  NSDictionary *ctx = [result objectForKey: OBContextKey];
  NSString *kind = [ctx objectForKey: @"kind"];
  NSData *outData = [result objectForKey: OBStdoutKey];
  NSString *errText = [result objectForKey: OBStderrKey];
  int status = [[result objectForKey: OBStatusKey] intValue];
  NSString *outText;
  NSString *summary = lastLine(errText);
  BOOL failed = (status != 0);

  currentJob = nil;
  [self setRunning: NO];

  outText = [[[NSString alloc] initWithData: outData
                                   encoding: NSUTF8StringEncoding]
              autorelease];
  if (outText == nil)
    outText = [[[NSString alloc] initWithData: outData
                                     encoding: NSISOLatin1StringEncoding]
                autorelease];

  if ([kind isEqual: CtxHelp])
    {
      [self appendMessage: outText];
      [self appendMessage: errText];
      [self appendMessage: @"\n"];
      [tabView selectTabViewItemWithIdentifier: @"Messages"];
      [self setStatus: @"Format help shown in Messages"];
      return;
    }

  if ([errText length] > 0)
    [self appendMessage: errText];
  if (status != 0)
    [self appendMessage: [NSString stringWithFormat:
                                     @"(obabel exited with status %d)\n",
                                   status]];
  [self appendMessage: @"\n"];
  if ([summary hasPrefix: @"0 molecule"])
    failed = YES;

  if ([ctx objectForKey: @"image"] != nil)
    {
      [self showImage: [ctx objectForKey: @"image"]];
      if ([kind isEqual: CtxRun])
        {
          ASSIGN(lastOutput, [NSData dataWithContentsOfFile:
                                       [ctx objectForKey: @"image"]]);
          ASSIGN(lastOutputFormat, [ctx objectForKey: @"format"]);
        }
    }
  else if ([ctx objectForKey: @"file"] != nil)
    {
      if (!failed)
        summary = [NSString stringWithFormat: @"%@ - written to %@",
                            summary, [ctx objectForKey: @"file"]];
    }
  else
    {
      [outputTextView setString: outText ? outText : @""];
      ASSIGN(lastOutput, outData);
      ASSIGN(lastOutputFormat, [ctx objectForKey: @"format"]);
      if ([outData length] > 0)
        [tabView selectTabViewItemWithIdentifier: @"Output"];
    }

  if (failed)
    [tabView selectTabViewItemWithIdentifier: @"Messages"];
  [self setStatus: [summary length] ? summary
                 : (failed ? @"obabel failed" : @"Done")];
}

/* ------------------------- file handling -------------------------- */

- (void) openDocument: (id)sender
{
  [self browseInput: sender];
}

- (void) browseInput: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSString *cur = trimmed([inputPathField stringValue]);

  [op setTitle: @"Choose Input File"];
  [op setAllowsMultipleSelection: NO];
  [op setCanChooseDirectories: NO];
  if ([op runModalForDirectory: ([cur length]
                                 ? [cur stringByDeletingLastPathComponent]
                                 : nil)
                          file: nil types: nil] == NSOKButton)
    [self setInputFile: [op filename]];
}

- (void) chooseOutput: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *cur = trimmed([outputPathField stringValue]);
  NSString *name;

  if ([cur length] > 0)
    name = [cur lastPathComponent];
  else
    {
      NSString *in = trimmed([inputPathField stringValue]);
      name = [([in length] && ![self textMode]
               ? [[in lastPathComponent] stringByDeletingPathExtension]
               : @"output")
               stringByAppendingPathExtension: [self outputFormat]];
    }
  [sp setTitle: @"Output File"];
  if ([sp runModalForDirectory: ([cur length]
                                 ? [cur stringByDeletingLastPathComponent]
                                 : nil)
                          file: name] == NSOKButton)
    {
      NSString *ext = [[[sp filename] pathExtension] lowercaseString];
      [outputPathField setStringValue: [sp filename]];
      [toFileCheck setState: NSOnState];
      if ([ext length] > 0)
        [self selectFormat: ext inPopUp: outputFormatPopUp];
      [self optionsChanged: sender];
    }
}

- (void) saveOutput: (id)sender
{
  NSSavePanel *sp;
  NSData *data = lastOutput;

  if ([data length] == 0)
    {
      NSRunAlertPanel(@"OpenBabel", @"There is no output to save yet.",
                      @"OK", nil, nil);
      return;
    }
  /* the text view may have been edited; save what is shown */
  if (!isImageFormat(lastOutputFormat))
    data = [[outputTextView string] dataUsingEncoding: NSUTF8StringEncoding];
  sp = [NSSavePanel savePanel];
  [sp setTitle: @"Save Output"];
  if ([sp runModalForDirectory: nil
                          file: [@"output" stringByAppendingPathExtension:
                                             lastOutputFormat]]
      == NSOKButton)
    {
      if (![data writeToFile: [sp filename] atomically: YES])
        NSRunAlertPanel(@"OpenBabel", @"Could not write %@.", @"OK", nil, nil,
                        [sp filename]);
      else
        [self setStatus: [NSString stringWithFormat: @"Saved %@",
                                   [sp filename]]];
    }
}

- (void) copyCommand: (id)sender
{
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType]
             owner: nil];
  [pb setString: [commandField stringValue] forType: NSStringPboardType];
  [self setStatus: @"Command line copied"];
}

@end
