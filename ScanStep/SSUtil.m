#import "SSUtil.h"

@implementation SSFlippedView
- (BOOL) isFlipped { return YES; }
@end

static NSTextField *makeText(NSView *p, NSString *s, NSRect r, float size)
{
  NSTextField *t = [[NSTextField alloc] initWithFrame: r];
  [t setStringValue: s ? s : @""];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: size]];
  /* GNUstep hides text that does not fit; never make labels too narrow */
  if ([[t cell] cellSize].width > r.size.width)
    {
      r.size.width = ceil([[t cell] cellSize].width);
      [t setFrame: r];
    }
  [p addSubview: t];
  [t release];
  return t;
}

NSTextField *SSLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, 12);
}

NSTextField *SSSmallLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, 10);
}

NSTextField *SSField(NSView *p, NSString *s, NSRect r)
{
  NSTextField *t = [[NSTextField alloc] initWithFrame: r];
  [t setStringValue: s ? s : @""];
  [t setEditable: YES];
  [t setSelectable: YES];
  [t setBezeled: YES];
  [t setDrawsBackground: YES];
  [t setBackgroundColor: [NSColor whiteColor]];
  [p addSubview: t];
  [t release];
  return t;
}

NSBox *SSBox(NSView *p, NSString *title, NSRect r)
{
  NSBox *b = [[NSBox alloc] initWithFrame: r];
  [b setTitle: title ? title : @""];
  [b setTitlePosition: title ? NSAtTop : NSNoTitle];
  [b setBorderType: NSGrooveBorder];
  [b setTitleFont: [NSFont boldSystemFontOfSize: 11]];
  [p addSubview: b];
  [b release];
  return b;
}

NSButton *SSButton(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = [[NSButton alloc] initWithFrame: r];
  [b setTitle: title];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  [b release];
  return b;
}

NSButton *SSSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = SSButton(p, title, r, target, action);
  [b setButtonType: NSSwitchButton];
  if ([[b cell] cellSize].width > r.size.width)
    {
      r.size.width = ceil([[b cell] cellSize].width);
      [b setFrame: r];
    }
  return b;
}

NSPopUpButton *SSPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action)
{
  NSPopUpButton *b = [[NSPopUpButton alloc] initWithFrame: r pullsDown: NO];
  [b addItemsWithTitles: items];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  [b release];
  return b;
}

NSSlider *SSSlider(NSView *p, NSRect r, double min, double max, double val,
                   id target, SEL action)
{
  NSSlider *s = [[NSSlider alloc] initWithFrame: r];
  [s setMinValue: min];
  [s setMaxValue: max];
  [s setDoubleValue: val];
  [s setContinuous: YES];
  [s setTarget: target];
  [s setAction: action];
  [p addSubview: s];
  [s release];
  return s;
}

NSColorWell *SSColorWell(NSView *p, NSRect r, id target, SEL action)
{
  NSColorWell *w = [[NSColorWell alloc] initWithFrame: r];
  [w setColor: [NSColor blackColor]];
  [w setTarget: target];
  [w setAction: action];
  [p addSubview: w];
  [w release];
  return w;
}

NSTextView *SSTextArea(NSView *p, NSRect r, BOOL editable, BOOL monospace)
{
  NSScrollView *sv = [[NSScrollView alloc] initWithFrame: r];
  NSSize cs;
  NSTextView *tv;
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: NO];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  cs = [sv contentSize];
  tv = [[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)];
  [tv setMinSize: NSMakeSize(0, cs.height)];
  [tv setMaxSize: NSMakeSize(1e7, 1e7)];
  [tv setVerticallyResizable: YES];
  [tv setHorizontallyResizable: NO];
  [tv setAutoresizingMask: NSViewWidthSizable];
  [[tv textContainer] setContainerSize: NSMakeSize(cs.width, 1e7)];
  [[tv textContainer] setWidthTracksTextView: YES];
  [tv setEditable: editable];
  [tv setSelectable: YES];
  [tv setRichText: NO];
  if (monospace)
    [tv setFont: [NSFont userFixedPitchFontOfSize: 11]];
  [sv setDocumentView: tv];
  [p addSubview: sv];
  [tv release];
  [sv release];
  return tv;
}

