#import "SSDocument.h"
#import "SSPage.h"
#import "SSPageViews.h"
#import "SSImage.h"
#import "SSUtil.h"
#import "SSUnpaper.h"
#import "SSFilterPanel.h"
#import "SSOCR.h"
#import "SSOCRPanel.h"
#import "SSExport.h"

@interface SSDocument (Private)
- (void) refresh;
- (void) showText;
- (void) processQueue;
- (void) runUnpaper: (NSArray *)targets mode: (NSString *)mode;
- (void) runOCR: (NSArray *)targets;
- (void) status: (NSString *)s;
@end

@implementation SSDocument

- (id) init
{
  if ((self = [super init]) != nil)
    {
      pages = [NSMutableArray new];
      queue = [NSMutableArray new];
      current = -1;
    }
  return self;
}

- (void) dealloc
{
  [pages release];
  [queue release];
  [previewRep release];
  [window release];
  [super dealloc];
}

- (NSArray *) pages { return pages; }
- (int) currentIndex { return current; }
- (NSWindow *) window { return window; }
- (SSPageView *) pageView { return pageView; }
- (NSTextView *) textView { return textView; }
- (BOOL) isBusy { return busy; }

- (SSPage *) currentPage
{
  if (current < 0 || current >= (int)[pages count])
    return nil;
  return [pages objectAtIndex: current];
}

- (NSString *) windowNibName { return nil; }

/* ------------------------------------------------------------------ */
/* window                                                             */

- (NSScrollView *) scroller: (NSRect)r
{
  NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: r] autorelease];
  [sv setHasVerticalScroller: YES];
  [sv setHasHorizontalScroller: YES];
  [sv setBorderType: NSBezelBorder];
  [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  return sv;
}

- (void) makeWindowControllers
{
  NSRect fr = NSMakeRect(120, 80, 980, 700);
  NSView *cv;
  NSScrollView *ss, *ps, *ts;
  NSWindowController *wc;
  float bar = 32, h;
  NSSize cs;

  window = [[NSWindow alloc] initWithContentRect: fr
                                       styleMask: NSTitledWindowMask | NSClosableWindowMask
                                                | NSMiniaturizableWindowMask
                                                | NSResizableWindowMask
                                         backing: NSBackingStoreBuffered defer: NO];
  [window setMinSize: NSMakeSize(500, 300)];
  cv = [window contentView];
  h = fr.size.height - bar;

  split = [[[NSSplitView alloc] initWithFrame: NSMakeRect(0, bar, fr.size.width, h)]
            autorelease];
  [split setVertical: YES];
  [split setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

  ss = [self scroller: NSMakeRect(0, 0, 136, h)];
  [ss setHasHorizontalScroller: NO];
  cs = [ss contentSize];
  strip = [[[SSPageStrip alloc] initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)]
            autorelease];
  [strip setDelegate: self];
  [strip setAutoresizingMask: NSViewWidthSizable];
  [ss setDocumentView: strip];

  ps = [self scroller: NSMakeRect(0, 0, 520, h)];
  cs = [ps contentSize];
  pageView = [[[SSPageView alloc] initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)]
               autorelease];
  [ps setDocumentView: pageView];
  [[ps contentView] setPostsFrameChangedNotifications: YES];
  [[NSNotificationCenter defaultCenter]
    addObserver: self selector: @selector(clipResized:)
           name: NSViewFrameDidChangeNotification object: [ps contentView]];

  ts = [self scroller: NSMakeRect(0, 0, 310, h)];
  [ts setHasHorizontalScroller: NO];
  cs = [ts contentSize];
  textView = [[[NSTextView alloc] initWithFrame: NSMakeRect(0, 0, cs.width, cs.height)]
               autorelease];
  [textView setMinSize: NSMakeSize(0, cs.height)];
  [textView setMaxSize: NSMakeSize(1e7, 1e7)];
  [textView setVerticallyResizable: YES];
  [textView setHorizontallyResizable: NO];
  [textView setAutoresizingMask: NSViewWidthSizable];
  [[textView textContainer] setWidthTracksTextView: YES];
  [textView setRichText: NO];
  [textView setFont: [NSFont userFontOfSize: 12]];
  [textView setDelegate: self];
  [ts setDocumentView: textView];

  [split addSubview: ss];
  [split addSubview: ps];
  [split addSubview: ts];
  [cv addSubview: split];
  [split adjustSubviews];

  /* bottom bar */
  SSButton(cv, @"<", NSMakeRect(6, 4, 28, 24), self, @selector(previousPage:));
  SSButton(cv, @">", NSMakeRect(36, 4, 28, 24), self, @selector(nextPage:));
  pageLabel = SSLabel(cv, @"", NSMakeRect(70, 8, 110, 18));
  zoomPopup = SSPopup(cv, [NSArray arrayWithObjects: @"Fit width", @"25%", @"50%",
                             @"75%", @"100%", @"200%", nil],
                      NSMakeRect(184, 4, 100, 24), self, @selector(zoomChosen:));
  statusLabel = SSSmallLabel(cv, @"", NSMakeRect(292, 10, fr.size.width - 300, 14));
  [statusLabel setAutoresizingMask: NSViewWidthSizable];

  wc = [[[NSWindowController alloc] initWithWindow: window] autorelease];
  [wc setShouldCascadeWindows: YES];
  [self addWindowController: wc];
  [window setDelegate: (id)self];
  [self refresh];
  if ([pages count])
    [self selectPage: 0];
}

