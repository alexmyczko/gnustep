#import "SoundView.h"
#import "SoundDocument.h"
#import "AppController.h"
#include <math.h>

#define RULER_H 16
#define MIN_SPP (1.0 / 32.0)

@implementation SoundView

- (id) initWithFrame: (NSRect)r document: (SoundDocument *)d
{
  if ((self = [super initWithFrame: r]))
    {
      doc = d;
      spp = 1;
      playhead = -1;
      [self applyPreferences];
    }
  return self;
}

- (void) applyPreferences
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  displayMode = [u integerForKey: RSPrefDisplayMode];
  showTicks = [u boolForKey: RSPrefShowTicks];
  showZeroLine = [u boolForKey: RSPrefShowZeroLine];
  showAmplitude = [u boolForKey: RSPrefShowAmplitude];
  minorTick = [u doubleForKey: RSPrefMinorTick];
  tickUnits = [u integerForKey: RSPrefTickUnits];
  majorTick = [u integerForKey: RSPrefMajorTick];
  ampDivisions = [u integerForKey: RSPrefAmplitudeSpacing];
  if (minorTick <= 0)
    minorTick = 1000;
  if (majorTick < 2)
    majorTick = 10;
  if (ampDivisions < 2)
    ampDivisions = 16;
  [self setNeedsDisplay: YES];
}

- (BOOL) isOpaque { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)e { return YES; }

- (int) displayMode { return displayMode; }
- (void) setDisplayMode: (int)m { displayMode = m; [self setNeedsDisplay: YES]; }
- (BOOL) showTicks { return showTicks; }
- (void) setShowTicks: (BOOL)f { showTicks = f; [self setNeedsDisplay: YES]; }
- (BOOL) showZeroLine { return showZeroLine; }
- (void) setShowZeroLine: (BOOL)f { showZeroLine = f; [self setNeedsDisplay: YES]; }
- (BOOL) showAmplitude { return showAmplitude; }
- (void) setShowAmplitude: (BOOL)f { showAmplitude = f; [self setNeedsDisplay: YES]; }
- (void) setPrinting: (BOOL)f { printing = f; }

/* ---------------- geometry -------------------------------------------- */

- (double) samplesPerPixel { return spp; }

- (NSClipView *) clip
{
  id s = [self superview];
  return [s isKindOfClass: [NSClipView class]] ? s : nil;
}

- (void) updateFrameSize
{
  NSClipView *c = [self clip];
  NSSize vis = c ? [c bounds].size : [self frame].size;
  double w = ceil([doc frames] / spp) + 1;
  if (w < vis.width)
    w = vis.width;
  if (w > 8000000)
    w = 8000000;
  [self setFrameSize: NSMakeSize(w, vis.height)];
  [self setNeedsDisplay: YES];
}

- (void) setSamplesPerPixel: (double)s centeredOn: (long)frame
{
  NSClipView *c = [self clip];
  double maxSpp = [doc frames] / 16.0;
  if (maxSpp < 1)
    maxSpp = 1;
  if (s > maxSpp)
    s = maxSpp;
  if (s < MIN_SPP)
    s = MIN_SPP;
  spp = s;
  [self updateFrameSize];
  if (c)
    {
      NSRect b = [c bounds];
      float x = frame / spp - b.size.width / 2;
      float maxX = [self frame].size.width - b.size.width;
      if (x > maxX) x = maxX;
      if (x < 0) x = 0;
      [c scrollToPoint: NSMakePoint(x, 0)];
      [[c superview] reflectScrolledClipView: c];
    }
}

- (void) zoomToFit
{
  NSClipView *c = [self clip];
  float w = c ? [c bounds].size.width : [self frame].size.width;
  long n = [doc frames];
  if (w < 16)
    w = 16;
  spp = n > 0 ? n / (double)(w - 1) : 1;
  if (spp < MIN_SPP)
    spp = MIN_SPP;
  [self updateFrameSize];
  if (c)
    {
      [c scrollToPoint: NSZeroPoint];
      [[c superview] reflectScrolledClipView: c];
    }
}

- (void) scrollFrameToVisible: (long)frame
{
  NSClipView *c = [self clip];
  NSRect b;
  float x;
  if (c == nil)
    return;
  b = [c bounds];
  x = frame / spp;
  if (x < NSMinX(b) || x > NSMaxX(b) - 2)
    {
      float nx = x - 4;
      float maxX = [self frame].size.width - b.size.width;
      if (nx > maxX) nx = maxX;
      if (nx < 0) nx = 0;
      [c scrollToPoint: NSMakePoint(nx, 0)];
      [[c superview] reflectScrolledClipView: c];
    }
}

- (long) frameForX: (float)x
{
  long f = (long)floor(x * spp + 0.5);
  if (f < 0) f = 0;
  if (f > [doc frames]) f = [doc frames];
  return f;
}

- (float) xForFrame: (long)f
{
  return floor(f / spp) + 0.5;
}

