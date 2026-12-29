#import "SSOptionsPanel.h"
#import "SSSane.h"
#import "SSUtil.h"

static SSOptionsPanel *shared = nil;

#define PW 520
#define PH 480

@implementation SSOptionsPanel

+ (SSOptionsPanel *) shared
{
  if (shared == nil)
    shared = [SSOptionsPanel new];
  return shared;
}

- (id) init
{
  if ((self = [super init]) != nil)
    rowOptions = [NSMutableArray new];
  return self;
}

- (int) controlCount { return (int)[rowOptions count]; }

- (void) setScanner: (SSScanner *)s
{
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  if (scanner)
    [nc removeObserver: self name: SSScannerOptionsChangedNotification
                object: scanner];
  ASSIGN(scanner, s);
  if (scanner)
    [nc addObserver: self selector: @selector(optionsChanged:)
               name: SSScannerOptionsChangedNotification object: scanner];
  if (panel)
    [self rebuild];
}

- (void) optionsChanged: (NSNotification *)n
{
  /* never rebuild from inside the action of a control we would remove */
  if (!rebuildPending)
    {
      rebuildPending = YES;
      [self performSelector: @selector(rebuild) withObject: nil afterDelay: 0];
    }
}

static NSString *fmtNum(double d, SSScanOption *o)
{
  if ([o type] == SANE_TYPE_INT)
    return [NSString stringWithFormat: @"%d", (int)lrint(d)];
  return [NSString stringWithFormat: @"%.4g", d];
}

static NSString *valueString(id v, SSScanOption *o)
{
  if (v == nil)
    return @"";
  if ([v isKindOfClass: [NSArray class]])
    {
      NSMutableArray *a = [NSMutableArray array];
      NSEnumerator *e = [v objectEnumerator];
      id x;
      while ((x = [e nextObject]) != nil)
        [a addObject: fmtNum([x doubleValue], o)];
      return [a componentsJoinedByString: @","];
    }
  if ([v isKindOfClass: [NSNumber class]])
    return fmtNum([v doubleValue], o);
  return [v description];
}

- (void) report: (NSString *)err
{
  [status setStringValue: err ? err : @""];
  [status setTextColor: err ? [NSColor redColor] : [NSColor blackColor]];
}

- (void) storeSettings
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:
                                [d dictionaryForKey: @"SSScannerSettings"]];
  if (scanner == nil)
    return;
  [all setObject: [scanner settings] forKey: [scanner deviceName]];
  [d setObject: all forKey: @"SSScannerSettings"];
}

- (SSScanOption *) optionFor: (id)sender
{
  NSInteger t = [sender tag];
  if (t < 0 || t >= (NSInteger)[rowOptions count])
    return nil;
  return [rowOptions objectAtIndex: t];
}

- (void) changed: (id)sender
{
  SSScanOption *o = [self optionFor: sender];
  id v = nil;
  NSString *err;
  if (o == nil || scanner == nil)
    return;
  if ([sender isKindOfClass: [NSPopUpButton class]])
    {
      if ([o strings])
        v = [sender titleOfSelectedItem];
      else
        v = [[o words] objectAtIndex: [sender indexOfSelectedItem]];
    }
  else if ([sender isKindOfClass: [NSSlider class]])
    {
      double d = [sender doubleValue];
      if ([o quant] > 0)
        d = [o min] + rint((d - [o min]) / [o quant]) * [o quant];
      v = [NSNumber numberWithDouble: d];
    }
  else if ([sender isKindOfClass: [NSTextField class]])
    v = [sender stringValue];
  else if ([sender isKindOfClass: [NSButton class]])
    v = [NSNumber numberWithBool: [sender state] == NSOnState];
  err = [scanner setValue: v forOption: o];
  [self report: err];
  [self storeSettings];
  /* show what the backend made of it (it may round or clamp) */
  [self optionsChanged: nil];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: SSScannerOptionsChangedNotification object: scanner];
}

- (void) pressed: (id)sender
{
  SSScanOption *o = [self optionFor: sender];
  [self report: [scanner pressButton: o]];
}

- (void) setAuto: (id)sender
{
  SSScanOption *o = [self optionFor: sender];
  [self report: [scanner setAutoOption: o]];
  [self optionsChanged: nil];
}

- (void) toggleAdvanced: (id)sender
{
  [[NSUserDefaults standardUserDefaults]
    setBool: [advanced state] == NSOnState forKey: @"SSShowAdvancedOptions"];
  [self rebuild];
}

