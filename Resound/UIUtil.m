#import "UIUtil.h"

@implementation FlippedView
- (BOOL) isFlipped { return YES; }
@end

NSPanel *RSMakePanel(NSString *title, NSSize size, FlippedView **content)
{
  NSPanel *p = [[NSPanel alloc]
    initWithContentRect: NSMakeRect(100, 100, size.width, size.height)
              styleMask: NSTitledWindowMask | NSClosableWindowMask
                backing: NSBackingStoreBuffered
                  defer: YES];
  FlippedView *v = [[FlippedView alloc]
    initWithFrame: NSMakeRect(0, 0, size.width, size.height)];
  [p setTitle: title];
  [p setContentView: v];
  [p setReleasedWhenClosed: NO];
  [p setHidesOnDeactivate: YES];
  [v release];
  if (content)
    *content = v;
  return p;
}

NSWindow *RSMakeWindow(NSString *title, NSRect frame, unsigned int style)
{
  NSWindow *w = [[NSWindow alloc] initWithContentRect: frame
                                            styleMask: style
                                              backing: NSBackingStoreBuffered
                                                defer: YES];
  [w setTitle: title];
  [w setReleasedWhenClosed: NO];
  return w;
}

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
  [p addSubview: t];
  [t release];
  return t;
}

NSTextField *RSLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, 12);
}

NSTextField *RSSmallLabel(NSView *p, NSString *s, NSRect r)
{
  return makeText(p, s, r, 9);
}

NSTextField *RSField(NSView *p, NSString *s, NSRect r)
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

NSTextField *RSReadOnlyField(NSView *p, NSString *s, NSRect r)
{
  NSTextField *t = RSField(p, s, r);
  [t setEditable: NO];
  [t setSelectable: YES];
  [t setBackgroundColor: [NSColor controlBackgroundColor]];
  return t;
}

NSBox *RSBox(NSView *p, NSString *title, NSRect r)
{
  NSBox *b = [[NSBox alloc] initWithFrame: r];
  [b setTitle: title ? title : @""];
  [b setTitlePosition: title ? NSAtTop : NSNoTitle];
  [b setBorderType: NSGrooveBorder];
  [b setTitleFont: [NSFont boldSystemFontOfSize: 12]];
  [p addSubview: b];
  [b release];
  return b;
}

NSButton *RSButton(NSView *p, NSString *title, NSRect r, id target, SEL action)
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

NSButton *RSSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = RSButton(p, title, r, target, action);
  [b setButtonType: NSSwitchButton];
  return b;
}

NSButton *RSRadio(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = RSButton(p, title, r, target, action);
  [b setButtonType: NSRadioButton];
  return b;
}

NSPopUpButton *RSPopup(NSView *p, NSArray *items, NSRect r, id target, SEL action)
{
  NSPopUpButton *b = [[NSPopUpButton alloc] initWithFrame: r pullsDown: NO];
  [b addItemsWithTitles: items];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  [b release];
  return b;
}

NSSlider *RSSlider(NSView *p, NSRect r, double min, double max, double val,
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

/* NeXT style radio images, drawn in code so we do not depend on the
 * theme's common_RadioOn/Off images (broken on some installations). */
static NSImage *radioImage(BOOL on)
{
  NSImage *img = [[NSImage alloc] initWithSize: NSMakeSize(16, 16)];
  NSBezierPath *p;
  [img lockFocus];
  [[NSColor clearColor] set];
  NSRectFill(NSMakeRect(0, 0, 16, 16));
  /* bezel: dark upper-left, white lower-right */
  p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(1.5, 1.5, 13, 13)];
  [[NSColor whiteColor] set];
  [p fill];
  p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(1.5, 2.5, 12, 12)];
  [[NSColor darkGrayColor] set];
  [p fill];
  p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(3, 3, 10, 10)];
  [[NSColor colorWithCalibratedWhite: on ? 0.95 : 0.75 alpha: 1] set];
  [p fill];
  if (on)
    {
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(5, 5, 6, 6)];
      [[NSColor blackColor] set];
      [p fill];
    }
  [img unlockFocus];
  return [img autorelease];
}

