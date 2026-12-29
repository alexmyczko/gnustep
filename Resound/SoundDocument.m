#import "SoundDocument.h"
#import "SoundView.h"
#import "SoundFile.h"
#import "SoundEngine.h"
#import "AppController.h"
#import "UIUtil.h"
#include <math.h>

NSString *RSDocumentChangedNotification = @"RSDocumentChangedNotification";

/* application wide sound clipboard */
static NSData *clipData = nil;
static int clipChannels = 1;
static double clipRate = 44100;

/* convert interleaved samples between channel counts */
static NSData *convertChannels(NSData *src, int from, int to)
{
  long n, i;
  int c;
  const float *s;
  float *d;
  NSMutableData *out;
  if (from == to)
    return src;
  n = [src length] / sizeof(float) / from;
  out = [NSMutableData dataWithLength: n * to * sizeof(float)];
  s = [src bytes];
  d = [out mutableBytes];
  for (i = 0; i < n; i++)
    {
      if (to == 1)
        {
          float sum = 0;
          for (c = 0; c < from; c++)
            sum += s[i * from + c];
          d[i] = sum / from;
        }
      else
        for (c = 0; c < to; c++)
          d[i * to + c] = s[i * from + (from == 1 ? 0 : (c < from ? c : from - 1))];
    }
  return out;
}

/* resample interleaved data by linear interpolation */
static NSData *resample(NSData *src, int ch, double fromRate, double toRate)
{
  long n = [src length] / sizeof(float) / ch, m, i;
  const float *s = [src bytes];
  float *d;
  NSMutableData *out;
  int c;
  if (n == 0 || fromRate == toRate)
    return src;
  m = (long)floor(n * toRate / fromRate);
  out = [NSMutableData dataWithLength: m * ch * sizeof(float)];
  d = [out mutableBytes];
  for (i = 0; i < m; i++)
    {
      double pos = i * fromRate / toRate;
      long k = (long)pos;
      double fr = pos - k;
      for (c = 0; c < ch; c++)
        {
          float a = s[k * ch + c];
          float b = (k + 1 < n) ? s[(k + 1) * ch + c] : a;
          d[i * ch + c] = a + (b - a) * fr;
        }
    }
  return out;
}

@interface SoundDocument (Private)
- (void) changed;
@end

@implementation SoundDocument

- (id) initWithSamples: (NSData *)d channels: (int)ch rate: (double)r
                format: (int)fmt
{
  if ((self = [super init]))
    {
      data = d ? [d mutableCopy] : [NSMutableData new];
      channels = ch > 0 ? ch : 1;
      rate = r > 0 ? r : 44100;
      format = fmt;
      info = @"";
      name = [[[AppController shared] nextUntitledName] retain];
      undo = [NSUndoManager new];
      [undo setLevelsOfUndo: 20];
    }
  return self;
}

- (id) initWithContentsOfFile: (NSString *)p error: (NSString **)err
{
  NSMutableData *d = nil;
  int ch = 1, fmt = RSFormatLinear16;
  double r = 44100;
  NSString *inf = nil;

  if (!RSReadSoundFile(p, &d, &ch, &r, &fmt, &inf, err))
    {
      [self release];
      return nil;
    }
  if ((self = [super init]))
    {
      data = [d retain];
      channels = ch;
      rate = r;
      format = fmt;
      info = [inf copy];
      path = [p copy];
      undo = [NSUndoManager new];
      [undo setLevelsOfUndo: 20];
    }
  return self;
}

- (void) dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver: self];
  [window setDelegate: nil];
  [window release];
  [data release];
  [info release];
  [path release];
  [name release];
  [undo release];
  [super dealloc];
}

/* ---------------- accessors ------------------------------------------- */

