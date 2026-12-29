#import "BLToolBox.h"
#import "BLDocument.h"
#import "BLPagesView.h"
#import "BLStyles.h"
#include <stdlib.h>

static BLToolBox *shared = nil;

/* ---------------------------------------------------------------- */
/* little drawn icons for the palette buttons                        */

static NSImage *iconImage(int kind)
{
  NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(32, 32)]
                   autorelease];
  NSBezierPath *p;
  int i;

  [img lockFocus];
  switch (kind)
    {
    case 0:                     /* picture */
      [[NSColor whiteColor] set];
      NSRectFill(NSMakeRect(3, 6, 26, 20));
      [[NSColor colorWithCalibratedRed: 0.55 green: 0.75 blue: 1 alpha: 1] set];
      NSRectFill(NSMakeRect(4, 14, 24, 11));
      [[NSColor colorWithCalibratedRed: 0.2 green: 0.6 blue: 0.2 alpha: 1] set];
      p = [NSBezierPath bezierPath];
      [p moveToPoint: NSMakePoint(4, 7)];
      [p lineToPoint: NSMakePoint(13, 19)];
      [p lineToPoint: NSMakePoint(19, 12)];
      [p lineToPoint: NSMakePoint(22, 15)];
      [p lineToPoint: NSMakePoint(28, 7)];
      [p closePath];
      [p fill];
      [[NSColor yellowColor] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(20, 18, 5, 5)] fill];
      [[NSColor blackColor] set];
      NSFrameRect(NSMakeRect(3, 6, 26, 20));
      break;
    case 1:                     /* gradient banner */
      for (i = 0; i < 28; i++)
        {
          [[NSColor colorWithCalibratedWhite: i / 28.0 alpha: 1] set];
          NSRectFill(NSMakeRect(2 + i, 10, 1, 12));
        }
      [@"Aa" drawAtPoint: NSMakePoint(4, 10)
          withAttributes: [NSDictionary dictionaryWithObjectsAndKeys:
             [NSFont boldSystemFontOfSize: 10], NSFontAttributeName,
             [NSColor whiteColor], NSForegroundColorAttributeName, nil]];
      break;
    case 2:                     /* random colour stripe */
      srandom(7);
      for (i = 0; i < 28; i++)
        {
          [[NSColor colorWithCalibratedRed: (random() % 100) / 100.0
                                     green: (random() % 100) / 100.0
                                      blue: (random() % 100) / 100.0
                                     alpha: 1] set];
          NSRectFill(NSMakeRect(2 + i, 9, 1, 14));
        }
      break;
    case 3:                     /* rule */
      [[NSColor blackColor] set];
      NSRectFill(NSMakeRect(3, 17, 26, 2));
      NSRectFill(NSMakeRect(3, 13, 26, 1));
      break;
    case 4:                     /* calendar */
      [[NSColor whiteColor] set];
      NSRectFill(NSMakeRect(5, 4, 22, 22));
      [[NSColor colorWithCalibratedRed: 0.8 green: 0.1 blue: 0.1 alpha: 1] set];
      NSRectFill(NSMakeRect(5, 20, 22, 6));
      [[NSColor blackColor] set];
      NSFrameRect(NSMakeRect(5, 4, 22, 22));
      [@"15" drawAtPoint: NSMakePoint(9, 5)
          withAttributes: [NSDictionary dictionaryWithObject:
                             [NSFont boldSystemFontOfSize: 11]
                                                      forKey: NSFontAttributeName]];
      break;
    case 5:                     /* clock */
      [[NSColor whiteColor] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(4, 4, 24, 24)] fill];
      [[NSColor blackColor] set];
      [[NSBezierPath bezierPathWithOvalInRect: NSMakeRect(4, 4, 24, 24)] stroke];
      p = [NSBezierPath bezierPath];
      [p moveToPoint: NSMakePoint(16, 16)];
      [p lineToPoint: NSMakePoint(16, 25)];
      [p moveToPoint: NSMakePoint(16, 16)];
      [p lineToPoint: NSMakePoint(22, 13)];
      [p setLineWidth: 2];
      [p stroke];
      break;
    case 6:                     /* symbol */
      [@"§" drawAtPoint: NSMakePoint(9, 3)
         withAttributes: [NSDictionary dictionaryWithObject:
                            [BLStyles serifFontOfSize: 24 traits: 0]
                                                     forKey: NSFontAttributeName]];
      break;
    case 7:                     /* table */
      [[NSColor whiteColor] set];
      NSRectFill(NSMakeRect(3, 7, 26, 18));
      [[NSColor blackColor] set];
      NSFrameRect(NSMakeRect(3, 7, 26, 18));
      NSRectFill(NSMakeRect(3, 19, 26, 1));
      NSRectFill(NSMakeRect(3, 13, 26, 1));
      NSRectFill(NSMakeRect(12, 7, 1, 18));
      NSRectFill(NSMakeRect(20, 7, 1, 18));
      break;
    }
  [img unlockFocus];
  return img;
}

