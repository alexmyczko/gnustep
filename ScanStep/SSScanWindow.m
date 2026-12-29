#import "SSScanWindow.h"
#import "SSOptionsPanel.h"
#import "SSDocument.h"
#import "SSUtil.h"
#import "SSIcons.h"
#import "SSImage.h"

static SSScanWindow *shared = nil;

#define WW 780
#define WH 620
#define BED_X 30
#define BED_Y 64
#define BED_W 420
#define BED_H 520

/* ------------------------------------------------------------------ */
/* ruler                                                              */

@interface SSRuler : NSView
{
  BOOL vertical;
  float scale;      /* view points per mm */
  float offset;     /* view position of 0 mm */
  float unitMM;     /* 10 for cm, 25.4 for inch, 1 for mm */
}
- (id) initWithFrame: (NSRect)f vertical: (BOOL)v;
- (void) setScale: (float)s offset: (float)o unit: (float)u;
@end

@implementation SSRuler
- (id) initWithFrame: (NSRect)f vertical: (BOOL)v
{
  if ((self = [super initWithFrame: f]) != nil)
    {
      vertical = v;
      scale = 1;
      unitMM = 10;
    }
  return self;
}
- (BOOL) isFlipped { return YES; }
- (void) setScale: (float)s offset: (float)o unit: (float)u
{
  scale = s;
  offset = o;
  unitMM = u;
  [self setNeedsDisplay: YES];
}
- (void) drawRect: (NSRect)r
{
  NSRect b = [self bounds];
  float len = vertical ? b.size.height : b.size.width;
  float thick = vertical ? b.size.width : b.size.height;
  float step = unitMM * scale;      /* points per unit */
  int sub = unitMM == 25.4f ? 8 : (unitMM == 1 ? 1 : 10);
  int labelEvery = 1, i;
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont systemFontOfSize: 8], NSFontAttributeName, nil];
  [[NSColor colorWithCalibratedWhite: 0.85 alpha: 1] set];
  NSRectFill(b);
  [[NSColor blackColor] set];
  if (step <= 0)
    return;
  if (unitMM == 1)
    {
      /* mm: label every 10 */
      sub = 1;
      labelEvery = 10;
    }
  while (step * labelEvery < 22)
    labelEvery *= 2;
  for (i = 0; offset + i * step / sub <= len; i++)
    {
      float p = offset + i * step / sub;
      float tl;
      BOOL major = (i % sub) == 0;
      int unitNo = i / sub;
      if (unitMM == 1)
        {
          major = (i % 10) == 0;
          unitNo = i;
        }
      tl = major ? thick * 0.6 : ((i % sub) == sub / 2 ? thick * 0.35 : thick * 0.2);
      if (!major && step / sub < 3)
        continue;
      if (vertical)
        NSRectFill(NSMakeRect(thick - tl, floor(p), tl, 1));
      else
        NSRectFill(NSMakeRect(floor(p), thick - tl, 1, tl));
      if (major && (unitNo % labelEvery) == 0)
        {
          NSString *s = [NSString stringWithFormat: @"%d", unitNo];
          if (vertical)
            [s drawAtPoint: NSMakePoint(1, p + 1) withAttributes: a];
          else
            [s drawAtPoint: NSMakePoint(p + 2, 0) withAttributes: a];
        }
    }
}
@end

/* ------------------------------------------------------------------ */
/* bed view: preview image + selection rectangle                     */

@interface SSBedView : NSView
{
@public
  NSSize bedMM;
  NSRect selMM;
  NSImage *preview;
  NSPoint dragStart;
  id owner;
}
- (float) scale;
- (NSRect) bedRect;
- (void) setPreview: (NSBitmapImageRep *)r;
@end

@implementation SSBedView
- (BOOL) isFlipped { return YES; }

- (void) dealloc
{
  [preview release];
  [super dealloc];
}

- (float) scale
{
  NSSize s = [self bounds].size;
  float sx, sy;
  if (bedMM.width <= 0 || bedMM.height <= 0)
    return 1;
  sx = s.width / bedMM.width;
  sy = s.height / bedMM.height;
  return sx < sy ? sx : sy;
}

- (NSRect) bedRect
{
  float k = [self scale];
  return NSMakeRect(0, 0, bedMM.width * k, bedMM.height * k);
}

