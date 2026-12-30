#import "UMUI.h"

@implementation UMFlippedView
- (BOOL) isFlipped { return YES; }
@end

static NSTextField *makeText(NSView *p, NSString *s, NSRect r, NSFont *f)
{
  NSTextField *t = [[NSTextField alloc] initWithFrame: r];
  [t setStringValue: s ? s : @""];
  [t setEditable: NO];
  [t setSelectable: NO];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setFont: f];
  /* GNUstep hides text that does not fit: never make labels too narrow */
  if ([[t cell] cellSize].width > r.size.width)
    {
      r.size.width = ceil([[t cell] cellSize].width);
      [t setFrame: r];
    }
  [p addSubview: t];
  [t release];
  return t;
}

NSTextField *UMLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, [NSFont systemFontOfSize: 12]);
}

NSTextField *UMBoldLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, [NSFont boldSystemFontOfSize: 12]);
}

NSTextField *UMSmallLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, [NSFont systemFontOfSize: 10]);
}

NSTextField *UMWrapLabel(NSView *p, NSString *s, NSRect r)
{
  NSTextField *t = [[NSTextField alloc] initWithFrame: r];
  [t setStringValue: s ? s : @""];
  [t setEditable: NO];
  [t setSelectable: YES];
  [t setBezeled: NO];
  [t setBordered: NO];
  [t setDrawsBackground: NO];
  [t setFont: [NSFont systemFontOfSize: 11]];
  [[t cell] setWraps: YES];
  [[t cell] setLineBreakMode: NSLineBreakByWordWrapping];
  [p addSubview: t];
  [t release];
  return t;
}

NSTextField *UMField(NSView *p, NSString *s, NSRect r)
{
  NSTextField *t = [[NSTextField alloc] initWithFrame: r];
  [t setStringValue: s ? s : @""];
  [t setEditable: YES];
  [t setSelectable: YES];
  [t setBezeled: YES];
  [t setDrawsBackground: YES];
  [t setBackgroundColor: [NSColor textBackgroundColor]];
  [p addSubview: t];
  [t release];
  return t;
}

NSSecureTextField *UMSecureField(NSView *p, NSRect r)
{
  NSSecureTextField *t = [[NSSecureTextField alloc] initWithFrame: r];
  [t setEditable: YES];
  [t setBezeled: YES];
  [p addSubview: t];
  [t release];
  return t;
}

NSButton *UMButton(NSView *p, NSString *title, NSRect r, id target, SEL action)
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

NSButton *UMSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = UMButton(p, title, r, target, action);
  [b setButtonType: NSSwitchButton];
  if ([[b cell] cellSize].width > r.size.width)
    {
      r.size.width = ceil([[b cell] cellSize].width);
      [b setFrame: r];
    }
  return b;
}

NSPopUpButton *UMPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action)
{
  NSPopUpButton *b = [[NSPopUpButton alloc] initWithFrame: r pullsDown: NO];
  if (items)
    [b addItemsWithTitles: items];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  [b release];
  return b;
}

NSBox *UMBox(NSView *p, NSString *title, NSRect r)
{
  NSBox *b = [[NSBox alloc] initWithFrame: r];
  UMFlippedView *v;
  [b setTitle: title ? title : @""];
  [b setTitlePosition: title ? NSAtTop : NSNoTitle];
  [b setBorderType: NSGrooveBorder];
  [b setTitleFont: [NSFont boldSystemFontOfSize: 11]];
  v = [[UMFlippedView alloc] initWithFrame: [[b contentView] frame]];
  [b setContentView: v];
  [v release];
  [p addSubview: b];
  [b release];
  return b;
}

UMFlippedView *UMBoxContent(NSBox *b)
{
  return (UMFlippedView *)[b contentView];
}

NSFont *UMMonoFont(void)
{
  return [NSFont userFixedPitchFontOfSize: 11];
}

NSTextView *UMTextArea(NSView *p, NSRect r, BOOL editable, BOOL monospace)
{
  NSScrollView *sv = [[NSScrollView alloc] initWithFrame: r];
  NSSize cs;
  NSTextView *tv;
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: NO];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: UM_FILL];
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
  [tv setAllowsUndo: YES];
  if (monospace)
    [tv setFont: UMMonoFont()];
  [sv setDocumentView: tv];
  [p addSubview: sv];
  [tv release];
  [sv release];
  return tv;
}

NSTableView *UMTable(NSView *p, NSRect r, NSArray *columns, id dataSource)
{
  NSScrollView *sv = [[NSScrollView alloc] initWithFrame: r];
  NSTableView *tv;
  NSUInteger i;
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: UM_FILL];
  tv = [[NSTableView alloc] initWithFrame:
          NSMakeRect(0, 0, [sv contentSize].width, [sv contentSize].height)];
  for (i = 0; i + 2 < [columns count]; i += 3)
    {
      NSTableColumn *c;
      c = [[NSTableColumn alloc] initWithIdentifier: [columns objectAtIndex: i]];
      [[c headerCell] setStringValue: [columns objectAtIndex: i + 1]];
      [c setWidth: [[columns objectAtIndex: i + 2] floatValue]];
      [c setMinWidth: 20];
      [c setEditable: NO];
      [tv addTableColumn: c];
      [c release];
    }
  [tv setDataSource: dataSource];
  [tv setDelegate: dataSource];
  [tv setAllowsMultipleSelection: NO];
  [tv setAllowsEmptySelection: YES];
  [tv setAllowsColumnReordering: NO];
  [tv setAutoresizesAllColumnsToFit: NO];
  [sv setDocumentView: tv];
  [p addSubview: sv];
  [tv release];
  [sv release];
  return tv;
}