- (void) setPlayhead: (long)f
{
  if (f == playhead)
    return;
  if (playhead >= 0)
    [self setNeedsDisplayInRect:
            NSMakeRect([self xForFrame: playhead] - 2, 0, 4, [self bounds].size.height)];
  playhead = f;
  if (playhead >= 0)
    [self setNeedsDisplayInRect:
            NSMakeRect([self xForFrame: playhead] - 2, 0, 4, [self bounds].size.height)];
}

/* ---------------- drawing --------------------------------------------- */

- (float) rulerHeight
{
  return showTicks ? RULER_H : 0;
}

- (NSString *) tickLabel: (long)frame
{
  if (tickUnits == 1)
    return [NSString stringWithFormat: @"%.4gs", frame / [doc rate]];
  return [NSString stringWithFormat: @"%ld", frame];
}

- (void) drawTicksInRect: (NSRect)r
{
  double minorF = minorTick * (tickUnits == 1 ? [doc rate] : 1);
  long first, k;
  NSDictionary *attrs = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSFont systemFontOfSize: 9], NSFontAttributeName,
    [NSColor blackColor], NSForegroundColorAttributeName, nil];
  float lastLabelX = -1e9;

  [[NSColor colorWithCalibratedWhite: 0.85 alpha: 1] set];
  NSRectFill(NSMakeRect(NSMinX(r), 0, NSWidth(r), RULER_H));
  [[NSColor darkGrayColor] set];
  NSRectFill(NSMakeRect(NSMinX(r), RULER_H - 1, NSWidth(r), 1));

  if (minorF < 1e-9)
    return;
  /* keep at least 4 px between minor ticks ... */
  while (minorF / spp < 4)
    minorF *= majorTick;
  /* ... and, when zoomed far in, no more than ~100 px (down to 1 sample) */
  while (minorF / spp > 100 && minorF / majorTick >= 1)
    minorF /= majorTick;
  first = (long)floor((NSMinX(r) - 60) * spp / minorF);
  if (first < 0)
    first = 0;
  [[NSColor blackColor] set];
  for (k = first; ; k++)
    {
      double f = k * minorF;
      float x = floor(f / spp) + 0.5;
      BOOL major = (k % majorTick) == 0;
      if (x > NSMaxX(r) + 1 || f > [doc frames])
        break;
      NSRectFill(NSMakeRect(x - 0.5, RULER_H - 1 - (major ? 9 : 4), 1,
                            major ? 9 : 4));
      if ((major || minorF / spp >= 70) && x - lastLabelX > 70)
        {
          [[self tickLabel: (long)f] drawAtPoint: NSMakePoint(x + 2, 0)
                                  withAttributes: attrs];
          lastLabelX = x;
        }
    }
}

- (void) drawRect: (NSRect)r
{
  NSRect b = [self bounds];
  const float *s = [doc samples];
  long n = [doc frames];
  int ch = [doc channels], c;
  float ruler = [self rulerHeight];
  float laneH = (b.size.height - ruler) / (ch > 0 ? ch : 1);
  long selA = [doc selectionStart], selB = [doc selectionEnd];
  int x0 = (int)floor(NSMinX(r)), x1 = (int)ceil(NSMaxX(r));
  int x;

  [[NSColor whiteColor] set];
  NSRectFill(r);

  /* selection */
  if (selB > selA)
    {
      float sx = selA / spp, ex = selB / spp;
      if (ex - sx < 1)
        ex = sx + 1;
      [[NSColor colorWithCalibratedWhite: printing ? 0.85 : 0.667 alpha: 1] set];
      NSRectFill(NSIntersectionRect(r, NSMakeRect(sx, ruler, ex - sx,
                                                  b.size.height - ruler)));
    }

  for (c = 0; c < ch; c++)
    {
      float top = b.size.height - c * laneH;
      float mid = top - laneH / 2;
      float half = laneH / 2 - 2;

      if (showAmplitude)
        {
          int i;
          [[NSColor colorWithCalibratedWhite: 0.80 alpha: 1] set];
          for (i = 1; i < ampDivisions; i++)
            {
              float y = floor(top - 2 - i * (2 * half) / ampDivisions) + 0.5;
              if (i == ampDivisions / 2 && showZeroLine)
                continue;
              NSRectFill(NSMakeRect(x0, y - 0.5, x1 - x0, 1));
            }
        }
      if (showZeroLine)
        {
          [[NSColor grayColor] set];
          NSRectFill(NSMakeRect(x0, floor(mid), x1 - x0, 1));
        }
      if (c > 0)
        {
          [[NSColor darkGrayColor] set];
          NSRectFill(NSMakeRect(x0, floor(top), x1 - x0, 1));
        }
      if (n == 0)
        continue;

      [[NSColor blackColor] set];
      if (spp <= 1.0 || displayMode == RSDisplayOscilloscopic)
        {
          /* connect individual samples (one per pixel when zoomed out) */
          NSBezierPath *p = [NSBezierPath bezierPath];
          double step = spp > 1 ? spp : 1, fd, f1;
          BOOL first = YES;
          [p setLineWidth: 1];
          fd = floor((x0 - 1) * spp);
          f1 = ceil((x1 + 1) * spp);
          if (fd < 0) fd = 0;
          if (f1 > n - 1) f1 = n - 1;
          for (; fd <= f1; fd += step)
            {
              long f = (long)fd;
              NSPoint pt = NSMakePoint(f / spp + 0.5, mid + s[f * ch + c] * half);
              if (first)
                [p moveToPoint: pt];
              else
                [p lineToPoint: pt];
              first = NO;
              if (spp < 0.2)
                NSRectFill(NSMakeRect(pt.x - 1.5, pt.y - 1.5, 3, 3));
            }
          [p stroke];
        }
      else
        {
          for (x = x0; x < x1; x++)
            {
              long a = (long)floor(x * spp), e = (long)floor((x + 1) * spp), f;
              float mn = 1e9, mx = -1e9;
              if (a >= n)
                break;
              if (e > n) e = n;
              if (e <= a) e = a + 1;
              for (f = a; f < e; f++)
                {
                  float v = s[f * ch + c];
                  if (v < mn) mn = v;
                  if (v > mx) mx = v;
                }
              if (mn < -1) mn = -1;
              if (mx > 1) mx = 1;
              NSRectFill(NSMakeRect(x, floor(mid + mn * half), 1,
                                    floor(mid + mx * half) - floor(mid + mn * half) + 1));
            }
        }
    }

  /* cursor (empty selection) */
  if (selB == selA && !printing)
    {
      [[NSColor blackColor] set];
      NSRectFill(NSMakeRect(floor(selA / spp), ruler, 1, b.size.height - ruler));
    }
  if (playhead >= 0)
    {
      [[NSColor colorWithCalibratedRed: 0.75 green: 0 blue: 0 alpha: 1] set];
      NSRectFill(NSMakeRect(floor(playhead / spp) - 0.5, ruler, 2,
                            b.size.height - ruler));
    }
  if (showTicks)
    [self drawTicksInRect: r];
}