- (const float *) samples { return [data bytes]; }
- (long) frames { return [data length] / sizeof(float) / channels; }
- (int) channels { return channels; }
- (double) rate { return rate; }
- (int) format { return format; }
- (NSString *) info { return info; }
- (NSString *) path { return path; }
- (NSWindow *) window { return window; }
- (SoundView *) view { return view; }
- (long) selectionStart { return selStart; }
- (long) selectionEnd { return selEnd; }
- (BOOL) isEdited { return [window isDocumentEdited]; }

- (NSString *) displayName
{
  return path ? [path lastPathComponent] : name;
}

- (void) setFormat: (int)fmt
{
  if (fmt == format)
    return;
  format = fmt;
  [window setDocumentEdited: YES];
  [self changed];
}

/* ---------------- window ---------------------------------------------- */

- (void) updateTitle
{
  if (path)
    [window setTitleWithRepresentedFilename: path];
  else
    [window setTitle: name];
}

- (void) buildWindow
{
  NSPoint o = [[AppController shared] nextWindowOrigin];
  NSRect fr = NSMakeRect(o.x, o.y, 620, 240);
  NSView *cv;

  window = RSMakeWindow(@"", fr, NSTitledWindowMask | NSClosableWindowMask
                        | NSMiniaturizableWindowMask | NSResizableWindowMask);
  [window setMinSize: NSMakeSize(260, 140)];
  [window setDelegate: self];
  cv = [window contentView];

  scroll = [[NSScrollView alloc] initWithFrame:
              NSMakeRect(0, 20, fr.size.width, fr.size.height - 20)];
  [scroll setHasHorizontalScroller: YES];
  [scroll setHasVerticalScroller: NO];
  [scroll setBorderType: NSBezelBorder];
  [scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  view = [[SoundView alloc] initWithFrame: [[scroll contentView] bounds]
                                 document: self];
  [scroll setDocumentView: view];
  [cv addSubview: scroll];
  [view release];
  [scroll release];

  status = [[NSTextField alloc] initWithFrame:
              NSMakeRect(4, 2, fr.size.width - 8, 16)];
  [status setEditable: NO];
  [status setSelectable: NO];
  [status setBezeled: NO];
  [status setDrawsBackground: NO];
  [status setFont: [NSFont systemFontOfSize: 10]];
  [status setAutoresizingMask: NSViewWidthSizable];
  [cv addSubview: status];
  [status release];

  [self updateTitle];
}

- (void) showWindow
{
  BOOL zoomedIn;
  if (window == nil)
    [self buildWindow];
  [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: view];
  zoomedIn = [[NSUserDefaults standardUserDefaults]
                boolForKey: RSPrefBeginZoomedIn];
  if (zoomedIn)
    [view setSamplesPerPixel: 1 centeredOn: 0];
  else
    [view zoomToFit];
  [self changed];
}

- (void) applyPreferences
{
  [view applyPreferences];
  [view updateFrameSize];
}

- (void) updateStatus
{
  NSString *s;
  long n = [self frames];
  if (selEnd > selStart)
    s = [NSString stringWithFormat:
                    @"Selection %ld - %ld  (%ld samples, %.4f s)     %ld samples   %@",
                  selStart, selEnd, selEnd - selStart,
                  (selEnd - selStart) / rate, n,
                  [view samplesPerPixel] >= 1
                    ? [NSString stringWithFormat: @"%.4g samples/pixel",
                                [view samplesPerPixel]]
                    : [NSString stringWithFormat: @"%.4g pixels/sample",
                                1 / [view samplesPerPixel]]];
  else
    s = [NSString stringWithFormat:
                    @"Cursor %ld  (%.4f s)     %ld samples   %@",
                  selStart, selStart / rate, n,
                  [view samplesPerPixel] >= 1
                    ? [NSString stringWithFormat: @"%.4g samples/pixel",
                                [view samplesPerPixel]]
                    : [NSString stringWithFormat: @"%.4g pixels/sample",
                                1 / [view samplesPerPixel]]];
  [status setStringValue: s];
}

- (void) changed
{
  [self updateStatus];
  [[NSNotificationCenter defaultCenter]
    postNotificationName: RSDocumentChangedNotification object: self];
}

- (void) setSelectionStart: (long)a end: (long)b
{
  long n = [self frames];
  if (a < 0) a = 0;
  if (b > n) b = n;
  if (a > n) a = n;
  if (b < a) b = a;
  if (a == selStart && b == selEnd)
    return;
  selStart = a;
  selEnd = b;
  [view setNeedsDisplay: YES];
  [self changed];
}

- (BOOL) isPlaying
{
  SoundEngine *e = [SoundEngine sharedEngine];
  return [e state] == RSEnginePlaying && [e owner] == self;
}

- (void) updatePlayhead
{
  SoundEngine *e = [SoundEngine sharedEngine];
  if ([self isPlaying])
    {
      long f = [e startFrame] + [e position];
      [view setPlayhead: f];
      if ([[NSUserDefaults standardUserDefaults] boolForKey: RSPrefAutoScroll])
        [view scrollFrameToVisible: f];
    }
  else
    [view setPlayhead: -1];
}

/* ---------------- window delegate ------------------------------------- */

- (void) windowDidBecomeMain: (NSNotification *)n
{
  [[AppController shared] setCurrentDocument: self];
}

- (void) windowDidResize: (NSNotification *)n
{
  [view updateFrameSize];
}

- (NSUndoManager *) windowWillReturnUndoManager: (NSWindow *)w
{
  return undo;
}

- (BOOL) closeAskingToSave
{
  if ([window isDocumentEdited])
    {
      int r;
      [window makeKeyAndOrderFront: nil];
      r = NSRunAlertPanel(@"Close",
                          @"Save changes to %@?", @"Save", @"Don't Save",
                          @"Cancel", [self displayName]);
      if (r == NSAlertOtherReturn)
        return NO;
      if (r == NSAlertDefaultReturn)
        {
          [self saveDocument: self];
          if ([window isDocumentEdited])
            return NO;
        }
    }
  return YES;
}

- (BOOL) windowShouldClose: (id)sender
{
  return [self closeAskingToSave];
}

- (void) windowWillClose: (NSNotification *)n
{
  [[SoundEngine sharedEngine] detachOwner: self];
  [undo removeAllActions];
  [[AppController shared] removeDocument: self];
}

- (void) closeDocument: (id)sender
{
  [window performClose: sender];
}

/* ---------------- saving ---------------------------------------------- */

- (BOOL) writeToPath: (NSString *)p
{
  NSString *err = nil;
  int used = format;
  if (!RSWriteSoundFile(p, [self samples], [self frames], channels, rate,
                        format, info, &used, &err))
    {
      NSRunAlertPanel(@"Save", @"Could not save %@: %@", @"OK", nil, nil,
                      p, err);
      return NO;
    }
  if (used != format)
    {
      NSRunAlertPanel(@"Save",
                      @"%@ files cannot hold %@ data; saved as %@.",
                      @"OK", nil, nil, [[p pathExtension] uppercaseString],
                      RSFormatName(format), RSFormatName(used));
      format = used;
    }
  [path autorelease];
  path = [p copy];
  [window setDocumentEdited: NO];
  [self updateTitle];
  [self changed];
  return YES;
}

- (void) saveDocumentAs: (id)sender
{
  NSSavePanel *sp = [NSSavePanel savePanel];
  NSString *dir = path ? [path stringByDeletingLastPathComponent]
                       : NSHomeDirectory();
  NSString *file = [self displayName];
  [sp setTitle: @"Save Sound"];
  [sp setAllowedFileTypes: RSSoundFileExtensions()];
  [sp setAllowsOtherFileTypes: NO];
  if ([sp runModalForDirectory: dir file: file] == NSOKButton)
    {
      NSString *p = [sp filename];
      if (![RSSoundFileExtensions() containsObject:
                                     [[p pathExtension] lowercaseString]])
        p = [p stringByAppendingPathExtension: @"snd"];
      [self writeToPath: p];
    }
}

- (void) saveDocument: (id)sender
{
  if (path == nil)
    [self saveDocumentAs: sender];
  else
    [self writeToPath: path];
}

- (void) revertDocumentToSaved: (id)sender
{
  NSMutableData *d = nil;
  int ch, fmt;
  double r;
  NSString *inf = nil, *err = nil;
  if (path == nil || ![window isDocumentEdited])
    return;
  if (NSRunAlertPanel(@"Revert", @"Revert to the saved version of %@?",
                      @"Revert", @"Cancel", nil, [self displayName])
      != NSAlertDefaultReturn)
    return;
  if (!RSReadSoundFile(path, &d, &ch, &r, &fmt, &inf, &err))
    {
      NSRunAlertPanel(@"Revert", @"Could not read %@: %@", @"OK", nil, nil,
                      path, err);
      return;
    }
  [data release];
  data = [d retain];
  channels = ch;
  rate = r;
  format = fmt;
  [info release];
  info = [inf copy];
  selStart = selEnd = 0;
  [undo removeAllActions];
  [window setDocumentEdited: NO];
  [view zoomToFit];
  [self changed];
}

/* ---------------- printing -------------------------------------------- */

- (void) print: (id)sender
{
  NSPrintInfo *pi = [NSPrintInfo sharedPrintInfo];
  NSSize ps = [pi paperSize];
  float w = ps.width - [pi leftMargin] - [pi rightMargin];
  SoundView *pv = [[SoundView alloc]
    initWithFrame: NSMakeRect(0, 0, w, 120 * channels + 16) document: self];
  NSPrintOperation *op;
  [pv setPrinting: YES];
  [pv setDisplayMode: [view displayMode]];
  [pv setShowTicks: [view showTicks]];
  [pv setShowZeroLine: [view showZeroLine]];
  [pv setShowAmplitude: [view showAmplitude]];
  [pv zoomToFit];
  op = [NSPrintOperation printOperationWithView: pv printInfo: pi];
  [op runOperation];
  [pv release];
}

/* ---------------- undo ------------------------------------------------ */

- (NSDictionary *) snapshot
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
    [[data copy] autorelease], @"data",
    [NSNumber numberWithInt: channels], @"channels",
    [NSNumber numberWithDouble: rate], @"rate",
    [NSNumber numberWithInt: format], @"format",
    [NSNumber numberWithLong: selStart], @"selStart",
    [NSNumber numberWithLong: selEnd], @"selEnd",
    [NSNumber numberWithBool: [window isDocumentEdited]], @"edited", nil];
}