- (void) clipResized: (NSNotification *)n
{
  [pageView updateSize];
}

- (void) zoomChosen: (id)sender
{
  static float z[] = { 0, 0.25, 0.5, 0.75, 1, 2 };
  NSInteger i = [zoomPopup indexOfSelectedItem];
  [pageView setZoom: (i >= 0 && i < 6) ? z[i] : 0];
}

- (void) status: (NSString *)s
{
  [statusLabel setStringValue: s ? s : @""];
}

- (void) refresh
{
  SSPage *p = [self currentPage];
  [strip setPages: pages];
  [strip setSelected: current];
  [pageLabel setStringValue: [pages count]
    ? [NSString stringWithFormat: @"Page %d of %lu", current + 1, (unsigned long)[pages count]]
    : @"No pages"];
  if (previewRep)
    {
      [pageView setImageRep: previewRep];
      [pageView setBadge: @"PREVIEW - Apply to keep"];
    }
  else
    {
      [pageView setImageRep: [p image]];
      [pageView setBadge: nil];
    }
  if (p && !busy)
    [self status: [NSString stringWithFormat: @"%d x %d px, %d dpi, %@%@%@",
                            (int)[[p image] pixelsWide], (int)[[p image] pixelsHigh],
                            [p dpi], SSRepIsColor([p image]) ? @"color" : @"gray",
                            [p processed] ? @", processed" : @"",
                            [p confidence] >= 0
                              ? [NSString stringWithFormat: @", OCR confidence %d%%",
                                          [p confidence]] : @""]];
}

- (void) showText
{
  SSPage *p = [self currentPage];
  NSString *t = p ? [p text] : @"";
  if (![[textView string] isEqual: t])
    [textView setString: t];
}

- (void) selectPage: (int)i
{
  if (i < 0 || i >= (int)[pages count])
    i = [pages count] ? 0 : -1;
  if (previewRep)
    DESTROY(previewRep);
  current = i;
  [self refresh];
  [self showText];
}

- (void) pageStrip: (SSPageStrip *)s didSelect: (int)i
{
  [self selectPage: i];
}

- (void) pageStrip: (SSPageStrip *)s movePage: (int)from to: (int)to
{
  [self movePage: from to: to];
}

- (void) textDidChange: (NSNotification *)n
{
  SSPage *p = [self currentPage];
  if (p && [n object] == textView)
    {
      [p setText: [[[textView string] copy] autorelease]];
      [self updateChangeCount: NSChangeDone];
      [strip setNeedsDisplay: YES];
    }
}