/* one row; returns the row height */
- (float) addRow: (SSScanOption *)o to: (NSView *)c y: (float)y width: (float)w
{
  int tag = (int)[rowOptions count];
  id v = [scanner valueOfOption: o];
  BOOL on = [o isActive] && [o isSettable];
  NSString *tip = [NSString stringWithFormat: @"%@ (%@)\n%@", [o title],
                            [o name], [o desc]];
  NSString *unit = [o unitString];
  NSControl *ctl = nil;
  float x = 170;

  [rowOptions addObject: o];
  if ([o type] != SANE_TYPE_BOOL && [o type] != SANE_TYPE_BUTTON)
    {
      NSTextField *l = SSLabel(c, [[o title] stringByAppendingString: @":"],
                               NSMakeRect(8, y + 4, 158, 18));
      [l setToolTip: tip];
      if (![o isActive])
        [l setTextColor: [NSColor darkGrayColor]];
    }

  switch ([o type])
    {
    case SANE_TYPE_BOOL:
      ctl = SSSwitch(c, [o title], NSMakeRect(8, y + 2, 300, 20), self,
                     @selector(changed:));
      [(NSButton *)ctl setState: [v boolValue] ? NSOnState : NSOffState];
      break;
    case SANE_TYPE_BUTTON:
      ctl = SSButton(c, [o title], NSMakeRect(8, y, 200, 24), self,
                     @selector(pressed:));
      break;
    case SANE_TYPE_STRING:
      if ([o strings])
        {
          ctl = SSPopup(c, [o strings], NSMakeRect(x, y, 260, 24), self,
                        @selector(changed:));
          if (v)
            [(NSPopUpButton *)ctl selectItemWithTitle: v];
        }
      else
        ctl = SSField(c, valueString(v, o), NSMakeRect(x, y, 260, 22));
      break;
    default:   /* INT / FIXED */
      if ([o count] > 1)
        {
          ctl = SSField(c, valueString(v, o), NSMakeRect(x, y, 260, 22));
          SSSmallLabel(c, [NSString stringWithFormat: @"%d values", [o count]],
                       NSMakeRect(x + 266, y + 5, 70, 14));
        }
      else if ([o constraintType] == SANE_CONSTRAINT_WORD_LIST)
        {
          NSMutableArray *items = [NSMutableArray array];
          NSEnumerator *e = [[o words] objectEnumerator];
          NSNumber *n;
          int i = 0, sel = -1;
          while ((n = [e nextObject]) != nil)
            {
              [items addObject: [NSString stringWithFormat: @"%@ %@",
                                          fmtNum([n doubleValue], o), unit]];
              if (v && fabs([n doubleValue] - [v doubleValue]) < 1e-6)
                sel = i;
              i++;
            }
          ctl = SSPopup(c, items, NSMakeRect(x, y, 160, 24), self,
                        @selector(changed:));
          if (sel >= 0)
            [(NSPopUpButton *)ctl selectItemAtIndex: sel];
        }
      else if ([o constraintType] == SANE_CONSTRAINT_RANGE)
        {
          NSSlider *s = SSSlider(c, NSMakeRect(x, y + 2, 170, 20), [o min], [o max],
                                 v ? [v doubleValue] : [o min], self,
                                 @selector(changed:));
          NSTextField *f;
          [s setContinuous: NO];
          [s setTag: tag];
          [s setEnabled: on];
          [s setToolTip: tip];
          f = SSField(c, valueString(v, o), NSMakeRect(x + 176, y, 70, 22));
          [f setTarget: self];
          [f setAction: @selector(changed:)];
          [f setTag: tag];
          [f setEnabled: on];
          [f setToolTip: [NSString stringWithFormat: @"%@ .. %@%@",
                                   fmtNum([o min], o), fmtNum([o max], o),
                                   [o quant] > 0 ? [NSString stringWithFormat:
                                     @", step %@", fmtNum([o quant], o)] : @""]];
          SSSmallLabel(c, unit, NSMakeRect(x + 250, y + 5, 30, 14));
          ctl = nil;
        }
      else
        {
          ctl = SSField(c, valueString(v, o), NSMakeRect(x, y, 100, 22));
          SSSmallLabel(c, unit, NSMakeRect(x + 106, y + 5, 30, 14));
        }
      break;
    }
  if (ctl)
    {
      [ctl setTag: tag];
      [ctl setEnabled: on];
      [ctl setToolTip: tip];
      if ([ctl isKindOfClass: [NSTextField class]])
        {
          [ctl setTarget: self];
          [ctl setAction: @selector(changed:)];
        }
    }
  if ([o canAuto] && on)
    {
      NSButton *b = SSButton(c, @"Auto", NSMakeRect(w - 60, y, 52, 22), self,
                             @selector(setAuto:));
      [b setTag: tag];
      [[b cell] setControlSize: NSSmallControlSize];
    }
  return 30;
}