- (void) restoreSnapshot: (NSDictionary *)st
{
  int oldCh = channels;
  long oldFrames = [self frames];
  [undo registerUndoWithTarget: self selector: @selector(restoreSnapshot:)
                        object: [self snapshot]];
  [data release];
  data = [[st objectForKey: @"data"] mutableCopy];
  channels = [[st objectForKey: @"channels"] intValue];
  rate = [[st objectForKey: @"rate"] doubleValue];
  format = [[st objectForKey: @"format"] intValue];
  selStart = [[st objectForKey: @"selStart"] longValue];
  selEnd = [[st objectForKey: @"selEnd"] longValue];
  [window setDocumentEdited: YES];
  if (oldCh != channels || oldFrames != [self frames])
    [view updateFrameSize];
  [view setNeedsDisplay: YES];
  [self changed];
}

- (void) beginEdit: (NSString *)actionName
{
  if ([self isPlaying])
    [[SoundEngine sharedEngine] stop];
  [undo registerUndoWithTarget: self selector: @selector(restoreSnapshot:)
                        object: [self snapshot]];
  [undo setActionName: actionName];
}

- (void) endEdit
{
  [window setDocumentEdited: YES];
  if (selEnd > [self frames]) selEnd = [self frames];
  if (selStart > selEnd) selStart = selEnd;
  [view updateFrameSize];
  [view setNeedsDisplay: YES];
  [self changed];
}