- (void) windowWillClose: (NSNotification *)n
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
}

/* ------------------------------------------------------------------ */
/* undo-able page changes                                             */

static NSArray *copies(NSArray *a)
{
  NSMutableArray *m = [NSMutableArray arrayWithCapacity: [a count]];
  NSEnumerator *e = [a objectEnumerator];
  SSPage *p;
  while ((p = [e nextObject]) != nil)
    [m addObject: [[p copy] autorelease]];
  return m;
}

- (void) restorePages: (NSArray *)state
{
  [[self undoManager] registerUndoWithTarget: self
                                    selector: @selector(restorePages:)
                                      object: copies(pages)];
  [pages setArray: copies(state)];
  DESTROY(previewRep);
  if (current >= (int)[pages count])
    current = (int)[pages count] - 1;
  if (current < 0 && [pages count])
    current = 0;
  [self refresh];
  [self showText];
}

- (void) willChangePages: (NSString *)action
{
  [[self undoManager] registerUndoWithTarget: self
                                    selector: @selector(restorePages:)
                                      object: copies(pages)];
  [[self undoManager] setActionName: action];
}

- (void) insertPages: (NSArray *)p at: (int)i
{
  if ([p count] == 0)
    return;
  [self willChangePages: [p count] > 1 ? @"Add Pages" : @"Add Page"];
  if (i < 0 || i > (int)[pages count])
    i = (int)[pages count];
  [pages replaceObjectsInRange: NSMakeRange(i, 0) withObjectsFromArray: p];
  [self selectPage: i + (int)[p count] - 1];
}

- (void) addPages: (NSArray *)p
{
  [self insertPages: p at: (int)[pages count]];
}

- (void) movePage: (int)from to: (int)to
{
  SSPage *p;
  if (from < 0 || from >= (int)[pages count] || to < 0 || to >= (int)[pages count]
      || from == to)
    return;
  [self willChangePages: @"Move Page"];
  p = [[pages objectAtIndex: from] retain];
  [pages removeObjectAtIndex: from];
  [pages insertObject: p atIndex: to];
  [p release];
  [self selectPage: to];
}

/* ------------------------------------------------------------------ */
/* adding scans, automatic processing                                 */

- (void) addScannedImage: (NSBitmapImageRep *)rep dpi: (int)dpi
{
  SSPage *p = [SSPage pageWithImage: rep dpi: dpi];
  [self addPages: [NSArray arrayWithObject: p]];
  if ([[SSFilterPanel shared] autoRun] || [[SSOCRPanel shared] autoOCR])
    {
      [queue addObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
                           p, @"page", [NSNumber numberWithInt: 0], @"stage", nil]];
      [self processQueue];
    }
}

- (void) processQueue
{
  while (!busy && [queue count])
    {
      NSMutableDictionary *item = [queue objectAtIndex: 0];
      SSPage *p = [item objectForKey: @"page"];
      int stage = [[item objectForKey: @"stage"] intValue];
      if ([pages indexOfObjectIdenticalTo: p] == NSNotFound)
        {
          [queue removeObjectAtIndex: 0];
          continue;
        }
      if (stage == 0)
        {
          [item setObject: [NSNumber numberWithInt: 1] forKey: @"stage"];
          if ([[SSFilterPanel shared] autoRun])
            {
              [self runUnpaper: [NSArray arrayWithObject: p] mode: @"auto"];
              return;
            }
        }
      else if (stage == 1)
        {
          [item setObject: [NSNumber numberWithInt: 2] forKey: @"stage"];
          if ([[SSOCRPanel shared] autoOCR])
            {
              [self runOCR: [NSArray arrayWithObject: p]];
              return;
            }
        }
      else
        [queue removeObjectAtIndex: 0];
    }
}

/* ------------------------------------------------------------------ */
/* unpaper                                                            */

