#import "SSOCRPanel.h"
#import "SSLanguages.h"
#import "SSOCR.h"
#import "SSUtil.h"

static SSOCRPanel *shared = nil;

static NSString *const kLangs = @"SSOCRLanguages";
static NSString *const kPSM = @"SSOCRPageSegMode";
static NSString *const kOEM = @"SSOCREngineMode";
static NSString *const kVars = @"SSOCRVariables";
static NSString *const kAuto = @"SSOCRAuto";

@interface SSOCRPanel (Private)
- (void) updateApt;
- (void) applyFilter;
@end

@implementation SSOCRPanel

+ (SSOCRPanel *) shared
{
  if (shared == nil)
    shared = [SSOCRPanel new];
  return shared;
}

- (NSArray *) languages
{
  NSArray *a = [[NSUserDefaults standardUserDefaults] arrayForKey: kLangs];
  return a ? a : [NSArray arrayWithObject: @"eng"];
}

- (void) setLanguages: (NSArray *)codes
{
  [[NSUserDefaults standardUserDefaults] setObject: codes forKey: kLangs];
  [table reloadData];
  [self updateApt];
}

- (BOOL) autoOCR
{
  return [[NSUserDefaults standardUserDefaults] boolForKey: kAuto];
}

- (void) setAutoOCR: (BOOL)f
{
  [[NSUserDefaults standardUserDefaults] setBool: f forKey: kAuto];
  [autoSwitch setState: f ? NSOnState : NSOffState];
}

- (NSDictionary *) settings
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *s = [NSMutableDictionary dictionary];
  [s setObject: [self languages] forKey: @"languages"];
  [s setObject: [NSNumber numberWithInt:
                  [d objectForKey: kPSM] ? [d integerForKey: kPSM] : 3]
        forKey: @"psm"];
  [s setObject: [NSNumber numberWithInt:
                  [d objectForKey: kOEM] ? [d integerForKey: kOEM] : 3]
        forKey: @"oem"];
  if ([d stringForKey: kVars])
    [s setObject: [d stringForKey: kVars] forKey: @"variables"];
  return s;
}

/* ------------------------------------------------------------------ */

- (void) applyFilter
{
  NSString *f = [[filter stringValue] lowercaseString];
  NSMutableArray *a = [NSMutableArray array];
  NSEnumerator *e = [[SSLanguages all] objectEnumerator];
  SSLanguage *l;
  NSArray *sel = [self languages];
  /* selected languages first, so they are easy to find */
  while ((l = [e nextObject]) != nil)
    if ([sel containsObject: [l code]])
      [a addObject: l];
  e = [[SSLanguages all] objectEnumerator];
  while ((l = [e nextObject]) != nil)
    {
      if ([sel containsObject: [l code]])
        continue;
      if ([f length] == 0
          || [[[l name] lowercaseString] rangeOfString: f].location != NSNotFound
          || [[[l code] lowercaseString] rangeOfString: f].location != NSNotFound)
        [a addObject: l];
    }
  ASSIGN(shown, a);
  [table reloadData];
}

- (void) updateApt
{
  NSString *cmd = [SSLanguages aptCommandForCodes: [self languages]];
  NSArray *inst = [SSLanguages installedCodes];
  [aptField setStringValue: cmd ? cmd : @""];
  [status setStringValue:
    [NSString stringWithFormat: @"%lu installed, %lu available.  Using: %@",
              (unsigned long)[inst count], (unsigned long)[[SSLanguages all] count],
              [[SSOCR languageString: [self settings]] length]
                ? [SSOCR languageString: [self settings]] : @"(none)"]];
}

- (void) languagesChanged: (NSNotification *)n
{
  [self applyFilter];
  [self updateApt];
}

- (void) filterChanged: (id)sender
{
  [self applyFilter];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  if ([n object] == filter)
    [self applyFilter];
}