- (void) newTabView
{
  NSView *v = [panel contentView];
  NSRect f = NSMakeRect(8, 32, [v bounds].size.width - 16,
                        [v bounds].size.height - 64);
  if (tabs)
    {
      [[tabs retain] autorelease];     /* may be in the middle of an event */
      [tabs removeFromSuperview];
    }
  tabs = [[[NSTabView alloc] initWithFrame: f] autorelease];
  [tabs setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [tabs setFont: [NSFont systemFontOfSize: 11]];
  [v addSubview: tabs];
}

- (void) rebuild
{
  NSString *sel = [[tabs selectedTabViewItem] label];
  NSArray *groups;
  NSEnumerator *ge;
  NSString *g;
  BOOL showAdv = [[NSUserDefaults standardUserDefaults]
                   boolForKey: @"SSShowAdvancedOptions"];

  rebuildPending = NO;
  if (panel == nil)
    return;
  [advanced setState: showAdv ? NSOnState : NSOffState];
  /* GNUstep's NSTabView keeps a stale pointer to a removed selected
     item, so replace the whole tab view instead of emptying it */
  [self newTabView];
  [rowOptions removeAllObjects];
  [deviceLabel setStringValue: scanner ? [scanner deviceName] : @"No scanner"];
  if (scanner == nil)
    return;
  [scanner reloadOptions];
  groups = [scanner groups];
  ge = [groups objectEnumerator];
  while ((g = [ge nextObject]) != nil)
    {
      NSMutableArray *opts = [NSMutableArray array];
      NSEnumerator *e = [[scanner options] objectEnumerator];
      SSScanOption *o;
      NSTabViewItem *it;
      NSRect cr;
      SSFlippedView *c;
      NSScrollView *sv;
      float y = 8;
      while ((o = [e nextObject]) != nil)
        if ([[o group] isEqual: g] && (showAdv || ![o isAdvanced]))
          [opts addObject: o];
      if ([opts count] == 0)
        continue;
      it = [[[NSTabViewItem alloc] initWithIdentifier: g] autorelease];
      [it setLabel: g];
      [tabs addTabViewItem: it];
      cr = [tabs contentRect];
      sv = SSScrollingPage(NSMakeRect(0, 0, cr.size.width, cr.size.height),
                           [opts count] * 30 + 16, &c);
      e = [opts objectEnumerator];
      while ((o = [e nextObject]) != nil)
        y += [self addRow: o to: c y: y width: cr.size.width - 16];
      [it setView: sv];
    }
  if (sel && [tabs indexOfTabViewItemWithIdentifier: sel] != NSNotFound)
    [tabs selectTabViewItemWithIdentifier: sel];
}

- (void) build
{
  SSFlippedView *v = [[[SSFlippedView alloc]
                        initWithFrame: NSMakeRect(0, 0, PW, PH)] autorelease];
  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, PW, PH)
                                     styleMask: NSTitledWindowMask | NSClosableWindowMask
                                              | NSResizableWindowMask
                                       backing: NSBackingStoreBuffered defer: YES];
  [panel setTitle: @"Scanner Options"];
  [panel setContentView: v];
  [panel setHidesOnDeactivate: NO];
  [panel setFrameAutosaveName: @"SSOptionsPanel"];
  deviceLabel = SSLabel(v, @"", NSMakeRect(8, 8, 330, 18));
  [deviceLabel setFont: [NSFont boldSystemFontOfSize: 12]];
  advanced = SSSwitch(v, @"Show advanced options", NSMakeRect(PW - 180, 6, 172, 20),
                      self, @selector(toggleAdvanced:));
  [advanced setState: [[NSUserDefaults standardUserDefaults]
                        boolForKey: @"SSShowAdvancedOptions"] ? NSOnState : NSOffState];
  [advanced setAutoresizingMask: NSViewMinXMargin];
  [self newTabView];
  status = SSSmallLabel(v, @"", NSMakeRect(8, PH - 24, PW - 16, 16));
  [status setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [self rebuild];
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