- (void) setPreview: (NSBitmapImageRep *)r
{
  DESTROY(preview);
  if (r)
    {
      preview = [[NSImage alloc] initWithSize:
                   NSMakeSize([r pixelsWide], [r pixelsHigh])];
      [preview addRepresentation: r];
      [preview setFlipped: YES];
    }
  [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)r
{
  NSRect bed = [self bedRect], sel;
  float k = [self scale];
  NSBezierPath *p;
  CGFloat dash[2] = { 4, 3 };
  [[NSColor colorWithCalibratedWhite: 0.6 alpha: 1] set];
  NSRectFill(r);
  [[NSColor whiteColor] set];
  NSRectFill(bed);
  if (preview)
    [preview drawInRect: bed fromRect: NSZeroRect
              operation: NSCompositeCopy fraction: 1];
  [[NSColor blackColor] set];
  NSFrameRect(bed);
  if (selMM.size.width > 0 && selMM.size.height > 0)
    {
      sel = NSMakeRect(selMM.origin.x * k, selMM.origin.y * k,
                       selMM.size.width * k, selMM.size.height * k);
      p = [NSBezierPath bezierPathWithRect: NSInsetRect(sel, 0.5, 0.5)];
      [p setLineWidth: 1];
      [[NSColor whiteColor] set];
      [p stroke];
      [p setLineDash: dash count: 2 phase: 0];
      [[NSColor blackColor] set];
      [p stroke];
    }
}

- (NSPoint) mmAt: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  float k = [self scale];
  p.x /= k;
  p.y /= k;
  if (p.x < 0) p.x = 0;
  if (p.y < 0) p.y = 0;
  if (p.x > bedMM.width) p.x = bedMM.width;
  if (p.y > bedMM.height) p.y = bedMM.height;
  return p;
}

- (void) mouseDown: (NSEvent *)e
{
  dragStart = [self mmAt: e];
}

- (void) mouseDragged: (NSEvent *)e
{
  NSPoint p = [self mmAt: e];
  selMM = NSMakeRect(MIN(p.x, dragStart.x), MIN(p.y, dragStart.y),
                     fabs(p.x - dragStart.x), fabs(p.y - dragStart.y));
  [self setNeedsDisplay: YES];
}

- (void) mouseUp: (NSEvent *)e
{
  if (selMM.size.width > 1 && selMM.size.height > 1)
    [owner setArea: selMM];
}
@end

/* ------------------------------------------------------------------ */

@interface SSScanWindow (Private)
- (void) saveSettings;
- (void) refreshControls;
@end

@implementation SSScanWindow

+ (SSScanWindow *) shared
{
  if (shared == nil)
    shared = [SSScanWindow new];
  return shared;
}

- (SSScanner *) scanner { return scanner; }
- (NSImage *) previewImage { return bed ? bed->preview : nil; }
- (void) setScanIntoNewDocument: (BOOL)f
{
  [self window];
  [targetPopup selectItemAtIndex: f ? 1 : 0];
}
- (NSArray *) devices { return devices; }
- (BOOL) isBusy { return [scanner isScanning]; }

/* ---- unit handling ---- */

- (float) unitMM
{
  switch ([unitPopup indexOfSelectedItem])
    {
    case 1: return 1;
    case 2: return 25.4;
    default: return 10;
    }
}

- (NSString *) fmt: (float)mm
{
  float u = [self unitMM];
  return [NSString stringWithFormat: u == 1 ? @"%.0f" : @"%.1f", mm / u];
}

/* geometry option value -> mm */
- (float) mmFromOption: (SSScanOption *)o value: (double)v
{
  if ([o unit] == SANE_UNIT_PIXEL)
    {
      id r = [scanner valueNamed: @"resolution"];
      double dpi = r ? [r doubleValue] : 300;
      return v / dpi * 25.4;
    }
  return v;
}

- (double) optionValueFromMM: (float)mm option: (SSScanOption *)o
{
  if ([o unit] == SANE_UNIT_PIXEL)
    {
      id r = [scanner valueNamed: @"resolution"];
      double dpi = r ? [r doubleValue] : 300;
      return mm / 25.4 * dpi;
    }
  return mm;
}

- (NSSize) bedSize
{
  SSScanOption *bx = [scanner optionNamed: @"br-x"];
  SSScanOption *by = [scanner optionNamed: @"br-y"];
  float w = bx ? [self mmFromOption: bx value: [bx max]] : 216;
  float h = by ? [self mmFromOption: by value: [by max]] : 297;
  if (w <= 0) w = 216;
  if (h <= 0) h = 297;
  return NSMakeSize(w, h);
}