void UMMakeCheckColumn(NSTableView *t, NSString *identifier)
{
  NSTableColumn *c = [t tableColumnWithIdentifier: identifier];
  NSButtonCell *cell = [[NSButtonCell alloc] init];
  [cell setButtonType: NSSwitchButton];
  [cell setTitle: @""];
  [cell setImagePosition: NSImageOnly];
  [c setDataCell: cell];
  [c setEditable: YES];
  [cell release];
}

UMFlippedView *UMAddTab(NSTabView *tv, NSString *ident, NSString *label)
{
  NSTabViewItem *it = [[NSTabViewItem alloc] initWithIdentifier: ident];
  UMFlippedView *v = [[UMFlippedView alloc] initWithFrame: [tv contentRect]];
  [it setLabel: label];
  [it setView: v];
  [tv addTabViewItem: it];
  [v release];
  [it release];
  return v;
}

BOOL UMNoDialogs = NO;
NSString *UMLastAlert = nil;

void UMAlert(NSString *title, NSString *msg)
{
  if (UMNoDialogs)
    {
      ASSIGN(UMLastAlert, ([NSString stringWithFormat: @"%@: %@", title, msg]));
      NSLog(@"ALERT %@", UMLastAlert);
      return;
    }
  NSRunAlertPanel(title, @"%@", @"OK", nil, nil, msg ? msg : @"");
}

BOOL UMConfirm(NSString *title, NSString *msg, NSString *ok)
{
  if (UMNoDialogs)
    return YES;
  return NSRunAlertPanel(title, @"%@", ok, @"Cancel", nil, msg) == NSAlertDefaultReturn;
}

/* ---- password prompt ---- */

@interface UMModalTarget : NSObject
{
@public
  int result;
}
@end
@implementation UMModalTarget
- (void) ok: (id)s { result = 1; [NSApp stopModal]; }
- (void) cancel: (id)s { result = 0; [NSApp stopModal]; }
@end

NSString *UMAskPassword(NSString *title, NSString *message)
{
  if (UMNoDialogs)
    return nil;
  NSPanel *p = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 380, 150)
                                          styleMask: NSTitledWindowMask
                                            backing: NSBackingStoreBuffered
                                              defer: NO];
  UMFlippedView *v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 380, 150)] autorelease];
  UMModalTarget *t = [[UMModalTarget new] autorelease];
  NSSecureTextField *f;
  NSButton *ok;
  NSString *res = nil;
  [p setTitle: title];
  [p setContentView: v];
  UMWrapLabel(v, message, NSMakeRect(16, 12, 348, 48));
  UMLabel(v, @"Password:", NSMakeRect(16, 70, 80, 20));
  f = UMSecureField(v, NSMakeRect(100, 68, 264, 24));
  UMButton(v, @"Cancel", NSMakeRect(184, 110, 84, 26), t, @selector(cancel:));
  ok = UMButton(v, @"OK", NSMakeRect(280, 110, 84, 26), t, @selector(ok:));
  [ok setKeyEquivalent: @"\r"];
  [f setTarget: t];
  [f setAction: @selector(ok:)];
  [p center];
  [p makeKeyAndOrderFront: nil];
  [p makeFirstResponder: f];
  [NSApp runModalForWindow: p];
  if (t->result)
    res = [[[f stringValue] copy] autorelease];
  [f setStringValue: @""];
  [p orderOut: nil];
  [p close];
  return res;
}

NSString *UMAskString(NSString *title, NSString *message, NSString *initial)
{
  NSPanel *p = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 380, 140)
                                          styleMask: NSTitledWindowMask
                                            backing: NSBackingStoreBuffered
                                              defer: NO];
  UMFlippedView *v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 380, 140)] autorelease];
  UMModalTarget *t = [[UMModalTarget new] autorelease];
  NSTextField *f;
  NSButton *ok;
  NSString *res = nil;
  [p setTitle: title];
  [p setContentView: v];
  UMWrapLabel(v, message, NSMakeRect(16, 12, 348, 36));
  f = UMField(v, initial, NSMakeRect(16, 54, 348, 24));
  UMButton(v, @"Cancel", NSMakeRect(184, 100, 84, 26), t, @selector(cancel:));
  ok = UMButton(v, @"OK", NSMakeRect(280, 100, 84, 26), t, @selector(ok:));
  [ok setKeyEquivalent: @"\r"];
  [p center];
  [p makeKeyAndOrderFront: nil];
  [p makeFirstResponder: f];
  [NSApp runModalForWindow: p];
  if (t->result)
    res = [[[f stringValue] copy] autorelease];
  [p orderOut: nil];
  [p close];
  return res;
}

void UMShowText(NSString *title, NSString *text)
{
  if (UMNoDialogs)
    {
      ASSIGN(UMLastAlert, text);
      return;
    }
  NSPanel *p = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 620, 420)
                                          styleMask: NSTitledWindowMask | NSResizableWindowMask
                                            backing: NSBackingStoreBuffered
                                              defer: NO];
  UMFlippedView *v = [[[UMFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 620, 420)] autorelease];
  UMModalTarget *t = [[UMModalTarget new] autorelease];
  NSTextView *tv;
  NSButton *b;
  [p setTitle: title];
  [p setContentView: v];
  tv = UMTextArea(v, NSMakeRect(10, 10, 600, 360), NO, YES);
  [tv setString: text ? text : @""];
  b = UMButton(v, @"Close", NSMakeRect(526, 382, 84, 26), t, @selector(ok:));
  [b setAutoresizingMask: NSViewMinXMargin | UM_STICK_BOTTOM];
  [b setKeyEquivalent: @"\r"];
  [p center];
  [p makeKeyAndOrderFront: nil];
  [NSApp runModalForWindow: p];
  [p orderOut: nil];
  [p close];
}