- (void) undoEdit: (id)sender
{
  if ([undo canUndo])
    [undo undo];
}

- (void) redoEdit: (id)sender
{
  if ([undo canRedo])
    [undo redo];
}

/* ---------------- edit primitives ------------------------------------- */

- (NSData *) samplesFrom: (long)a to: (long)b
{
  size_t fs = sizeof(float) * channels;
  return [data subdataWithRange: NSMakeRange(a * fs, (b - a) * fs)];
}

/* replace frames [a,b) with d (already in our channel layout) */
- (void) replaceFrom: (long)a to: (long)b with: (NSData *)d
{
  size_t fs = sizeof(float) * channels;
  [data replaceBytesInRange: NSMakeRange(a * fs, (b - a) * fs)
                  withBytes: [d bytes] length: [d length]];
}

/* range to process: the selection, or the whole sound when empty */
- (void) getRange: (long *)a : (long *)b
{
  if (selEnd > selStart)
    {
      *a = selStart;
      *b = selEnd;
    }
  else
    {
      *a = 0;
      *b = [self frames];
    }
}

- (BOOL) hasSelection
{
  return selEnd > selStart;
}

/* ---------------- Edit menu ------------------------------------------- */

- (void) copy: (id)sender
{
  if (![self hasSelection])
    return;
  [clipData release];
  clipData = [[self samplesFrom: selStart to: selEnd] retain];
  clipChannels = channels;
  clipRate = rate;
  [[NSPasteboard generalPasteboard] declareTypes:
     [NSArray arrayWithObject: NSStringPboardType] owner: nil];
  [[NSPasteboard generalPasteboard] setString:
     [NSString stringWithFormat: @"%ld samples of sound from %@",
               selEnd - selStart, [self displayName]]
                                      forType: NSStringPboardType];
}

