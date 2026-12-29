/* SSDialog.m */
#import "SSDialog.h"

static NSDictionary *field(NSString *type, NSString *key, NSString *label,
                           id value)
{
  return [NSMutableDictionary dictionaryWithObjectsAndKeys:
    type, @"type", key, @"key", label, @"label", value, @"value", nil];
}

NSDictionary *SSIntField(NSString *key, NSString *label, int value, int min, int max)
{
  NSMutableDictionary *d = (id)field(@"int", key, label,
                                     [NSNumber numberWithInt: value]);
  [d setObject: [NSNumber numberWithInt: min] forKey: @"min"];
  [d setObject: [NSNumber numberWithInt: max] forKey: @"max"];
  return d;
}

NSDictionary *SSBoolField(NSString *key, NSString *label, BOOL value)
{
  return field(@"bool", key, label, [NSNumber numberWithBool: value]);
}

NSDictionary *SSPopupField(NSString *key, NSString *label, NSArray *items, int sel)
{
  NSMutableDictionary *d = (id)field(@"popup", key, label,
                                     [NSNumber numberWithInt: sel]);
  [d setObject: items forKey: @"items"];
  return d;
}

NSDictionary *SSTextField(NSString *key, NSString *label, NSString *value)
{
  return field(@"text", key, label, value ? value : @"");
}

@implementation SSDialog

- (void) dealloc
{
  [panel release];
  [controls release];
  [fields release];
  [super dealloc];
}

- (void) ok: (id)sender
{
  [panel makeFirstResponder: nil];
  [NSApp stopModalWithCode: NSOKButton];
}

- (void) cancel: (id)sender
{
  [NSApp stopModalWithCode: NSCancelButton];
}

- (void) build: (NSString *)title message: (NSString *)msg
{
  int rowH = 30, n = [fields count], i;
  int msgH = msg ? 40 : 0;
  int W = 380, H = 20 + msgH + n * rowH + 50;
  NSView *cv;
  NSButton *b;
  int y;

  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, W, H)
                                     styleMask: NSTitledWindowMask
                                       backing: NSBackingStoreBuffered
                                         defer: NO];
  [panel setTitle: title];
  cv = [panel contentView];
  controls = [NSMutableDictionary new];
  y = H - 16;
  if (msg)
    {
      NSTextField *t = [[[NSTextField alloc]
        initWithFrame: NSMakeRect(14, y - 36, W - 28, 36)] autorelease];
      [t setStringValue: msg];
      [t setEditable: NO];
      [t setSelectable: NO];
      [t setBezeled: NO];
      [t setDrawsBackground: NO];
      [cv addSubview: t];
      y -= msgH;
    }
  for (i = 0; i < n; i++)
    {
      NSDictionary *f = [fields objectAtIndex: i];
      NSString *type = [f objectForKey: @"type"];
      NSControl *c = nil;
      y -= rowH;
      if (![type isEqual: @"bool"])
        {
          NSTextField *l = [[[NSTextField alloc]
            initWithFrame: NSMakeRect(10, y + 3, 160, 20)] autorelease];
          [l setStringValue: [f objectForKey: @"label"]];
          [l setAlignment: NSRightTextAlignment];
          [l setEditable: NO];
          [l setSelectable: NO];
          [l setBezeled: NO];
          [l setDrawsBackground: NO];
          [cv addSubview: l];
        }
      if ([type isEqual: @"int"] || [type isEqual: @"text"])
        {
          NSTextField *t = [[[NSTextField alloc]
            initWithFrame: NSMakeRect(178, y + 2, [type isEqual: @"int"] ? 90 : 180, 22)]
                             autorelease];
          [t setStringValue: [[f objectForKey: @"value"] description]];
          c = t;
          if ([type isEqual: @"int"])
            {
              NSTextField *rl = [[[NSTextField alloc]
                initWithFrame: NSMakeRect(274, y + 3, 100, 20)] autorelease];
              [rl setStringValue: [NSString stringWithFormat: @"(%@ - %@)",
                                  [f objectForKey: @"min"], [f objectForKey: @"max"]]];
              [rl setEditable: NO];
              [rl setSelectable: NO];
              [rl setBezeled: NO];
              [rl setDrawsBackground: NO];
              [rl setTextColor: [NSColor darkGrayColor]];
              [cv addSubview: rl];
            }
        }
      else if ([type isEqual: @"bool"])
        {
          NSButton *cb = [[[NSButton alloc]
            initWithFrame: NSMakeRect(178, y + 2, 190, 22)] autorelease];
          [cb setButtonType: NSSwitchButton];
          [cb setTitle: [f objectForKey: @"label"]];
          [cb setState: [[f objectForKey: @"value"] boolValue]];
          c = cb;
        }
      else if ([type isEqual: @"popup"])
        {
          NSPopUpButton *p = [[[NSPopUpButton alloc]
            initWithFrame: NSMakeRect(178, y, 180, 24) pullsDown: NO] autorelease];
          [p addItemsWithTitles: [f objectForKey: @"items"]];
          [p selectItemAtIndex: [[f objectForKey: @"value"] intValue]];
          c = p;
        }
      if (c)
        {
          [cv addSubview: c];
          [controls setObject: c forKey: [f objectForKey: @"key"]];
        }
    }
  b = [[[NSButton alloc] initWithFrame: NSMakeRect(W - 100, 12, 86, 26)] autorelease];
  [b setTitle: @"OK"];
  [b setTarget: self];
  [b setAction: @selector(ok:)];
  [b setKeyEquivalent: @"\r"];
  [cv addSubview: b];
  b = [[[NSButton alloc] initWithFrame: NSMakeRect(W - 194, 12, 86, 26)] autorelease];
  [b setTitle: @"Cancel"];
  [b setTarget: self];
  [b setAction: @selector(cancel:)];
  [b setKeyEquivalent: @"\e"];
  [cv addSubview: b];
  [panel center];
}

- (NSDictionary *) values
{
  NSMutableDictionary *outv = [NSMutableDictionary dictionary];
  NSEnumerator *e = [fields objectEnumerator];
  NSDictionary *f;
  while ((f = [e nextObject]))
    {
      NSString *key = [f objectForKey: @"key"], *type = [f objectForKey: @"type"];
      id c = [controls objectForKey: key];
      if ([type isEqual: @"int"])
        {
          int v = [c intValue];
          v = MAX(v, [[f objectForKey: @"min"] intValue]);
          v = MIN(v, [[f objectForKey: @"max"] intValue]);
          [outv setObject: [NSNumber numberWithInt: v] forKey: key];
        }
      else if ([type isEqual: @"bool"])
        [outv setObject: [NSNumber numberWithBool: [c state] == NSOnState] forKey: key];
      else if ([type isEqual: @"popup"])
        [outv setObject: [NSNumber numberWithInt: [c indexOfSelectedItem]] forKey: key];
      else
        [outv setObject: [c stringValue] forKey: key];
    }
  return outv;
}

+ (NSDictionary *) runTitle: (NSString *)title message: (NSString *)msg
                     fields: (NSArray *)f
{
  SSDialog *d = [[SSDialog new] autorelease];
  int code;
  d->fields = [f retain];
  [d build: title message: msg];
  code = [NSApp runModalForWindow: d->panel];
  [d->panel orderOut: nil];
  return code == NSOKButton ? [d values] : nil;
}

@end