- (BOOL) checkIdle
{
  if (busy)
    {
      [self status: @"Busy - please wait for the running job"];
      NSBeep();
      return NO;
    }
  if ([self currentPage] == nil)
    {
      NSBeep();
      return NO;
    }
  return YES;
}

- (void) runUnpaper: (NSArray *)targets mode: (NSString *)mode
{
  NSMutableArray *imgs = [NSMutableArray array];
  NSEnumerator *e = [targets objectEnumerator];
  SSPage *p;
  while ((p = [e nextObject]) != nil)
    [imgs addObject: [p original]];
  busy = YES;
  [self status: [NSString stringWithFormat: @"unpaper: %lu page(s)...",
                          (unsigned long)[targets count]]];
  [SSUnpaper runOnImages: imgs dpi: [[targets objectAtIndex: 0] dpi]
                settings: [[SSFilterPanel shared] settings]
                  target: self action: @selector(unpaperDone:)
                 context: [NSDictionary dictionaryWithObjectsAndKeys:
                             targets, @"pages", mode, @"mode", nil]];
}

- (void) unpaperDone: (NSDictionary *)res
{
  NSDictionary *ctx = [res objectForKey: @"context"];
  NSArray *targets = [ctx objectForKey: @"pages"];
  NSString *mode = [ctx objectForKey: @"mode"];
  NSArray *imgs = [res objectForKey: @"images"];
  int st = [[res objectForKey: @"status"] intValue];
  NSString *log = [NSString stringWithFormat: @"$ unpaper %@\n%@",
                            [[res objectForKey: @"args"] componentsJoinedByString: @" "],
                            [res objectForKey: @"output"]];
  BOOL isAuto = [mode isEqual: @"auto"];
  NSUInteger i;

  busy = NO;
  [[SSFilterPanel shared] showLog: log];
  if (st != 0 || [imgs count] == 0)
    {
      NSString *msg = st != 0
        ? [NSString stringWithFormat: @"unpaper failed (status %d). See the log in the Filter panel.", st]
        : @"unpaper produced no output (sheet excluded, or test only?). See the log.";
      [self status: msg];
      if (!isAuto)
        SSAlert(@"unpaper", msg);
      [self processQueue];
      return;
    }
  if ([mode isEqual: @"preview"])
    {
      ASSIGN(previewRep, [imgs objectAtIndex: 0]);
      [self refresh];
      [self status: [NSString stringWithFormat: @"Preview: %d x %d px%@",
                              (int)[previewRep pixelsWide], (int)[previewRep pixelsHigh],
                              [imgs count] > 1 ? @" (first of several output pages)" : @""]];
      return;
    }

  [self willChangePages: @"unpaper"];
  DESTROY(previewRep);
  if ([imgs count] == [targets count])
    {
      for (i = 0; i < [imgs count]; i++)
        [[targets objectAtIndex: i] setProcessed: [imgs objectAtIndex: i]];
    }
  else
    {
      /* page count changed (split / combined pages): replace the pages */
      NSUInteger at = [pages indexOfObjectIdenticalTo: [targets objectAtIndex: 0]];
      int dpi = [[targets objectAtIndex: 0] dpi];
      NSMutableArray *np = [NSMutableArray array];
      NSEnumerator *e = [targets objectEnumerator];
      SSPage *p;
      while ((p = [e nextObject]) != nil)
        [pages removeObjectIdenticalTo: p];
      if (at == NSNotFound || at > [pages count])
        at = [pages count];
      for (i = 0; i < [imgs count]; i++)
        [np addObject: [SSPage pageWithImage: [imgs objectAtIndex: i] dpi: dpi]];
      [pages replaceObjectsInRange: NSMakeRange(at, 0) withObjectsFromArray: np];
      current = (int)at;
      if (isAuto && [queue count])
        {
          /* the new pages continue in the queue at the OCR stage */
          [queue removeObjectAtIndex: 0];
          for (i = [np count]; i > 0; i--)
            [queue insertObject: [NSMutableDictionary dictionaryWithObjectsAndKeys:
                                   [np objectAtIndex: i - 1], @"page",
                                   [NSNumber numberWithInt: 1], @"stage", nil]
                        atIndex: 0];
        }
    }
  [self updateChangeCount: NSChangeDone];
  [self refresh];
  [self showText];
  [self status: [NSString stringWithFormat: @"unpaper: %lu page(s) in, %lu outv",
                          (unsigned long)[targets count], (unsigned long)[imgs count]]];
  [self processQueue];
}