- (void) delete: (id)sender
{
  if (![self hasSelection])
    return;
  [self beginEdit: @"Delete"];
  [self replaceFrom: selStart to: selEnd with: [NSData data]];
  selEnd = selStart;
  [self endEdit];
}

- (void) cut: (id)sender
{
  if (![self hasSelection])
    return;
  [self copy: sender];
  [self beginEdit: @"Cut"];
  [self replaceFrom: selStart to: selEnd with: [NSData data]];
  selEnd = selStart;
  [self endEdit];
}

- (void) paste: (id)sender
{
  NSData *d;
  long n;
  if (clipData == nil)
    return;
  d = convertChannels(clipData, clipChannels, channels);
  if (clipRate != rate)
    d = resample(d, channels, clipRate, rate);
  n = [d length] / sizeof(float) / channels;
  [self beginEdit: @"Paste"];
  [self replaceFrom: selStart to: selEnd with: d];
  selEnd = selStart + n;
  [self endEdit];
}

- (void) selectAll: (id)sender
{
  [self setSelectionStart: 0 end: [self frames]];
}

- (void) selectNone: (id)sender
{
  [self setSelectionStart: selStart end: selStart];
}

- (void) cropToSelection: (id)sender
{
  if (![self hasSelection])
    return;
  [self beginEdit: @"Crop"];
  [self replaceFrom: selEnd to: [self frames] with: [NSData data]];
  [self replaceFrom: 0 to: selStart with: [NSData data]];
  selEnd -= selStart;
  selStart = 0;
  [self endEdit];
  [view zoomToFit];
}