- (NSRect) area
{
  SSScanOption *tx = [scanner optionNamed: @"tl-x"], *ty = [scanner optionNamed: @"tl-y"];
  SSScanOption *bx = [scanner optionNamed: @"br-x"], *by = [scanner optionNamed: @"br-y"];
  float x0 = tx ? [self mmFromOption: tx value: [[scanner valueOfOption: tx] doubleValue]] : 0;
  float y0 = ty ? [self mmFromOption: ty value: [[scanner valueOfOption: ty] doubleValue]] : 0;
  float x1 = bx ? [self mmFromOption: bx value: [[scanner valueOfOption: bx] doubleValue]]
                : [self bedSize].width;
  float y1 = by ? [self mmFromOption: by value: [[scanner valueOfOption: by] doubleValue]]
                : [self bedSize].height;
  return NSMakeRect(x0, y0, x1 - x0, y1 - y0);
}

- (void) setArea: (NSRect)a
{
  NSSize bs = [self bedSize];
  NSString *err = nil;
  SSScanOption *o;
  if (a.origin.x < 0) a.origin.x = 0;
  if (a.origin.y < 0) a.origin.y = 0;
  if (NSMaxX(a) > bs.width) a.size.width = bs.width - a.origin.x;
  if (NSMaxY(a) > bs.height) a.size.height = bs.height - a.origin.y;
  /* move the top left first when growing, the bottom right first when
     shrinking, so tl < br holds for backends that check it */
  if ((o = [scanner optionNamed: @"tl-x"]))
    err = [scanner setValue: [NSNumber numberWithDouble:
                               [self optionValueFromMM: a.origin.x option: o]]
                  forOption: o];
  if ((o = [scanner optionNamed: @"tl-y"]))
    err = [scanner setValue: [NSNumber numberWithDouble:
                               [self optionValueFromMM: a.origin.y option: o]]
                  forOption: o] ?: err;
  if ((o = [scanner optionNamed: @"br-x"]))
    err = [scanner setValue: [NSNumber numberWithDouble:
                               [self optionValueFromMM: NSMaxX(a) option: o]]
                  forOption: o] ?: err;
  if ((o = [scanner optionNamed: @"br-y"]))
    err = [scanner setValue: [NSNumber numberWithDouble:
                               [self optionValueFromMM: NSMaxY(a) option: o]]
                  forOption: o] ?: err;
  if (err)
    [statusLabel setStringValue: err];
  [self saveSettings];
  [self refreshControls];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: SSScannerOptionsChangedNotification object: scanner];
}

/* ---- settings persistence ---- */

- (void) saveSettings
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *all;
  if (scanner == nil || previewing)
    return;
  all = [NSMutableDictionary dictionaryWithDictionary:
           [d dictionaryForKey: @"SSScannerSettings"]];
  [all setObject: [scanner settings] forKey: [scanner deviceName]];
  [d setObject: all forKey: @"SSScannerSettings"];
}

/* ---- refresh from the scanner ---- */

- (void) fillPopup: (NSPopUpButton *)p option: (NSString *)name
            suffix: (NSString *)suffix
{
  SSScanOption *o = [scanner optionNamed: name];
  id v = [scanner valueOfOption: o];
  [p removeAllItems];
  if (o == nil)
    {
      [p addItemWithTitle: @"-"];
      [p setEnabled: NO];
      return;
    }
  if ([o strings])
    [p addItemsWithTitles: [o strings]];
  else if ([o words])
    {
      NSEnumerator *e = [[o words] objectEnumerator];
      NSNumber *n;
      while ((n = [e nextObject]) != nil)
        [p addItemWithTitle: [NSString stringWithFormat: @"%g%@",
                                       [n doubleValue], suffix]];
    }
  else if ([o constraintType] == SANE_CONSTRAINT_RANGE)
    {
      /* offer common values inside the range */
      static int common[] = { 50, 75, 100, 150, 200, 300, 400, 600, 1200, 2400, 4800, 0 };
      int i;
      for (i = 0; common[i]; i++)
        if (common[i] >= [o min] && common[i] <= [o max])
          [p addItemWithTitle: [NSString stringWithFormat: @"%d%@", common[i], suffix]];
    }
  if (v)
    {
      NSString *t = [v isKindOfClass: [NSString class]] ? v
        : [NSString stringWithFormat: @"%g%@", [v doubleValue], suffix];
      if ([p indexOfItemWithTitle: t] < 0)
        [p addItemWithTitle: t];
      [p selectItemWithTitle: t];
    }
  [p setEnabled: [o isActive] && [o isSettable] && ![scanner isScanning]];
}