/* ---------------- events ---------------------------------------------- */

- (void) mouseDown: (NSEvent *)e
{
  NSPoint p = [self convertPoint: [e locationInWindow] fromView: nil];
  long f = [self frameForX: p.x];
  long anchor;
  long a = [doc selectionStart], b = [doc selectionEnd];

  [[self window] makeFirstResponder: self];
  if ([e clickCount] == 2)
    {
      [doc setSelectionStart: 0 end: [doc frames]];
      return;
    }
  if ([e modifierFlags] & NSShiftKeyMask)
    {
      anchor = (labs(f - a) > labs(f - b)) ? a : b;
      [doc setSelectionStart: MIN(anchor, f) end: MAX(anchor, f)];
    }
  else
    {
      anchor = f;
      [doc setSelectionStart: f end: f];
    }
  for (;;)
    {
      NSEvent *ev = [[self window] nextEventMatchingMask:
        NSLeftMouseDraggedMask | NSLeftMouseUpMask | NSPeriodicMask];
      if ([ev type] == NSLeftMouseUp)
        break;
      if ([ev type] == NSLeftMouseDragged)
        {
          [self autoscroll: ev];
          p = [self convertPoint: [ev locationInWindow] fromView: nil];
          f = [self frameForX: p.x];
          [doc setSelectionStart: MIN(anchor, f) end: MAX(anchor, f)];
        }
    }
}

- (void) keyDown: (NSEvent *)e
{
  NSString *chars = [e charactersIgnoringModifiers];
  unichar k = [chars length] ? [chars characterAtIndex: 0] : 0;
  long a = [doc selectionStart], b = [doc selectionEnd];
  long step = (long)ceil(spp);
  BOOL shift = ([e modifierFlags] & NSShiftKeyMask) != 0;

  if (step < 1)
    step = 1;
  switch (k)
    {
    case ' ':
      [doc togglePlay: self];
      break;
    case '+':
    case '=':
      [doc zoomIn: self];
      break;
    case '-':
      [doc zoomOut: self];
      break;
    case '0':
      [doc showEntireSound: self];
      break;
    case NSLeftArrowFunctionKey:
      if (shift)
        [doc setSelectionStart: MAX(0, a - step) end: b];
      else
        [doc setSelectionStart: MAX(0, a - step) end: MAX(0, a - step)];
      [self scrollFrameToVisible: [doc selectionStart]];
      break;
    case NSRightArrowFunctionKey:
      if (shift)
        [doc setSelectionStart: a end: MIN([doc frames], b + step)];
      else
        {
          long f = MIN([doc frames], b + step);
          [doc setSelectionStart: f end: f];
        }
      [self scrollFrameToVisible: [doc selectionEnd]];
      break;
    case NSHomeFunctionKey:
      [doc setSelectionStart: 0 end: 0];
      [self scrollFrameToVisible: 0];
      break;
    case NSEndFunctionKey:
      [doc setSelectionStart: [doc frames] end: [doc frames]];
      [self scrollFrameToVisible: [doc frames]];
      break;
    case NSDeleteCharacter:
    case NSBackspaceCharacter:
    case NSDeleteFunctionKey:
      [doc delete: self];
      break;
    default:
      [super keyDown: e];
    }
}

@end