- (BOOL) validateMenuItem: (id)item
{
  SEL a = [item action];
  if (sel_isEqual(a, @selector(undoEdit:)))
    {
      [item setTitle: [undo canUndo] ? [undo undoMenuItemTitle] : @"Undo"];
      return [undo canUndo];
    }
  if (sel_isEqual(a, @selector(redoEdit:)))
    {
      [item setTitle: [undo canRedo] ? [undo redoMenuItemTitle] : @"Redo"];
      return [undo canRedo];
    }
  if (sel_isEqual(a, @selector(cut:)) || sel_isEqual(a, @selector(copy:)) || sel_isEqual(a, @selector(delete:))
      || sel_isEqual(a, @selector(cropToSelection:)) || sel_isEqual(a, @selector(zoomToSelection:))
      || sel_isEqual(a, @selector(selectNone:)))
    return [self hasSelection];
  if (sel_isEqual(a, @selector(paste:)))
    return clipData != nil;
  if (sel_isEqual(a, @selector(revertDocumentToSaved:)))
    return path != nil && [window isDocumentEdited];
  if (sel_isEqual(a, @selector(mixToMono:)))
    return channels > 1;
  if (sel_isEqual(a, @selector(makeStereo:)))
    return channels == 1;
  if (sel_isEqual(a, @selector(swapChannels:)))
    return channels == 2;
  if (sel_isEqual(a, @selector(togglePlay:)) || sel_isEqual(a, @selector(playSound:)))
    return [self frames] > 0;
  return YES;
}

/* ---------------- Tools menu ------------------------------------------ */

- (void) playSound: (id)sender
{
  SoundEngine *e = [SoundEngine sharedEngine];
  long a, b;
  if ([e state] != RSEngineIdle)
    return;
  if ([self hasSelection])
    {
      a = selStart;
      b = selEnd;
    }
  else
    {
      a = selStart < [self frames] ? selStart : 0;
      b = [self frames];
    }
  if (b <= a)
    return;
  if (![e playSamples: [self samples] + a * channels frames: b - a
             channels: channels rate: rate startFrame: a owner: self])
    NSBeep();
  else
    [[AppController shared] engineStarted];
}

- (void) togglePlay: (id)sender
{
  if ([self isPlaying])
    [[SoundEngine sharedEngine] stop];
  else
    [self playSound: sender];
}

- (long) visibleCenterFrame
{
  NSRect vr = [view visibleRect];
  return [view frameForX: NSMidX(vr)];
}

- (void) zoomIn: (id)sender
{
  long c = [self hasSelection] ? (selStart + selEnd) / 2
         : ([self frames] ? selStart : 0);
  NSRect vr = [view visibleRect];
  if (selStart < [view frameForX: NSMinX(vr)]
      || selStart > [view frameForX: NSMaxX(vr)])
    c = [self visibleCenterFrame];
  [view setSamplesPerPixel: [view samplesPerPixel] / 2 centeredOn: c];
  [self updateStatus];
}

- (void) zoomOut: (id)sender
{
  [view setSamplesPerPixel: [view samplesPerPixel] * 2
                centeredOn: [self visibleCenterFrame]];
  [self updateStatus];
}

- (void) zoomToSelection: (id)sender
{
  NSRect vr = [view visibleRect];
  if (![self hasSelection])
    return;
  [view setSamplesPerPixel: (selEnd - selStart) / (double)(NSWidth(vr) - 4)
                centeredOn: (selStart + selEnd) / 2];
  [self updateStatus];
}

- (void) showEntireSound: (id)sender
{
  [view zoomToFit];
  [self updateStatus];
}

- (void) toggleDisplayMode: (id)sender
{
  [view setDisplayMode: [view displayMode] == RSDisplayMinMax
                         ? RSDisplayOscilloscopic : RSDisplayMinMax];
}

- (void) toggleTicks: (id)sender
{
  [view setShowTicks: ![view showTicks]];
}

- (void) toggleZeroLine: (id)sender
{
  [view setShowZeroLine: ![view showZeroLine]];
}

- (void) toggleAmplitude: (id)sender
{
  [view setShowAmplitude: ![view showAmplitude]];
}

/* ---------------- Modules --------------------------------------------- */

typedef void (*RSProcFn)(float *s, long n, int ch, double rate,
                         const double *p);

static void procGain(float *s, long n, int ch, double r, const double *p)
{
  long i;
  for (i = 0; i < n * ch; i++)
    s[i] *= p[0];
}