- (void) refreshControls
{
  NSRect a;
  NSSize bs;
  BOOL have = scanner != nil, busy = [scanner isScanning];
  id res;
  double bytes;
  int ch = 1, depth = 8;
  float k;

  [self fillPopup: modePopup option: @"mode" suffix: @""];
  [self fillPopup: depthPopup option: @"depth" suffix: @" bit"];
  [self fillPopup: resPopup option: @"resolution" suffix: @""];
  [self fillPopup: sourcePopup option: @"source" suffix: @""];
  res = [scanner valueNamed: @"resolution"];
  [resField setStringValue: res ? [NSString stringWithFormat: @"%g", [res doubleValue]] : @""];
  [resField setEnabled: have && res != nil && !busy];

  bs = [self bedSize];
  bed->bedMM = bs;
  a = have ? [self area] : NSZeroRect;
  bed->selMM = a;
  [xField setStringValue: [self fmt: a.origin.x]];
  [yField setStringValue: [self fmt: a.origin.y]];
  [wField setStringValue: [self fmt: a.size.width]];
  [hField setStringValue: [self fmt: a.size.height]];
  [xField setEnabled: have && !busy];
  [yField setEnabled: have && !busy];
  [wField setEnabled: have && !busy];
  [hField setEnabled: have && !busy];
  [paperPopup setEnabled: have && !busy];
  [bed setNeedsDisplay: YES];

  k = [bed scale];
  [hRuler setScale: k offset: 0 unit: [self unitMM]];
  [vRuler setScale: k offset: 0 unit: [self unitMM]];

  {
    NSString *m = [[scanner valueNamed: @"mode"] description];
    if ([m rangeOfString: @"olor" options: NSCaseInsensitiveSearch].location != NSNotFound)
      ch = 3;
    if ([scanner valueNamed: @"depth"])
      depth = [[scanner valueNamed: @"depth"] intValue];
    else if ([m rangeOfString: @"ineart" options: NSCaseInsensitiveSearch].location != NSNotFound)
      depth = 1;
  }
  bytes = (a.size.width / 25.4 * [res doubleValue]) * (a.size.height / 25.4 * [res doubleValue])
    * ch * depth / 8.0;
  [dataSize setStringValue: have ? (bytes > 1e6
    ? [NSString stringWithFormat: @"%.1f MB", bytes / 1e6]
    : [NSString stringWithFormat: @"%.0f KB", bytes / 1e3]) : @"-"];

  [previewButton setEnabled: have && !busy];
  [scanButton setEnabled: have];
  [scanButton setTitle: busy ? @"Stop" : @"Scan"];
  [optionsButton setEnabled: have];
  [batchSwitch setEnabled: have && !busy];
  [devicePopup setEnabled: !busy];
}

- (void) optionsChanged: (NSNotification *)n
{
  [self refreshControls];
}

/* ---- devices ---- */

- (void) devicesThread: (id)unused
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSArray *d = [SSScanner devices];
  [self performSelectorOnMainThread: @selector(devicesFound:)
                         withObject: d waitUntilDone: NO];
  [pool release];
}

- (void) devicesFound: (NSArray *)d
{
  NSString *last = [[NSUserDefaults standardUserDefaults] stringForKey: @"SSLastDevice"];
  NSEnumerator *e;
  NSDictionary *dev;
  int sel = -1, i = 0;
  ASSIGN(devices, d);
  [devicePopup removeAllItems];
  if ([d count] == 0)
    {
      [devicePopup addItemWithTitle: @"No scanner found"];
      [statusLabel setStringValue: @"No SANE device found. Check scanimage -L."];
      [self refreshControls];
      return;
    }
  e = [d objectEnumerator];
  while ((dev = [e nextObject]) != nil)
    {
      NSString *t = [NSString stringWithFormat: @"%@ %@ (%@)",
                              [dev objectForKey: @"vendor"], [dev objectForKey: @"model"],
                              [dev objectForKey: @"name"]];
      [devicePopup addItemWithTitle: t];
      [[devicePopup lastItem] setRepresentedObject: [dev objectForKey: @"name"]];
      if ([[dev objectForKey: @"name"] isEqual: last])
        sel = i;
      i++;
    }
  [statusLabel setStringValue: [NSString stringWithFormat: @"%lu device(s)",
                                         (unsigned long)[d count]]];
  if (scanner && [[scanner deviceName] length])
    {
      /* keep the open one selected */
      for (i = 0; i < (int)[d count]; i++)
        if ([[[d objectAtIndex: i] objectForKey: @"name"] isEqual: [scanner deviceName]])
          sel = i;
      if (sel >= 0)
        [devicePopup selectItemAtIndex: sel];
      return;
    }
  [devicePopup selectItemAtIndex: sel >= 0 ? sel : 0];
  [self openDevice: [[devicePopup selectedItem] representedObject]];
}