@implementation BLToolBox

+ (BLToolBox *) sharedToolBox
{
  if (shared == nil)
    shared = [BLToolBox new];
  return shared;
}

- (NSPanel *) panel
{
  if (panel == nil)
    {
      const char *titles[] = { "Image", "Banner", "Stripe", "Rule",
                               "Date", "Time", "Symbol", "Table" };
      SEL sels[] = { @selector(insertImage:), @selector(insertBanner:),
                     @selector(insertStripe:), @selector(insertRule:),
                     @selector(insertDate:), @selector(insertTime:),
                     @selector(showSymbols:), @selector(insertTable:) };
      int i;

      panel = [[NSPanel alloc]
                initWithContentRect: NSMakeRect(20, 400, 2 * 64, 4 * 60)
                          styleMask: NSTitledWindowMask | NSClosableWindowMask
                                     | NSUtilityWindowMask
                            backing: NSBackingStoreBuffered
                              defer: YES];
      [panel setTitle: @"Tool Box"];
      [panel setFloatingPanel: YES];
      [panel setBecomesKeyOnlyIfNeeded: YES];
      [panel setHidesOnDeactivate: YES];
      [panel setFrameAutosaveName: @"BLToolBox"];
      for (i = 0; i < 8; i++)
        {
          NSButton *b = [[NSButton alloc]
                          initWithFrame: NSMakeRect((i % 2) * 64,
                                                    (3 - i / 2) * 60, 64, 60)];
          [b setTitle: [NSString stringWithUTF8String: titles[i]]];
          [b setImage: iconImage(i)];
          [b setImagePosition: NSImageAbove];
          [b setFont: [NSFont systemFontOfSize: 10]];
          [b setTarget: self];
          [b setAction: sels[i]];
          [[panel contentView] addSubview: b];
          [b release];
        }
    }
  return panel;
}

- (void) show
{
  [[self panel] orderFront: nil];
}

static BLDocument *targetDoc(void)
{
  BLDocument *d = [BLDocument currentDocument];
  if (d == nil)
    NSBeep();
  return d;
}

static CGFloat columnWidth(BLDocument *d)
{
  return NSWidth([[d pagesView] textRectForPage: 0]);
}

/* ---------------------------------------------------------------- */
/* small modal prompt for banner text                                */

- (NSString *) promptFor: (NSString *)question default: (NSString *)def
{
  int r;
  if (textPrompt == nil)
    {
      NSButton *ok, *cancel;
      textPrompt = [[NSPanel alloc]
                     initWithContentRect: NSMakeRect(0, 0, 340, 110)
                               styleMask: NSTitledWindowMask
                                 backing: NSBackingStoreBuffered
                                   defer: YES];
      [textPrompt setTitle: @"Tool Box"];
      promptLabel = [[[NSTextField alloc]
                       initWithFrame: NSMakeRect(12, 76, 316, 20)] autorelease];
      [promptLabel setEditable: NO];
      [promptLabel setBezeled: NO];
      [promptLabel setDrawsBackground: NO];
      [[textPrompt contentView] addSubview: promptLabel];
      promptField = [[[NSTextField alloc]
                       initWithFrame: NSMakeRect(12, 46, 316, 24)] autorelease];
      [[textPrompt contentView] addSubview: promptField];
      ok = [[[NSButton alloc] initWithFrame: NSMakeRect(248, 10, 80, 26)]
             autorelease];
      [ok setTitle: @"OK"];
      [ok setKeyEquivalent: @"\r"];
      [ok setTarget: NSApp];
      [ok setAction: @selector(stopModal)];
      [ok setTag: 1];
      [[textPrompt contentView] addSubview: ok];
      cancel = [[[NSButton alloc] initWithFrame: NSMakeRect(160, 10, 80, 26)]
                 autorelease];
      [cancel setTitle: @"Cancel"];
      [cancel setKeyEquivalent: @"\e"];
      [cancel setTarget: NSApp];
      [cancel setAction: @selector(abortModal)];
      [[textPrompt contentView] addSubview: cancel];
    }
  [promptLabel setStringValue: question];
  [promptField setStringValue: def];
  [textPrompt center];
  [textPrompt makeFirstResponder: promptField];
  [promptField selectText: nil];
  r = [NSApp runModalForWindow: textPrompt];
  [textPrompt orderOut: nil];
  if (r != NSRunStoppedResponse)
    return nil;
  return [promptField stringValue];
}

/* ---------------------------------------------------------------- */
/* graphic objects                                                   */