- (void) unpaperPreview: (id)sender
{
  if (![self checkIdle])
    return;
  [self runUnpaper: [NSArray arrayWithObject: [self currentPage]] mode: @"preview"];
}

- (void) endUnpaperPreview: (id)sender
{
  DESTROY(previewRep);
  [self refresh];
}

- (void) unpaperPage: (id)sender
{
  if (![self checkIdle])
    return;
  [self runUnpaper: [NSArray arrayWithObject: [self currentPage]] mode: @"apply"];
}

- (void) unpaperAllPages: (id)sender
{
  if (![self checkIdle])
    return;
  [self runUnpaper: [NSArray arrayWithArray: pages] mode: @"apply"];
}

/* ------------------------------------------------------------------ */
/* OCR                                                                */

- (void) runOCR: (NSArray *)targets
{
  NSMutableArray *reps = [NSMutableArray array], *dpis = [NSMutableArray array];
  NSEnumerator *e = [targets objectEnumerator];
  SSPage *p;
  while ((p = [e nextObject]) != nil)
    {
      [reps addObject: [p image]];
      [dpis addObject: [NSNumber numberWithInt: [p dpi]]];
    }
  busy = YES;
  [self status: [NSString stringWithFormat: @"OCR (%@): %lu page(s)...",
                          [SSOCR languageString: [[SSOCRPanel shared] settings]],
                          (unsigned long)[targets count]]];
  [SSOCR recognizeImages: reps dpis: dpis settings: [[SSOCRPanel shared] settings]
                  target: self action: @selector(ocrResult:) context: targets];
}

- (void) ocrResult: (NSDictionary *)d
{
  NSArray *targets = [d objectForKey: @"context"];
  if ([[d objectForKey: @"done"] boolValue])
    {
      busy = NO;
      if ([d objectForKey: @"error"])
        {
          [self status: [d objectForKey: @"error"]];
          SSAlert(@"OCR", [d objectForKey: @"error"]);
        }
      else
        {
          [self refresh];
          [self status: [NSString stringWithFormat: @"OCR done, %@ page(s)",
                                  [d objectForKey: @"count"]]];
        }
      [self processQueue];
      return;
    }
  {
    unsigned i = [[d objectForKey: @"index"] unsignedIntValue];
    SSPage *p = i < [targets count] ? [targets objectAtIndex: i] : nil;
    if (p == nil)
      return;
    [p setText: [d objectForKey: @"text"]];
    [p setHocr: [d objectForKey: @"hocr"]];
    [p setConfidence: [[d objectForKey: @"confidence"] intValue]];
    [self updateChangeCount: NSChangeDone];
    if (p == [self currentPage])
      [self showText];
    [strip setNeedsDisplay: YES];
    [self status: [NSString stringWithFormat: @"OCR: page %u of %@ done",
                            i + 1, [d objectForKey: @"count"]]];
  }
}

- (void) ocrPage: (id)sender
{
  if (![self checkIdle])
    return;
  [self runOCR: [NSArray arrayWithObject: [self currentPage]]];
}

- (void) ocrAllPages: (id)sender
{
  if (![self checkIdle])
    return;
  [self runOCR: [NSArray arrayWithArray: pages]];
}

/* ------------------------------------------------------------------ */
/* page menu                                                          */

- (void) deletePage: (id)sender
{
  if ([self currentPage] == nil)
    return;
  [self willChangePages: @"Delete Page"];
  [pages removeObjectAtIndex: current];
  [self selectPage: current < (int)[pages count] ? current : current - 1];
}