- (void) refreshDevices: (id)sender
{
  [devicePopup removeAllItems];
  [devicePopup addItemWithTitle: @"Searching for scanners..."];
  [NSThread detachNewThreadSelector: @selector(devicesThread:)
                           toTarget: self withObject: nil];
}

- (BOOL) openDevice: (NSString *)name
{
  NSString *err = nil;
  SSScanner *s;
  NSDictionary *st;
  if (name == nil)
    return NO;
  if (scanner && [[scanner deviceName] isEqual: name])
    return YES;
  [[NSNotificationCenter defaultCenter]
    removeObserver: self name: SSScannerOptionsChangedNotification object: scanner];
  [scanner close];
  DESTROY(scanner);
  [bed setPreview: nil];
  s = [[SSScanner alloc] initWithDevice: name error: &err];
  if (s == nil)
    {
      [statusLabel setStringValue: err ? err : @"Cannot open the device"];
      [[SSOptionsPanel shared] setScanner: nil];
      [self refreshControls];
      return NO;
    }
  scanner = s;
  st = [[[NSUserDefaults standardUserDefaults] dictionaryForKey: @"SSScannerSettings"]
         objectForKey: name];
  if (st)
    [scanner applySettings: st];
  [[NSUserDefaults standardUserDefaults] setObject: name forKey: @"SSLastDevice"];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(optionsChanged:)
           name: SSScannerOptionsChangedNotification object: scanner];
  [[SSOptionsPanel shared] setScanner: scanner];
  [statusLabel setStringValue: [NSString stringWithFormat: @"Opened %@", name]];
  [window setTitle: [NSString stringWithFormat: @"ScanStep - %@", name]];
  [self refreshControls];
  return YES;
}

- (void) deviceChosen: (id)sender
{
  [self openDevice: [[devicePopup selectedItem] representedObject]];
}

/* ---- control actions ---- */

- (void) setOption: (NSString *)name value: (id)v
{
  NSString *err = [scanner setValue: v named: name];
  [statusLabel setStringValue: err ? err : @""];
  [self saveSettings];
  [self refreshControls];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: SSScannerOptionsChangedNotification object: scanner];
}

- (void) modeChosen: (id)sender
{
  [self setOption: @"mode" value: [sender titleOfSelectedItem]];
}

- (void) sourceChosen: (id)sender
{
  [self setOption: @"source" value: [sender titleOfSelectedItem]];
}

- (void) depthChosen: (id)sender
{
  [self setOption: @"depth" value: [NSNumber numberWithDouble:
                                     [[sender titleOfSelectedItem] doubleValue]]];
}

- (void) resChosen: (id)sender
{
  [self setOption: @"resolution" value: [NSNumber numberWithDouble:
                                          [[sender titleOfSelectedItem] doubleValue]]];
}

- (void) resTyped: (id)sender
{
  [self setOption: @"resolution" value: [NSNumber numberWithDouble:
                                          [sender doubleValue]]];
}

- (void) geometryTyped: (id)sender
{
  float u = [self unitMM];
  [self setArea: NSMakeRect([xField floatValue] * u, [yField floatValue] * u,
                            [wField floatValue] * u, [hField floatValue] * u)];
}

- (void) unitChosen: (id)sender
{
  [[NSUserDefaults standardUserDefaults]
    setInteger: [unitPopup indexOfSelectedItem] forKey: @"SSUnit"];
  [self refreshControls];
}

- (void) paperChosen: (id)sender
{
  static const float sizes[][2] = {
    { 0, 0 }, { 210, 297 }, { 148, 210 }, { 105, 148 }, { 215.9, 279.4 },
    { 215.9, 355.6 }, { 176, 250 }, { 85.6, 54 }, { 150, 100 } };
  NSInteger i = [paperPopup indexOfSelectedItem];
  NSSize bs = [self bedSize];
  NSRect a = [self area];
  if (i <= 0 || i >= (NSInteger)(sizeof(sizes) / sizeof(sizes[0])))
    [self setArea: NSMakeRect(0, 0, bs.width, bs.height)];
  else
    [self setArea: NSMakeRect(a.origin.x, a.origin.y, sizes[i][0], sizes[i][1])];
}