- (void) insertImage: (id)sender
{
  BLDocument *d = targetDoc();
  NSOpenPanel *op;
  NSString *path;
  NSImage *img;

  if (d == nil)
    return;
  op = [NSOpenPanel openPanel];
  [op setTitle: @"Insert Image"];
  [op setAllowsMultipleSelection: NO];
  if ([op runModalForTypes: [NSImage imageFileTypes]] != NSOKButton)
    return;
  path = [op filename];
  img = [[[NSImage alloc] initWithContentsOfFile: path] autorelease];
  if (img == nil)
    {
      NSRunAlertPanel(@"Insert Image", @"Cannot read image %@",
                      @"OK", nil, nil, path);
      return;
    }
  [d insertAttachmentImage: img
                      data: [NSData dataWithContentsOfFile: path]
                  filename: [path lastPathComponent]
              ownParagraph: NO];
}

- (void) insertBanner: (id)sender
{
  BLDocument *d = targetDoc();
  NSString *text;
  CGFloat w;
  NSImage *img;
  NSDictionary *a;
  int i;

  if (d == nil)
    return;
  text = [self promptFor: @"Banner text:" default: @"Headline"];
  if (text == nil)
    return;
  w = floor(columnWidth(d));
  img = [[[NSImage alloc] initWithSize: NSMakeSize(w, 44)] autorelease];
  [img lockFocus];
  for (i = 0; i < (int)w; i++)
    {
      CGFloat t = i / w;
      /* black -> mid grey -> almost white, like a PostScript fill */
      [[NSColor colorWithCalibratedWhite: pow(t, 0.8) * 0.94 alpha: 1] set];
      NSRectFill(NSMakeRect(i, 0, 1, 44));
    }
  a = [NSDictionary dictionaryWithObjectsAndKeys:
         [BLStyles serifFontOfSize: 32 traits: 0], NSFontAttributeName,
         [NSColor whiteColor], NSForegroundColorAttributeName, nil];
  [text drawAtPoint: NSMakePoint(10, 4) withAttributes: a];
  [img unlockFocus];
  [d insertAttachmentImage: img data: nil filename: @"banner.tiff"
              ownParagraph: YES];
}

- (void) insertStripe: (id)sender
{
  BLDocument *d = targetDoc();
  NSString *text;
  CGFloat w;
  NSImage *img;
  NSDictionary *a;
  int i;

  if (d == nil)
    return;
  text = [self promptFor: @"Text over the colour stripe (may be empty):"
                 default: @"Random colors"];
  if (text == nil)
    return;
  w = floor(columnWidth(d));
  img = [[[NSImage alloc] initWithSize: NSMakeSize(w, 48)] autorelease];
  [img lockFocus];
  srandom(time(NULL));
  for (i = 0; i < (int)w; i += 2)
    {
      [[NSColor colorWithCalibratedRed: (random() % 1000) / 1000.0
                                 green: (random() % 1000) / 1000.0
                                  blue: (random() % 1000) / 1000.0
                                 alpha: 1] set];
      NSRectFill(NSMakeRect(i, 0, 2, 48));
    }
  if ([text length])
    {
      a = [NSDictionary dictionaryWithObjectsAndKeys:
             [BLStyles serifFontOfSize: 34 traits: 0], NSFontAttributeName,
             [NSColor yellowColor], NSForegroundColorAttributeName, nil];
      [text drawAtPoint: NSMakePoint(10, 6) withAttributes: a];
    }
  [img unlockFocus];
  [d insertAttachmentImage: img data: nil filename: @"stripe.tiff"
              ownParagraph: YES];
}

- (void) insertRule: (id)sender
{
  BLDocument *d = targetDoc();
  CGFloat w;
  NSImage *img;

  if (d == nil)
    return;
  w = floor(columnWidth(d));
  img = [[[NSImage alloc] initWithSize: NSMakeSize(w, 9)] autorelease];
  [img lockFocus];
  [[NSColor blackColor] set];
  NSRectFill(NSMakeRect(0, 5, w, 2));
  NSRectFill(NSMakeRect(0, 2, w, 1));
  [img unlockFocus];
  [d insertAttachmentImage: img data: nil filename: @"rule.tiff"
              ownParagraph: YES];
}