static void procFadeIn(float *s, long n, int ch, double r, const double *p)
{
  long i;
  int c;
  for (i = 0; i < n; i++)
    for (c = 0; c < ch; c++)
      s[i * ch + c] *= n > 1 ? (double)i / (n - 1) : 1;
}

static void procFadeOut(float *s, long n, int ch, double r, const double *p)
{
  long i;
  int c;
  for (i = 0; i < n; i++)
    for (c = 0; c < ch; c++)
      s[i * ch + c] *= n > 1 ? 1 - (double)i / (n - 1) : 1;
}

static void procReverse(float *s, long n, int ch, double r, const double *p)
{
  long i;
  int c;
  for (i = 0; i < n / 2; i++)
    for (c = 0; c < ch; c++)
      {
        float t = s[i * ch + c];
        s[i * ch + c] = s[(n - 1 - i) * ch + c];
        s[(n - 1 - i) * ch + c] = t;
      }
}

static void procSilence(float *s, long n, int ch, double r, const double *p)
{
  memset(s, 0, n * ch * sizeof(float));
}

static void procRemoveDC(float *s, long n, int ch, double r, const double *p)
{
  long i;
  int c;
  for (c = 0; c < ch; c++)
    {
      double sum = 0;
      for (i = 0; i < n; i++)
        sum += s[i * ch + c];
      sum /= n ? n : 1;
      for (i = 0; i < n; i++)
        s[i * ch + c] -= sum;
    }
}

static void procEcho(float *s, long n, int ch, double r, const double *p)
{
  long d = (long)(p[0] / 1000.0 * r), i;
  int c;
  if (d < 1)
    return;
  for (i = d; i < n; i++)
    for (c = 0; c < ch; c++)
      s[i * ch + c] += p[1] / 100.0 * s[(i - d) * ch + c];
}

static void procSwap(float *s, long n, int ch, double r, const double *p)
{
  long i;
  for (i = 0; i < n; i++)
    {
      float t = s[i * 2];
      s[i * 2] = s[i * 2 + 1];
      s[i * 2 + 1] = t;
    }
}

- (void) process: (RSProcFn)fn name: (NSString *)n params: (const double *)p
{
  long a, b;
  [self getRange: &a : &b];
  if (b <= a)
    {
      NSBeep();
      return;
    }
  [self beginEdit: n];
  fn((float *)[data mutableBytes] + a * channels, b - a, channels, rate, p);
  [self endEdit];
}

- (float) peakFrom: (long)a to: (long)b
{
  const float *s = [self samples];
  float pk = 0;
  long i;
  for (i = a * channels; i < b * channels; i++)
    if (fabsf(s[i]) > pk)
      pk = fabsf(s[i]);
  return pk;
}

- (void) amplify: (id)sender
{
  double v[1] = { 0 };
  if (!RSRunParameterPanel(@"Amplify",
         @"Change the volume of the selection (or the whole sound) by a gain in decibels.",
         [NSArray arrayWithObject: @"Gain (dB):"], v, 1))
    return;
  v[0] = pow(10, v[0] / 20);
  [self process: procGain name: @"Amplify" params: v];
}

- (void) normalize: (id)sender
{
  long a, b;
  double v[1];
  float pk;
  [self getRange: &a : &b];
  pk = [self peakFrom: a to: b];
  if (pk <= 0)
    {
      NSBeep();
      return;
    }
  v[0] = 0.999 / pk;
  [self process: procGain name: @"Normalize" params: v];
}

- (void) fadeIn: (id)sender
{
  [self process: procFadeIn name: @"Fade In" params: NULL];
}

- (void) fadeOut: (id)sender
{
  [self process: procFadeOut name: @"Fade Out" params: NULL];
}

- (void) reverse: (id)sender
{
  [self process: procReverse name: @"Reverse" params: NULL];
}

- (void) invert: (id)sender
{
  double v[1] = { -1 };
  [self process: procGain name: @"Invert" params: v];
}

- (void) silence: (id)sender
{
  [self process: procSilence name: @"Silence" params: NULL];
}