- (void) delete: (id)sender
{
  [self deletePage: sender];
}

- (void) movePageUp: (id)sender
{
  [self movePage: current to: current - 1];
}

- (void) movePageDown: (id)sender
{
  [self movePage: current to: current + 1];
}

- (void) rotate: (int)q
{
  SSPage *p = [self currentPage];
  if (p == nil)
    return;
  [self willChangePages: @"Rotate Page"];
  DESTROY(previewRep);
  /* keep the original in the same orientation so unpaper and revert
     work on what the user sees */
  [p setOriginal: SSRotateRep([p original], q)];
  if ([p processed])
    [p setProcessed: SSRotateRep([p processed], q)];
  [self refresh];
}

- (void) rotateLeft: (id)sender { [self rotate: 3]; }
- (void) rotateRight: (id)sender { [self rotate: 1]; }

- (void) revertPageToOriginal: (id)sender
{
  SSPage *p = [self currentPage];
  if (p == nil || [p processed] == nil)
    return;
  [self willChangePages: @"Revert Page"];
  [p setProcessed: nil];
  [self refresh];
}

- (void) previousPage: (id)sender
{
  if (current > 0)
    [self selectPage: current - 1];
}

- (void) nextPage: (id)sender
{
  if (current + 1 < (int)[pages count])
    [self selectPage: current + 1];
}

- (void) setPageDPI: (id)sender
{
  SSPage *p = [self currentPage];
  NSString *s;
  if (p == nil)
    return;
  s = SSAskString(@"Page Resolution", @"Resolution of this page in dpi:",
                  [NSString stringWithFormat: @"%d", [p dpi]]);
  if ([s intValue] > 0)
    {
      [self willChangePages: @"Set Resolution"];
      [p setDpi: [s intValue]];
      [self refresh];
    }
}

/* ------------------------------------------------------------------ */
/* import / export / pasteboard                                       */

- (NSArray *) pagesFromFile: (NSString *)path
{
  NSData *d = [NSData dataWithContentsOfFile: path];
  NSMutableArray *a = [NSMutableArray array];
  NSArray *reps;
  NSUInteger i;
  if (d == nil)
    return a;
  reps = [NSBitmapImageRep imageRepsWithData: d];
  if ([reps count] > 1)
    {
      /* multi-page TIFF */
      for (i = 0; i < [reps count]; i++)
        if ([[reps objectAtIndex: i] isKindOfClass: [NSBitmapImageRep class]])
          {
            NSBitmapImageRep *r = [reps objectAtIndex: i];
            int dpi = SSRepDPI(r);
            [a addObject: [SSPage pageWithImage: SSNormalizeRep(r)
                                            dpi: dpi > 72 ? dpi : 300]];
          }
      return a;
    }
  {
    NSBitmapImageRep *r = SSRepFromData(d);
    if (r)
      {
        int dpi = SSRepDPI(r);
        [a addObject: [SSPage pageWithImage: r dpi: dpi > 72 ? dpi : 300]];
      }
  }
  return a;
}

- (void) importImage: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSArray *types = [NSArray arrayWithObjects: @"png", @"jpg", @"jpeg", @"tif", @"tiff",
                      @"webp", @"pnm", @"pbm", @"pgm", @"ppm", @"bmp", @"gif", nil];
  NSMutableArray *np = [NSMutableArray array];
  NSEnumerator *e;
  NSString *f;
  [op setAllowsMultipleSelection: YES];
  [op setTitle: @"Import Images"];
  if ([op runModalForTypes: types] != NSOKButton)
    return;
  e = [[op filenames] objectEnumerator];
  while ((f = [e nextObject]) != nil)
    {
      NSArray *p = [self pagesFromFile: f];
      if ([p count] == 0)
        SSAlert(@"Import", [NSString stringWithFormat: @"Cannot read %@", f]);
      [np addObjectsFromArray: p];
    }
  [self addPages: np];
}

- (void) exportDocument: (id)sender
{
  if ([pages count] == 0)
    {
      NSBeep();
      return;
    }
  [SSExport runForDocument: self];
}