- (void) insertTable: (id)sender
{
  BLDocument *d = targetDoc();
  NSString *spec;
  int rows, cols, r, c;
  NSMutableString *s;
  NSMutableParagraphStyle *p;
  NSMutableArray *tabs;
  NSDictionary *ta;
  NSMutableDictionary *attrs;
  CGFloat w;

  if (d == nil)
    return;
  spec = [self promptFor: @"Tab-separated table: columns x rows"
                 default: @"3 x 3"];
  if (spec == nil)
    return;
  if (sscanf([spec UTF8String], "%d x %d", &cols, &rows) != 2
      && sscanf([spec UTF8String], "%dx%d", &cols, &rows) != 2)
    {
      NSBeep();
      return;
    }
  cols = MAX(1, MIN(cols, 12));
  rows = MAX(1, MIN(rows, 200));
  w = columnWidth(d);
  tabs = [NSMutableArray array];
  for (c = 1; c < cols; c++)
    [tabs addObject: [[[NSTextTab alloc] initWithType: NSLeftTabStopType
                                             location: floor(w * c / cols)]
                       autorelease]];
  p = [[NSMutableParagraphStyle new] autorelease];
  [p setTabStops: tabs];
  [p setParagraphSpacing: 2];
  s = [NSMutableString string];
  for (r = 0; r < rows; r++)
    {
      for (c = 0; c < cols; c++)
        {
          if (r == 0)
            [s appendFormat: @"Column %d", c + 1];
          if (c < cols - 1)
            [s appendString: @"\t"];
        }
      [s appendString: @"\n"];
    }
  ta = [[[d pagesView] activeTextView] typingAttributes];
  attrs = [[ta mutableCopy] autorelease];
  if ([attrs objectForKey: NSFontAttributeName] == nil)
    [attrs setObject: [BLStyles defaultFont] forKey: NSFontAttributeName];
  [attrs setObject: p forKey: NSParagraphStyleAttributeName];
  [attrs removeObjectForKey: BLStyleAttributeName];
  {
    NSMutableAttributedString *as = [[[NSMutableAttributedString alloc]
                                       initWithString: s attributes: attrs]
                                      autorelease];
    NSRange first = [s lineRangeForRange: NSMakeRange(0, 0)];
    [as addAttribute: NSFontAttributeName
               value: [[NSFontManager sharedFontManager]
                        convertFont: [attrs objectForKey: NSFontAttributeName]
                        toHaveTrait: NSBoldFontMask]
               range: first];
    [as addAttribute: NSUnderlineStyleAttributeName
               value: [NSNumber numberWithInt: NSUnderlineStyleSingle]
               range: NSMakeRange(first.location, first.length - 1)];
    [d insertAttributedString: as];
  }
}

/* ---------------------------------------------------------------- */
/* date, time                                                        */

- (void) insertPlain: (NSString *)s
{
  BLDocument *d = targetDoc();
  NSTextView *tv = [d textView];
  if (tv == nil)
    return;
  [d insertAttributedString:
       [[[NSAttributedString alloc] initWithString: s
                                        attributes: [tv typingAttributes]]
         autorelease]];
}

- (void) insertDate: (id)sender
{
  [self insertPlain: [[NSCalendarDate calendarDate]
                       descriptionWithCalendarFormat: @"%A, %B %e, %Y"]];
}

- (void) insertTime: (id)sender
{
  [self insertPlain: [[NSCalendarDate calendarDate]
                       descriptionWithCalendarFormat: @"%H:%M"]];
}

/* ---------------------------------------------------------------- */
/* symbol palette                                                    */

- (void) symbolClicked: (id)sender
{
  [self insertPlain: [sender title]];
}

- (void) showSymbols: (id)sender
{
  if (symbolPanel == nil)
    {
      NSString *syms = @"©®™§¶•†‡°±×÷€£¥¢…–—‘’“”«»‹›¼½¾¹²³µ"
        @"αβγδεθλπσΣΩ∞≈≠≤≥√∫∂∆←→↑↓↔⇒✓✗★☆♠♣♥♦☺☎✉✂";
      NSUInteger i, n = [syms length];
      int cols = 10;
      int rows = (n + cols - 1) / cols;
      NSFont *f = [BLStyles serifFontOfSize: 16 traits: 0];

      symbolPanel = [[NSPanel alloc]
                      initWithContentRect: NSMakeRect(160, 400, cols * 28,
                                                      rows * 28)
                                styleMask: NSTitledWindowMask
                                           | NSClosableWindowMask
                                           | NSUtilityWindowMask
                                  backing: NSBackingStoreBuffered
                                    defer: YES];
      [symbolPanel setTitle: @"Symbols"];
      [symbolPanel setFloatingPanel: YES];
      [symbolPanel setBecomesKeyOnlyIfNeeded: YES];
      [symbolPanel setHidesOnDeactivate: YES];
      for (i = 0; i < n; i++)
        {
          NSButton *b = [[NSButton alloc]
                          initWithFrame: NSMakeRect((i % cols) * 28,
                                                    (rows - 1 - i / cols) * 28,
                                                    28, 28)];
          [b setTitle: [syms substringWithRange: NSMakeRange(i, 1)]];
          [b setFont: f];
          [b setTarget: self];
          [b setAction: @selector(symbolClicked:)];
          [[symbolPanel contentView] addSubview: b];
          [b release];
        }
    }
  [symbolPanel orderFront: nil];
}

@end