- (void) toggleRow: (NSInteger)row
{
  NSMutableArray *sel;
  SSLanguage *l;
  if (row < 0 || row >= (NSInteger)[shown count])
    return;
  l = [shown objectAtIndex: row];
  sel = [NSMutableArray arrayWithArray: [self languages]];
  if ([sel containsObject: [l code]])
    [sel removeObject: [l code]];
  else
    [sel addObject: [l code]];
  [self setLanguages: sel];
}

- (void) doubleClicked: (id)sender
{
  [self toggleRow: [table clickedRow] >= 0 ? [table clickedRow] : [table selectedRow]];
}

- (void) toggleSelected: (id)sender
{
  [self toggleRow: [table selectedRow]];
}

- (void) copyApt: (id)sender
{
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
  [pb setString: [aptField stringValue] forType: NSStringPboardType];
}

- (void) refresh: (id)sender
{
  [SSLanguages refresh];
  [self languagesChanged: nil];
}

- (void) psmChanged: (id)sender
{
  [[NSUserDefaults standardUserDefaults]
    setInteger: [[sender selectedItem] tag] forKey: kPSM];
}

- (void) oemChanged: (id)sender
{
  [[NSUserDefaults standardUserDefaults]
    setInteger: [[sender selectedItem] tag] forKey: kOEM];
}

- (void) autoChanged: (id)sender
{
  [self setAutoOCR: [sender state] == NSOnState];
}

- (void) textDidChange: (NSNotification *)n
{
  [[NSUserDefaults standardUserDefaults]
    setObject: [[[vars string] copy] autorelease] forKey: kVars];
}

/* table */

- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
  return [shown count];
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)c
             row: (NSInteger)row
{
  SSLanguage *l = [shown objectAtIndex: row];
  NSString *ident = [c identifier];
  if ([ident isEqual: @"use"])
    return [NSNumber numberWithBool: [[self languages] containsObject: [l code]]];
  if ([ident isEqual: @"name"])
    return [l name];
  if ([ident isEqual: @"code"])
    return [l code];
  if ([l isInstalled])
    return @"installed";
  return [l package] ? [l package] : @"";
}

- (void) tableView: (NSTableView *)tv setObjectValue: (id)v
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  if ([[c identifier] isEqual: @"use"])
    [self toggleRow: row];
}

- (void) tableView: (NSTableView *)tv willDisplayCell: (id)cell
    forTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  SSLanguage *l = [shown objectAtIndex: row];
  if ([cell respondsToSelector: @selector(setTextColor:)])
    [cell setTextColor: [l isInstalled] ? [NSColor blackColor]
                                        : [NSColor darkGrayColor]];
}

- (BOOL) tableView: (NSTableView *)tv shouldEditTableColumn: (NSTableColumn *)c
               row: (NSInteger)row
{
  return [[c identifier] isEqual: @"use"];
}

/* ------------------------------------------------------------------ */