- (void) copy: (id)sender
{
  SSPage *p = [self currentPage];
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  if ([[window firstResponder] isKindOfClass: [NSTextView class]])
    {
      [(NSTextView *)[window firstResponder] copy: sender];
      return;
    }
  if (p == nil)
    return;
  [pb declareTypes: [NSArray arrayWithObjects: NSTIFFPboardType, NSStringPboardType, nil]
             owner: nil];
  [pb setData: [[p image] TIFFRepresentation] forType: NSTIFFPboardType];
  [pb setString: [p text] forType: NSStringPboardType];
}

- (void) paste: (id)sender
{
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  NSData *d;
  NSBitmapImageRep *r;
  if ([[window firstResponder] isKindOfClass: [NSTextView class]]
      && [[pb types] containsObject: NSStringPboardType]
      && ![[pb types] containsObject: NSTIFFPboardType])
    {
      [(NSTextView *)[window firstResponder] paste: sender];
      return;
    }
  d = [pb dataForType: NSTIFFPboardType];
  r = d ? SSRepFromData(d) : nil;
  if (r == nil)
    {
      if ([[window firstResponder] isKindOfClass: [NSTextView class]])
        [(NSTextView *)[window firstResponder] paste: sender];
      else
        NSBeep();
      return;
    }
  [self addPages: [NSArray arrayWithObject: [SSPage pageWithImage: r dpi: 0]]];
}

- (BOOL) validateMenuItem: (NSMenuItem *)it
{
  SEL a = [it action];
  BOOL have = [self currentPage] != nil;
  if (a == @selector(deletePage:) || a == @selector(rotateLeft:)
      || a == @selector(rotateRight:) || a == @selector(exportDocument:)
      || a == @selector(setPageDPI:) || a == @selector(copy:))
    return have;
  if (a == @selector(movePageUp:) || a == @selector(previousPage:))
    return have && current > 0;
  if (a == @selector(movePageDown:) || a == @selector(nextPage:))
    return have && current + 1 < (int)[pages count];
  if (a == @selector(revertPageToOriginal:))
    return [[self currentPage] processed] != nil;
  if (a == @selector(unpaperPreview:) || a == @selector(unpaperPage:)
      || a == @selector(unpaperAllPages:) || a == @selector(ocrPage:)
      || a == @selector(ocrAllPages:))
    return have && !busy;
  return [super validateMenuItem: it];
}

/* ------------------------------------------------------------------ */
/* file format: a directory bundle                                    */

- (NSFileWrapper *) bundleWrapper
{
  NSMutableDictionary *files = [NSMutableDictionary dictionary];
  NSMutableArray *list = [NSMutableArray array];
  NSDictionary *info;
  NSUInteger i;
  for (i = 0; i < [pages count]; i++)
    {
      SSPage *p = [pages objectAtIndex: i];
      NSString *b = [NSString stringWithFormat: @"page-%03u", (unsigned)i + 1];
      NSMutableDictionary *e = [NSMutableDictionary dictionary];
      NSString *f;
      f = [b stringByAppendingString: @"-orig.png"];
      [files setObject: [[[NSFileWrapper alloc] initRegularFileWithContents:
                            SSPNGData([p original])] autorelease] forKey: f];
      [e setObject: f forKey: @"Original"];
      if ([p processed])
        {
          f = [b stringByAppendingString: @"-proc.png"];
          [files setObject: [[[NSFileWrapper alloc] initRegularFileWithContents:
                                SSPNGData([p processed])] autorelease] forKey: f];
          [e setObject: f forKey: @"Processed"];
        }
      if ([[p text] length])
        {
          f = [b stringByAppendingString: @".txt"];
          [files setObject: [[[NSFileWrapper alloc] initRegularFileWithContents:
                                [[p text] dataUsingEncoding: NSUTF8StringEncoding]]
                              autorelease] forKey: f];
          [e setObject: f forKey: @"Text"];
        }
      if ([[p hocr] length])
        {
          f = [b stringByAppendingString: @".hocr"];
          [files setObject: [[[NSFileWrapper alloc] initRegularFileWithContents:
                                [[p hocr] dataUsingEncoding: NSUTF8StringEncoding]]
                              autorelease] forKey: f];
          [e setObject: f forKey: @"HOCR"];
        }
      [e setObject: [NSString stringWithFormat: @"%d", [p dpi]] forKey: @"DPI"];
      [e setObject: [NSString stringWithFormat: @"%d", [p confidence]] forKey: @"Confidence"];
      [list addObject: e];
    }
  info = [NSDictionary dictionaryWithObjectsAndKeys:
           @"1", @"Version", @"ScanStep", @"Creator", list, @"Pages", nil];
  [files setObject: [[[NSFileWrapper alloc] initRegularFileWithContents:
                        [[info description] dataUsingEncoding: NSUTF8StringEncoding]]
                      autorelease] forKey: @"Info.plist"];
  return [[[NSFileWrapper alloc] initDirectoryWithFileWrappers: files] autorelease];
}

