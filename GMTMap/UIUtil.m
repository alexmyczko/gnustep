#import "UIUtil.h"

@implementation FlippedView
- (BOOL) isFlipped { return YES; }
@end

NSTextField *GMLabel(NSView *p, NSString *s, NSRect r)
{
  NSTextField *f = [[NSTextField alloc] initWithFrame: r];
  [f setStringValue: s];
  [f setEditable: NO];
  [f setSelectable: NO];
  [f setBezeled: NO];
  [f setBordered: NO];
  [f setDrawsBackground: NO];
  /* GNUstep hides text that does not fit; never make labels too narrow */
  if ([[f cell] cellSize].width > r.size.width)
    {
      r.size.width = ceil([[f cell] cellSize].width);
      [f setFrame: r];
    }
  [p addSubview: f];
  return [f autorelease];
}

NSTextField *GMField(NSView *p, NSString *s, NSRect r, id delegate)
{
  NSTextField *f = [[NSTextField alloc] initWithFrame: r];
  [f setStringValue: s ? s : @""];
  [f setEditable: YES];
  [f setBezeled: YES];
  [f setDelegate: delegate];
  [p addSubview: f];
  return [f autorelease];
}

NSButton *GMButton(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = [[NSButton alloc] initWithFrame: r];
  [b setTitle: title];
  [b setButtonType: NSMomentaryPushInButton];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  return [b autorelease];
}

NSButton *GMSwitch(NSView *p, NSString *title, NSRect r, id target, SEL action)
{
  NSButton *b = [[NSButton alloc] initWithFrame: r];
  [b setButtonType: NSSwitchButton];
  [b setTitle: title];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  return [b autorelease];
}

NSPopUpButton *GMPopup(NSView *p, NSArray *items, NSRect r, id target,
                       SEL action)
{
  NSPopUpButton *b = [[NSPopUpButton alloc] initWithFrame: r pullsDown: NO];
  [b addItemsWithTitles: items];
  [b setTarget: target];
  [b setAction: action];
  [p addSubview: b];
  return [b autorelease];
}

NSColorWell *GMColorWell(NSView *p, NSRect r, id target, SEL action)
{
  NSColorWell *w = [[NSColorWell alloc] initWithFrame: r];
  [w setTarget: target];
  [w setAction: action];
  [p addSubview: w];
  return [w autorelease];
}

NSBox *GMSeparator(NSView *p, NSString *title, float y, float width)
{
  NSTextField *l = GMLabel(p, title, NSMakeRect(8, y, 200, 18));
  NSBox *b;
  float x = NSMaxX([l frame]) + 6;
  [l setFont: [NSFont boldSystemFontOfSize: 0]];
  [l sizeToFit];
  x = NSMaxX([l frame]) + 6;
  b = [[NSBox alloc] initWithFrame: NSMakeRect(x, y + 9, width - x - 8, 1)];
  [b setBoxType: NSBoxSeparator];
  [b setTitlePosition: NSNoTitle];
  [p addSubview: b];
  return [b autorelease];
}

NSString *GMColorString(NSColor *c)
{
  c = [c colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  if (c == nil)
    return @"0/0/0";
  return [NSString stringWithFormat: @"%d/%d/%d",
                   (int)lround([c redComponent] * 255),
                   (int)lround([c greenComponent] * 255),
                   (int)lround([c blueComponent] * 255)];
}

NSColor *GMColorFromString(NSString *s)
{
  NSArray *a = [s componentsSeparatedByString: @"/"];
  if ([a count] != 3)
    return [NSColor blackColor];
  return [NSColor colorWithCalibratedRed: [[a objectAtIndex: 0] floatValue] / 255.
                                   green: [[a objectAtIndex: 1] floatValue] / 255.
                                    blue: [[a objectAtIndex: 2] floatValue] / 255.
                                   alpha: 1];
}