- (void) build
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  SSFlippedView *v = [[[SSFlippedView alloc]
                        initWithFrame: NSMakeRect(0, 0, 480, 560)] autorelease];
  NSTableColumn *use;
  NSButtonCell *bc;
  NSArray *psmNames;
  int i;

  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 480, 560)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                       backing: NSBackingStoreBuffered defer: YES];
  [panel setTitle: @"OCR"];
  [panel setContentView: v];
  [panel setHidesOnDeactivate: NO];
  [panel setFrameAutosaveName: @"SSOCRPanel"];

  SSLabel(v, [NSString stringWithFormat: @"Tesseract %@ - languages", [SSOCR tesseractVersion]],
          NSMakeRect(12, 10, 300, 18));
  SSSmallLabel(v, @"Find:", NSMakeRect(300, 13, 30, 14));
  filter = SSField(v, @"", NSMakeRect(332, 8, 136, 22));
  [filter setDelegate: (id)self];
  [filter setTarget: self];
  [filter setAction: @selector(filterChanged:)];

  table = SSTable(v, NSMakeRect(12, 36, 456, 236),
                  [NSArray arrayWithObjects:
                     @"use", @"Use", @"34",
                     @"name", @"Language", @"190",
                     @"code", @"Code", @"90",
                     @"status", @"Status", @"130", nil], self);
  use = [table tableColumnWithIdentifier: @"use"];
  bc = [[[NSButtonCell alloc] init] autorelease];
  [bc setButtonType: NSSwitchButton];
  [bc setTitle: @""];
  [use setDataCell: bc];
  [use setEditable: YES];
  [table setDoubleAction: @selector(doubleClicked:)];
  [table setTarget: self];

  SSButton(v, @"Use / Don't use", NSMakeRect(12, 278, 120, 24), self,
           @selector(toggleSelected:));
  SSButton(v, @"Refresh", NSMakeRect(138, 278, 80, 24), self, @selector(refresh:));
  status = SSSmallLabel(v, @"", NSMakeRect(224, 284, 244, 14));

  SSSmallLabel(v, @"Languages that are ticked but not installed are skipped. "
               @"To install them run (as root):", NSMakeRect(12, 310, 456, 14));
  aptField = SSField(v, @"", NSMakeRect(12, 328, 380, 22));
  [aptField setEditable: NO];
  SSButton(v, @"Copy", NSMakeRect(398, 327, 70, 24), self, @selector(copyApt:));

  SSLabel(v, @"Page layout:", NSMakeRect(12, 364, 90, 18));
  psmNames = [NSArray arrayWithObjects:
    @"0 Orientation and script only", @"1 Auto + orientation/script",
    @"2 Auto, no OCR", @"3 Fully automatic (default)",
    @"4 Single column", @"5 Single vertical block",
    @"6 Single block of text", @"7 Single line", @"8 Single word",
    @"9 Word in a circle", @"10 Single character", @"11 Sparse text",
    @"12 Sparse text + orientation", @"13 Raw line", nil];
  psm = SSPopup(v, psmNames, NSMakeRect(110, 360, 358, 24), self, @selector(psmChanged:));
  for (i = 0; i < (int)[psmNames count]; i++)
    [[psm itemAtIndex: i] setTag: i];
  [psm selectItemAtIndex: [d objectForKey: kPSM] ? [d integerForKey: kPSM] : 3];

  SSLabel(v, @"Engine:", NSMakeRect(12, 394, 90, 18));
  oem = SSPopup(v, [NSArray arrayWithObjects: @"0 Legacy only", @"1 LSTM neural net only",
                      @"2 Legacy + LSTM", @"3 Default (what is available)", nil],
                NSMakeRect(110, 390, 358, 24), self, @selector(oemChanged:));
  for (i = 0; i < 4; i++)
    [[oem itemAtIndex: i] setTag: i];
  [oem selectItemAtIndex: [d objectForKey: kOEM] ? [d integerForKey: kOEM] : 3];

  SSLabel(v, @"Tesseract variables (one \"name value\" per line):",
          NSMakeRect(12, 424, 456, 18));
  vars = SSTextArea(v, NSMakeRect(12, 444, 456, 60), YES, YES);
  [vars setString: [d stringForKey: kVars] ? [d stringForKey: kVars]
                   : @"# preserve_interword_spaces 1\n"];
  [vars setDelegate: self];

  autoSwitch = SSSwitch(v, @"OCR every new page automatically (after unpaper)",
                        NSMakeRect(12, 518, 456, 20), self, @selector(autoChanged:));
  [autoSwitch setState: [self autoOCR] ? NSOnState : NSOffState];

  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(languagesChanged:)
           name: SSLanguagesChangedNotification object: nil];
  [self applyFilter];
  [self updateApt];
  [panel center];
}

- (NSPanel *) panel
{
  if (panel == nil)
    [self build];
  return panel;
}

- (void) show: (id)sender
{
  [[self panel] makeKeyAndOrderFront: sender];
}

@end