- (BOOL) loadBundle: (NSString *)dir
{
  NSString *plist = [NSString stringWithContentsOfFile:
                       [dir stringByAppendingPathComponent: @"Info.plist"]];
  NSDictionary *info = [plist propertyList];
  NSEnumerator *e;
  NSDictionary *pd;
  NSMutableArray *np = [NSMutableArray array];
  if (![info isKindOfClass: [NSDictionary class]])
    return NO;
  e = [[info objectForKey: @"Pages"] objectEnumerator];
  while ((pd = [e nextObject]) != nil)
    {
      NSString *f;
      NSBitmapImageRep *o;
      SSPage *p;
      int dpi = [[pd objectForKey: @"DPI"] intValue];
      o = SSRepFromData([NSData dataWithContentsOfFile:
                           [dir stringByAppendingPathComponent: [pd objectForKey: @"Original"]]]);
      if (o == nil)
        continue;
      p = [SSPage pageWithImage: o dpi: dpi];
      if ((f = [pd objectForKey: @"Processed"]))
        [p setProcessed: SSRepFromData([NSData dataWithContentsOfFile:
                                          [dir stringByAppendingPathComponent: f]])];
      if ((f = [pd objectForKey: @"Text"]))
        [p setText: [NSString stringWithContentsOfFile:
                                [dir stringByAppendingPathComponent: f]
                                              encoding: NSUTF8StringEncoding error: NULL]];
      if ((f = [pd objectForKey: @"HOCR"]))
        [p setHocr: [NSString stringWithContentsOfFile:
                                [dir stringByAppendingPathComponent: f]
                                              encoding: NSUTF8StringEncoding error: NULL]];
      if ([pd objectForKey: @"Confidence"])
        [p setConfidence: [[pd objectForKey: @"Confidence"] intValue]];
      [np addObject: p];
    }
  [pages setArray: np];
  current = [pages count] ? 0 : -1;
  if (window)
    {
      [self refresh];
      [self showText];
    }
  return YES;
}

- (BOOL) writeToURL: (NSURL *)url ofType: (NSString *)type error: (NSError **)err
{
  NSString *path = [url path];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSFileWrapper *w = [self bundleWrapper];
  if ([fm fileExistsAtPath: path])
    [fm removeItemAtPath: path error: NULL];
  return [w writeToFile: path atomically: NO updateFilenames: NO];
}

- (BOOL) readFromURL: (NSURL *)url ofType: (NSString *)type error: (NSError **)err
{
  return [self loadBundle: [url path]];
}

/* older NSDocument entry points GNUstep may use */
- (BOOL) writeToFile: (NSString *)f ofType: (NSString *)t
{
  return [self writeToURL: [NSURL fileURLWithPath: f] ofType: t error: NULL];
}

- (BOOL) readFromFile: (NSString *)f ofType: (NSString *)t
{
  return [self loadBundle: f];
}

@end