- (void) showOptions: (id)sender
{
  [[SSOptionsPanel shared] setScanner: scanner];
  [[SSOptionsPanel shared] show: sender];
}

/* ---- scanning ---- */

- (id) targetDocument
{
  NSDocumentController *dc = [NSDocumentController sharedDocumentController];
  id doc = nil;
  if ([targetPopup indexOfSelectedItem] == 0)
    doc = [dc currentDocument];
  if (doc == nil && [[dc documents] count] && [targetPopup indexOfSelectedItem] == 0)
    doc = [[dc documents] lastObject];
  if (doc == nil)
    {
      NSError *err = nil;
      doc = [dc openUntitledDocumentAndDisplay: YES error: &err];
    }
  return doc;
}

- (double) nearestResolution: (double)want
{
  SSScanOption *o = [scanner optionNamed: @"resolution"];
  double best = want, bd = 1e9;
  if ([o words])
    {
      NSEnumerator *e = [[o words] objectEnumerator];
      NSNumber *n;
      while ((n = [e nextObject]) != nil)
        if (fabs([n doubleValue] - want) < bd)
          {
            bd = fabs([n doubleValue] - want);
            best = [n doubleValue];
          }
    }
  else if ([o constraintType] == SANE_CONSTRAINT_RANGE)
    {
      if (best < [o min]) best = [o min];
      if (best > [o max]) best = [o max];
    }
  return best;
}

- (void) preview: (id)sender
{
  if (scanner == nil || [scanner isScanning])
    return;
  ASSIGN(saved, [scanner settings]);
  previewing = YES;
  if ([scanner optionNamed: @"preview"])
    [scanner setValue: [NSNumber numberWithBool: YES] named: @"preview"];
  if ([scanner optionNamed: @"resolution"])
    [scanner setValue: [NSNumber numberWithDouble: [self nearestResolution: 50]]
                named: @"resolution"];
  /* full bed */
  {
    SSScanOption *o;
    if ((o = [scanner optionNamed: @"tl-x"])) [scanner setValue: [NSNumber numberWithDouble: [o min]] forOption: o];
    if ((o = [scanner optionNamed: @"tl-y"])) [scanner setValue: [NSNumber numberWithDouble: [o min]] forOption: o];
    if ((o = [scanner optionNamed: @"br-x"])) [scanner setValue: [NSNumber numberWithDouble: [o max]] forOption: o];
    if ((o = [scanner optionNamed: @"br-y"])) [scanner setValue: [NSNumber numberWithDouble: [o max]] forOption: o];
  }
  [statusLabel setStringValue: @"Preview..."];
  [progress setDoubleValue: 0];
  [scanner scanWithDelegate: self batch: NO];
  [self refreshControls];
}

- (void) startScan: (BOOL)batch
{
  if (scanner == nil)
    return;
  if ([scanner isScanning])
    {
      [self stop: nil];
      return;
    }
  [self saveSettings];
  previewing = NO;
  scanCount = 0;
  ASSIGN(scanTarget, [self targetDocument]);
  [statusLabel setStringValue: batch ? @"Scanning (feeder)..." : @"Scanning..."];
  [progress setDoubleValue: 0];
  [scanner scanWithDelegate: self batch: batch];
  [self refreshControls];
}

- (void) scan: (id)sender
{
  [self startScan: [batchSwitch state] == NSOnState];
}

- (void) scanBatch: (id)sender
{
  [self startScan: YES];
}

- (void) stop: (id)sender
{
  [scanner cancel];
  [statusLabel setStringValue: @"Stopping..."];
}

- (void) scanner: (SSScanner *)s progress: (double)f
{
  if (f < 0)
    {
      [progress setIndeterminate: YES];
      [progress startAnimation: nil];
    }
  else
    {
      [progress setIndeterminate: NO];
      [progress setDoubleValue: f * 100];
    }
}