- (void) removeDCOffset: (id)sender
{
  [self process: procRemoveDC name: @"Remove DC Offset" params: NULL];
}

- (void) swapChannels: (id)sender
{
  if (channels == 2)
    [self process: procSwap name: @"Swap Channels" params: NULL];
}

- (void) echo: (id)sender
{
  double v[2] = { 250, 40 };
  if (!RSRunParameterPanel(@"Echo",
         @"Add a feedback echo to the selection (or the whole sound).",
         [NSArray arrayWithObjects: @"Delay (ms):", @"Feedback (%):", nil],
         v, 2))
    return;
  if (v[0] <= 0 || v[1] < 0 || v[1] >= 100)
    {
      NSRunAlertPanel(@"Echo", @"Delay must be positive and feedback "
                      @"between 0 and 99%%.", @"OK", nil, nil);
      return;
    }
  [self process: procEcho name: @"Echo" params: v];
}

- (void) insertData: (NSData *)d name: (NSString *)n
{
  long len = [d length] / sizeof(float) / channels;
  [self beginEdit: n];
  [self replaceFrom: selStart to: selEnd with: d];
  selEnd = selStart + len;
  [self endEdit];
}

- (void) insertSilence: (id)sender
{
  double v[1] = { 1.0 };
  long n;
  if (!RSRunParameterPanel(@"Insert Silence",
         @"Insert silence at the cursor (replacing any selection).",
         [NSArray arrayWithObject: @"Seconds:"], v, 1))
    return;
  n = (long)(v[0] * rate);
  if (n <= 0 || v[0] > 3600)
    return;
  [self insertData: [NSMutableData dataWithLength: n * channels * sizeof(float)]
              name: @"Insert Silence"];
}

- (void) generateTone: (id)sender
{
  double v[3] = { 440, 1.0, 50 };
  long n, i;
  int c;
  NSMutableData *d;
  float *s;
  if (!RSRunParameterPanel(@"Generate Tone",
         @"Insert a sine tone at the cursor (replacing any selection).",
         [NSArray arrayWithObjects: @"Frequency (Hz):", @"Seconds:",
                  @"Amplitude (%):", nil], v, 3))
    return;
  n = (long)(v[1] * rate);
  if (n <= 0 || v[1] > 3600 || v[0] <= 0)
    return;
  d = [NSMutableData dataWithLength: n * channels * sizeof(float)];
  s = [d mutableBytes];
  for (i = 0; i < n; i++)
    {
      float x = v[2] / 100.0 * sin(2 * M_PI * v[0] * i / rate);
      for (c = 0; c < channels; c++)
        s[i * channels + c] = x;
    }
  [self insertData: d name: @"Generate Tone"];
}

- (void) changeSamplingRate: (id)sender
{
  double v[1];
  double old = rate;
  v[0] = rate;
  if (!RSRunParameterPanel(@"Change Sampling Rate",
         @"Resample the whole sound to a new sampling rate.",
         [NSArray arrayWithObject: @"New rate (Hz):"], v, 1))
    return;
  if (v[0] < 1000 || v[0] > 384000 || v[0] == rate)
    return;
  [self beginEdit: @"Change Sampling Rate"];
  [data setData: resample(data, channels, rate, v[0])];
  rate = v[0];
  selStart = (long)(selStart * rate / old);
  selEnd = (long)(selEnd * rate / old);
  [self endEdit];
  [view zoomToFit];
}

- (void) setChannels: (int)ch name: (NSString *)n
{
  NSData *d = convertChannels(data, channels, ch);
  [self beginEdit: n];
  [data setData: d];
  channels = ch;
  [self endEdit];
}

- (void) mixToMono: (id)sender
{
  if (channels > 1)
    [self setChannels: 1 name: @"Mix to Mono"];
}

- (void) makeStereo: (id)sender
{
  if (channels == 1)
    [self setChannels: 2 name: @"Make Stereo"];
}

@end