NSMatrix *RSRadioMatrix(NSView *p, NSArray *titles, NSRect r, id target,
                        SEL action)
{
  NSButtonCell *proto = [[NSButtonCell new] autorelease];
  NSMatrix *m;
  NSUInteger i, n = [titles count];
  static NSImage *off = nil, *on = nil;
  if (off == nil)
    {
      off = [radioImage(NO) retain];
      on = [radioImage(YES) retain];
    }
  [proto setButtonType: NSRadioButton];
  [proto setImage: off];
  [proto setAlternateImage: on];
  m = [[NSMatrix alloc] initWithFrame: r mode: NSRadioModeMatrix
                            prototype: proto numberOfRows: n numberOfColumns: 1];
  [m setCellSize: NSMakeSize(r.size.width, r.size.height / n)];
  [m setIntercellSpacing: NSZeroSize];
  [m setDrawsBackground: NO];
  for (i = 0; i < n; i++)
    [[m cellAtRow: i column: 0] setTitle: [titles objectAtIndex: i]];
  [m setTarget: target];
  [m setAction: action];
  [p addSubview: m];
  [m release];
  return m;
}

void RSSelectRadio(NSArray *group, NSInteger idx)
{
  NSUInteger i;
  for (i = 0; i < [group count]; i++)
    [[group objectAtIndex: i] setState: (NSInteger)i == idx ? NSOnState : NSOffState];
}

NSInteger RSSelectedRadio(NSArray *group)
{
  NSUInteger i;
  for (i = 0; i < [group count]; i++)
    if ([[group objectAtIndex: i] state] == NSOnState)
      return i;
  return 0;
}

/* ------------------------------------------------------------------ */

@interface RSModalTarget : NSObject
{
@public
  NSPanel *panel;
}
- (void) ok: (id)sender;
- (void) cancel: (id)sender;
@end

@implementation RSModalTarget
- (void) ok: (id)sender
{
  [NSApp stopModalWithCode: NSOKButton];
}
- (void) cancel: (id)sender
{
  [NSApp stopModalWithCode: NSCancelButton];
}
@end

BOOL RSRunParameterPanel(NSString *title, NSString *message,
                         NSArray *labels, double *values, int count)
{
  FlippedView *v;
  float h = 70 + count * 30 + 40;
  NSPanel *p = RSMakePanel(title, NSMakeSize(320, h), &v);
  RSModalTarget *t = [RSModalTarget new];
  NSMutableArray *fields = [NSMutableArray array];
  NSButton *ok;
  NSInteger code;
  int i;

  RSLabel(v, message, NSMakeRect(12, 10, 296, 40));
  for (i = 0; i < count; i++)
    {
      NSTextField *f;
      RSLabel(v, [labels objectAtIndex: i], NSMakeRect(12, 58 + i * 30, 150, 20));
      f = RSField(v, [NSString stringWithFormat: @"%g", values[i]],
                  NSMakeRect(170, 56 + i * 30, 136, 22));
      [fields addObject: f];
    }
  RSButton(v, @"Cancel", NSMakeRect(118, h - 36, 90, 26), t, @selector(cancel:));
  ok = RSButton(v, @"OK", NSMakeRect(216, h - 36, 90, 26), t, @selector(ok:));
  [ok setKeyEquivalent: @"\r"];
  [p setHidesOnDeactivate: NO];
  [p center];
  if (count > 0)
    [p makeFirstResponder: [fields objectAtIndex: 0]];
  code = [NSApp runModalForWindow: p];
  if (code == NSOKButton)
    for (i = 0; i < count; i++)
      values[i] = [[fields objectAtIndex: i] doubleValue];
  [p orderOut: nil];
  [p release];
  [t release];
  return code == NSOKButton;
}

NSString *RSFormatSeconds(double secs)
{
  return [NSString stringWithFormat: @"%.6f", secs];
}