- (void) scanner: (SSScanner *)s didScanImage: (NSBitmapImageRep *)rep dpi: (int)dpi
{
  if (previewing)
    {
      [bed setPreview: rep];
      [previewInfo setStringValue: [NSString stringWithFormat: @"%d dpi, %@",
                                             dpi, SSRepIsColor(rep) ? @"Color" : @"Gray"]];
      return;
    }
  scanCount++;
  [statusLabel setStringValue: [NSString stringWithFormat: @"Page %d scanned", scanCount]];
  if ([scanTarget respondsToSelector: @selector(addScannedImage:dpi:)])
    [scanTarget addScannedImage: rep dpi: dpi];
}

- (void) scanner: (SSScanner *)s didFinishWithError: (NSString *)err
{
  [progress stopAnimation: nil];
  [progress setIndeterminate: NO];
  [progress setDoubleValue: err ? 0 : 100];
  if (previewing)
    {
      previewing = NO;
      if (saved)
        {
          if ([scanner optionNamed: @"preview"])
            [scanner setValue: [NSNumber numberWithBool: NO] named: @"preview"];
          [scanner applySettings: saved];
          DESTROY(saved);
        }
      [statusLabel setStringValue: err ? err : @"Preview done - drag to select the area"];
    }
  else
    {
      [statusLabel setStringValue: err ? [NSString stringWithFormat: @"Error: %@", err]
                   : [NSString stringWithFormat: @"Done, %d page(s)", scanCount]];
      DESTROY(scanTarget);
    }
  [self refreshControls];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: SSScannerOptionsChangedNotification object: scanner];
}

/* ---- building ---- */

/* NSBox content views are not flipped; give them one that is */
static NSView *flippedContent(NSBox *box)
{
  SSFlippedView *c = [[[SSFlippedView alloc] initWithFrame:
                         [[box contentView] frame]] autorelease];
  [box setContentView: c];
  return c;
}

- (NSTextField *) geoField: (NSView *)v label: (NSString *)l x: (float)x y: (float)y
{
  NSTextField *f;
  SSLabel(v, l, NSMakeRect(x, y + 3, 44, 18));
  f = SSField(v, @"", NSMakeRect(x + 46, y, 60, 22));
  [f setTarget: self];
  [f setAction: @selector(geometryTyped:)];
  return f;
}