NSTableView *SSTable(NSView *p, NSRect r, NSArray *columns, id dataSource)
{
  NSScrollView *sv = [[NSScrollView alloc] initWithFrame: r];
  NSTableView *tv;
  NSUInteger i;
  [sv setHasVerticalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  tv = [[NSTableView alloc] initWithFrame:
          NSMakeRect(0, 0, [sv contentSize].width, [sv contentSize].height)];
  for (i = 0; i + 2 < [columns count]; i += 3)
    {
      NSTableColumn *c;
      c =[[NSTableColumn alloc] initWithIdentifier: [columns objectAtIndex: i]];
      [[c headerCell] setStringValue: [columns objectAtIndex: i + 1]];
      [c setWidth: [[columns objectAtIndex: i + 2] floatValue]];
      [c setEditable: NO];
      [tv addTableColumn: c];
      [c release];
    }
  [tv setDataSource: dataSource];
  [tv setDelegate: dataSource];
  [tv setAllowsMultipleSelection: NO];
  [tv setAllowsEmptySelection: YES];
  [sv setDocumentView: tv];
  [p addSubview: sv];
  [tv release];
  [sv release];
  return tv;
}

NSScrollView *SSScrollingPage(NSRect frame, float contentHeight,
                              SSFlippedView **content)
{
  NSScrollView *sv = [[NSScrollView alloc] initWithFrame: frame];
  SSFlippedView *v;
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: NO];
  [sv setBorderType: NSNoBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  v = [[SSFlippedView alloc] initWithFrame:
         NSMakeRect(0, 0, [sv contentSize].width, contentHeight)];
  [sv setDocumentView: v];
  [v release];
  if (content)
    *content = v;
  return [sv autorelease];
}

NSString *SSHexFromColor(NSColor *c)
{
  CGFloat r, g, b, a;
  c = [c colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  if (c == nil)
    return @"#000000";
  [c getRed: &r green: &g blue: &b alpha: &a];
  return [NSString stringWithFormat: @"#%02x%02x%02x",
                   (int)lrint(r * 255), (int)lrint(g * 255), (int)lrint(b * 255)];
}

NSColor *SSColorFromHex(NSString *s)
{
  unsigned int v = 0;
  if ([s hasPrefix: @"#"] && [s length] >= 7)
    {
      NSScanner *sc = [NSScanner scannerWithString: [s substringWithRange: NSMakeRange(1, 6)]];
      [sc scanHexInt: &v];
    }
  return [NSColor colorWithCalibratedRed: ((v >> 16) & 255) / 255.0
                                   green: ((v >> 8) & 255) / 255.0
                                    blue: (v & 255) / 255.0
                                   alpha: 1.0];
}

BOOL SSBool(id v)
{
  if (v == nil)
    return NO;
  if ([v isKindOfClass: [NSNumber class]])
    return [v boolValue];
  if ([v isKindOfClass: [NSString class]])
    return [v isEqualToString: @"1"] || [v caseInsensitiveCompare: @"YES"] == NSOrderedSame;
  return NO;
}

NSString *SSStr(id v)
{
  if (v == nil || ![v isKindOfClass: [NSString class]])
    return @"";
  return [v stringByTrimmingCharactersInSet:
              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

NSString *SSQuote(NSString *s)
{
  NSMutableString *m = [NSMutableString stringWithString: s ? s : @""];
  /* escape double quotes that are not already escaped */
  NSUInteger i;
  for (i = 0; i < [m length]; i++)
    {
      unichar c = [m characterAtIndex: i];
      if (c == '"' && (i == 0 || [m characterAtIndex: i - 1] != '\\'))
        {
          [m insertString: @"\\" atIndex: i];
          i++;
        }
    }
  return [NSString stringWithFormat: @"\"%@\"", m];
}

NSString *SSSQuote(NSString *s)
{
  NSString *e = [s ? s : @"" stringByReplacingOccurrencesOfString: @"'"
                                                         withString: @"''"];
  return [NSString stringWithFormat: @"'%@'", e];
}

void SSAlert(NSString *title, NSString *msg)
{
  NSRunAlertPanel(title, @"%@", @"OK", nil, nil, msg);
}

/* ------------------------------------------------------------------ */

@interface SSAskTarget : NSObject
- (void) ok: (id)sender;
- (void) cancel: (id)sender;
@end
@implementation SSAskTarget
- (void) ok: (id)sender { [NSApp stopModalWithCode: NSOKButton]; }
- (void) cancel: (id)sender { [NSApp stopModalWithCode: NSCancelButton]; }
@end

NSString *SSAskString(NSString *title, NSString *message, NSString *initial)
{
  NSPanel *p = [[NSPanel alloc]
    initWithContentRect: NSMakeRect(0, 0, 380, 130)
              styleMask: NSTitledWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  SSFlippedView *v = [[[SSFlippedView alloc]
                        initWithFrame: NSMakeRect(0, 0, 380, 130)] autorelease];
  SSAskTarget *t = [[SSAskTarget new] autorelease];
  NSTextField *f;
  NSButton *ok;
  NSInteger code;
  NSString *result = nil;

  [p setContentView: v];
  [p setTitle: title];
  SSLabel(v, message, NSMakeRect(12, 10, 356, 34));
  f = SSField(v, initial, NSMakeRect(12, 50, 356, 24));
  SSButton(v, @"Cancel", NSMakeRect(176, 92, 90, 26), t, @selector(cancel:));
  ok = SSButton(v, @"OK", NSMakeRect(278, 92, 90, 26), t, @selector(ok:));
  [ok setKeyEquivalent: @"\r"];
  [p center];
  [p makeFirstResponder: f];
  code = [NSApp runModalForWindow: p];
  if (code == NSOKButton)
    result = [[[f stringValue] copy] autorelease];
  [p orderOut: nil];
  [p release];
  return result;
}

/* ------------------------------------------------------------------ */

@implementation SSBinder

- (id) initWithDelegate: (id)d
{
  if ((self = [super init]) != nil)
    {
      controls = [NSMutableArray new];
      keys = [NSMutableArray new];
      delegate = d;
      prefix = @"";
    }
  return self;
}

- (void) dealloc
{
  [controls release];
  [keys release];
  [prefix release];
  [super dealloc];
}

- (id) bind: (id)control key: (NSString *)key
{
  [controls addObject: control];
  [keys addObject: key];
  if ([control isKindOfClass: [NSTextView class]])
    [control setDelegate: self];
  else if ([control isKindOfClass: [NSTextField class]])
    {
      [control setDelegate: self];
      [control setTarget: self];
      [control setAction: @selector(controlChanged:)];
    }
  else
    {
      [control setTarget: self];
      [control setAction: @selector(controlChanged:)];
    }
  return control;
}

- (void) setDictionary: (NSMutableDictionary *)d prefix: (NSString *)p
{
  dict = d;
  ASSIGN(prefix, p ? p : @"");
  [self reload];
}

- (NSMutableDictionary *) dictionary { return dict; }
- (NSString *) prefix { return prefix; }

- (NSString *) fullKey: (NSString *)k
{
  return [prefix stringByAppendingString: k];
}

- (id) controlForKey: (NSString *)key
{
  NSUInteger i = [keys indexOfObject: key];
  return i == NSNotFound ? nil : [controls objectAtIndex: i];
}

- (void) reload
{
  NSUInteger i;
  loading = YES;
  for (i = 0; i < [controls count]; i++)
    {
      id c = [controls objectAtIndex: i];
      NSString *v = [dict objectForKey: [self fullKey: [keys objectAtIndex: i]]];
      if (v == nil)
        v = @"";
      if ([c isKindOfClass: [NSTextView class]])
        [c setString: v];
      else if ([c isKindOfClass: [NSTextField class]])
        {
          /* do not disturb a field the user is typing in */
          if (!([c currentEditor] && [[c stringValue] isEqual: v]))
            [c setStringValue: v];
        }
      else if ([c isKindOfClass: [NSPopUpButton class]])
        {
          if ([v length] == 0 || [c indexOfItemWithTitle: v] < 0)
            [c selectItemAtIndex: 0];
          else
            [c selectItemWithTitle: v];
        }
      else if ([c isKindOfClass: [NSColorWell class]])
        [c setColor: SSColorFromHex([v length] ? v : @"#000000")];
      else if ([c isKindOfClass: [NSSlider class]])
        {
          if ([v length])
            [c setDoubleValue: [v doubleValue]];
        }
      else if ([c isKindOfClass: [NSButton class]])
        [c setState: SSBool(v) ? NSOnState : NSOffState];
    }
  loading = NO;
}

- (void) setEnabled: (BOOL)flag
{
  NSEnumerator *e = [controls objectEnumerator];
  id c;
  while ((c = [e nextObject]) != nil)
    {
      if ([c isKindOfClass: [NSTextView class]])
        [c setEditable: flag];
      else if ([c respondsToSelector: @selector(setEnabled:)])
        [c setEnabled: flag];
    }
}

- (void) store: (id)c
{
  NSUInteger i = [controls indexOfObjectIdenticalTo: c];
  NSString *v = nil, *key;
  if (i == NSNotFound || dict == nil || loading)
    return;
  key = [keys objectAtIndex: i];
  if ([c isKindOfClass: [NSTextView class]])
    v = [[[c string] copy] autorelease];
  else if ([c isKindOfClass: [NSTextField class]])
    v = [c stringValue];
  else if ([c isKindOfClass: [NSPopUpButton class]])
    v = [c indexOfSelectedItem] <= 0 ? @"" : [c titleOfSelectedItem];
  else if ([c isKindOfClass: [NSColorWell class]])
    v = SSHexFromColor([c color]);
  else if ([c isKindOfClass: [NSSlider class]])
    v = [NSString stringWithFormat: @"%g", rint([c doubleValue] * 10) / 10.0];
  else if ([c isKindOfClass: [NSButton class]])
    v = [c state] == NSOnState ? @"1" : @"";
  if (v == nil)
    v = @"";
  [dict setObject: v forKey: [self fullKey: key]];
  [delegate binderDidChange: self key: key];
}

- (void) controlChanged: (id)sender
{
  [self store: sender];
}

- (void) controlTextDidChange: (NSNotification *)n
{
  [self store: [n object]];
}

- (void) textDidChange: (NSNotification *)n
{
  [self store: [n object]];
}

@end