- (void) build
{
  SSFlippedView *v = [[[SSFlippedView alloc]
                        initWithFrame: NSMakeRect(0, 0, WW, WH)] autorelease];
  NSBox *box;
  NSView *bc;
  float x = BED_X + BED_W + 20, bw = WW - x - 12, y;
  NSButton *b;

  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(80, 80, WW, WH)
                                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                         backing: NSBackingStoreBuffered defer: YES];
  [window setTitle: @"ScanStep - Scanner"];
  [window setContentView: v];
  [window setReleasedWhenClosed: NO];
  [window setFrameAutosaveName: @"SSScanWindow"];

  SSLabel(v, @"Scanner:", NSMakeRect(8, 12, 60, 18));
  devicePopup = SSPopup(v, [NSArray arrayWithObject: @"Searching for scanners..."],
                        NSMakeRect(70, 8, BED_X + BED_W - 70 - 80, 24), self,
                        @selector(deviceChosen:));
  SSButton(v, @"Refresh", NSMakeRect(BED_X + BED_W - 74, 8, 74, 24), self,
           @selector(refreshDevices:));

  hRuler = [[[SSRuler alloc] initWithFrame: NSMakeRect(BED_X, BED_Y - 18, BED_W, 18)
                                  vertical: NO] autorelease];
  vRuler = [[[SSRuler alloc] initWithFrame: NSMakeRect(BED_X - 22, BED_Y, 22, BED_H)
                                  vertical: YES] autorelease];
  [v addSubview: hRuler];
  [v addSubview: vRuler];
  bed = [[[SSBedView alloc] initWithFrame: NSMakeRect(BED_X, BED_Y, BED_W, BED_H)]
          autorelease];
  bed->owner = self;
  bed->bedMM = NSMakeSize(216, 297);
  [v addSubview: bed];

  /* info */
  y = 40;
  box = SSBox(v, @"Info", NSMakeRect(x, y, bw, 70));
  bc = flippedContent(box);
  SSSmallLabel(bc, @"Data size:", NSMakeRect(6, 6, 70, 14));
  dataSize = SSSmallLabel(bc, @"-", NSMakeRect(80, 6, bw - 90, 14));
  SSSmallLabel(bc, @"Preview:", NSMakeRect(6, 24, 70, 14));
  previewInfo = SSSmallLabel(bc, @"none", NSMakeRect(80, 24, bw - 90, 14));

  /* size & position */
  y += 80;
  box = SSBox(v, @"Size & Position", NSMakeRect(x, y, bw, 120));
  bc = flippedContent(box);
  unitPopup = SSPopup(bc, [NSArray arrayWithObjects: @"cm", @"mm", @"inch", nil],
                      NSMakeRect(6, 4, 70, 24), self, @selector(unitChosen:));
  [unitPopup selectItemAtIndex: [[NSUserDefaults standardUserDefaults] integerForKey: @"SSUnit"]];
  paperPopup = SSPopup(bc, [NSArray arrayWithObjects: @"Full area", @"A4", @"A5", @"A6",
                              @"Letter", @"Legal", @"B5", @"Card", @"Photo 15x10", nil],
                       NSMakeRect(84, 4, bw - 100, 24), self, @selector(paperChosen:));
  xField = [self geoField: bc label: @"X" x: 6 y: 36];
  yField = [self geoField: bc label: @"Y" x: 120 y: 36];
  wField = [self geoField: bc label: @"Width" x: 6 y: 66];
  hField = [self geoField: bc label: @"Height" x: 120 y: 66];

  /* mode etc. */
  y += 132;
  SSLabel(v, @"Mode:", NSMakeRect(x, y + 4, 80, 18));
  modePopup = SSPopup(v, [NSArray array], NSMakeRect(x + 84, y, bw - 84, 24), self,
                      @selector(modeChosen:));
  y += 30;
  SSLabel(v, @"Depth:", NSMakeRect(x, y + 4, 80, 18));
  depthPopup = SSPopup(v, [NSArray array], NSMakeRect(x + 84, y, bw - 84, 24), self,
                       @selector(depthChosen:));
  y += 30;
  SSLabel(v, @"Resolution:", NSMakeRect(x, y + 4, 80, 18));
  resPopup = SSPopup(v, [NSArray array], NSMakeRect(x + 84, y, 90, 24), self,
                     @selector(resChosen:));
  resField = SSField(v, @"", NSMakeRect(x + 180, y + 1, 56, 22));
  [resField setTarget: self];
  [resField setAction: @selector(resTyped:)];
  SSLabel(v, @"dpi", NSMakeRect(x + 240, y + 4, 26, 18));
  y += 30;
  SSLabel(v, @"Source:", NSMakeRect(x, y + 4, 80, 18));
  sourcePopup = SSPopup(v, [NSArray array], NSMakeRect(x + 84, y, bw - 84, 24), self,
                        @selector(sourceChosen:));
  y += 32;
  optionsButton = SSButton(v, @"Options...", NSMakeRect(x + 84, y, 110, 26), self,
                           @selector(showOptions:));
  y += 36;
  SSLabel(v, @"Scan into:", NSMakeRect(x, y + 4, 80, 18));
  targetPopup = SSPopup(v, [NSArray arrayWithObjects: @"Front document", @"New document", nil],
                        NSMakeRect(x + 84, y, bw - 84, 24), nil, NULL);
  y += 30;
  batchSwitch = SSSwitch(v, @"All pages from the feeder", NSMakeRect(x, y, bw, 20), nil, NULL);

  /* big buttons */
  y = WH - 120;
  b = previewButton = SSButton(v, @"Preview", NSMakeRect(x + 10, y, 100, 80), self,
                               @selector(preview:));
  [b setBezelStyle: NSRegularSquareBezelStyle];
  [b setImage: SSButtonIcon(@"preview")];
  [b setImagePosition: NSImageAbove];
  b = scanButton = SSButton(v, @"Scan", NSMakeRect(x + bw - 110, y, 100, 80), self,
                            @selector(scan:));
  [b setBezelStyle: NSRegularSquareBezelStyle];
  [b setImage: SSButtonIcon(@"scan")];
  [b setImagePosition: NSImageAbove];
  [b setKeyEquivalent: @"\r"];

  progress = [[[NSProgressIndicator alloc] initWithFrame:
                 NSMakeRect(x, WH - 32, bw, 14)] autorelease];
  [progress setIndeterminate: NO];
  [progress setMinValue: 0];
  [progress setMaxValue: 100];
  [v addSubview: progress];
  statusLabel = SSSmallLabel(v, @"", NSMakeRect(BED_X, WH - 30, BED_W, 14));

  [self refreshControls];
  [self refreshDevices: nil];
}

- (NSWindow *) window
{
  if (window == nil)
    [self build];
  return window;
}

- (void) show: (id)sender
{
  [[self window] makeKeyAndOrderFront: sender];
}

@end
