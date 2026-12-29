#import "ConsolePanel.h"
#import "AppController.h"
#import "SoundDocument.h"
#import "SoundEngine.h"
#import "SoundView.h"
#import "UIUtil.h"
#include <math.h>

@implementation RSMeterView

- (void) setLevel: (float)l
{
  /* map to a 60 dB scale */
  float v = l > 0.001 ? 1 + log10f(l) / 3 : 0;
  if (v < 0) v = 0;
  if (v > 1) v = 1;
  if (v == level && holdCount == 0)
    return;
  level = v;
  if (v >= hold)
    {
      hold = v;
      holdCount = 30;
    }
  else if (holdCount > 0 && --holdCount == 0)
    hold = level;
  [self setNeedsDisplay: YES];
}

- (void) reset
{
  if (level == 0 && hold == 0)
    return;
  level = hold = 0;
  holdCount = 0;
  [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)r
{
  NSRect b = [self bounds];
  NSRect in = NSInsetRect(b, 3, 5);

  NSDrawGrayBezel(b, r);
  [[NSColor colorWithCalibratedWhite: 0.85 alpha: 1] set];
  NSRectFill(in);
  [[NSColor darkGrayColor] set];
  NSFrameRect(in);
  if (level > 0)
    {
      [[NSColor colorWithCalibratedWhite: 0.33 alpha: 1] set];
      NSRectFill(NSMakeRect(NSMinX(in) + 1, NSMinY(in) + 1,
                            (NSWidth(in) - 2) * level, NSHeight(in) - 2));
    }
  if (hold > 0)
    {
      float x = NSMinX(in) + 1 + (NSWidth(in) - 3) * hold;
      [[NSColor blackColor] set];
      NSRectFill(NSMakeRect(x, NSMinY(in) - 2, 2, NSHeight(in) + 4));
    }
}

@end

/* ------------------------------------------------------------------ */

static NSImage *transportImage(int kind)
{
  NSImage *img = [[NSImage alloc] initWithSize: NSMakeSize(26, 26)];
  NSBezierPath *p;
  [img lockFocus];
  [[NSColor clearColor] set];
  NSRectFill(NSMakeRect(0, 0, 26, 26));
  switch (kind)
    {
    case 0:   /* record */
      p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(3, 3, 20, 20)];
      [[NSColor colorWithCalibratedWhite: 0.85 alpha: 1] set];
      [p fill];
      [[NSColor blackColor] set];
      [p setLineWidth: 1.5];
      [p stroke];
      break;
    case 1:   /* play */
      p = [NSBezierPath bezierPath];
      [p moveToPoint: NSMakePoint(5, 2)];
      [p lineToPoint: NSMakePoint(24, 13)];
      [p lineToPoint: NSMakePoint(5, 24)];
      [p closePath];
      [[NSColor colorWithCalibratedWhite: 0.92 alpha: 1] set];
      [p fill];
      [[NSColor blackColor] set];
      [p setLineWidth: 1.5];
      [p stroke];
      break;
    case 2:   /* stop */
      p = [NSBezierPath bezierPathWithRect: NSMakeRect(4, 4, 18, 18)];
      [[NSColor colorWithCalibratedWhite: 0.92 alpha: 1] set];
      [p fill];
      [[NSColor blackColor] set];
      [p setLineWidth: 1.5];
      [p stroke];
      break;
    default:  /* pause */
      [[NSColor colorWithCalibratedWhite: 0.92 alpha: 1] set];
      NSRectFill(NSMakeRect(5, 3, 6, 20));
      NSRectFill(NSMakeRect(15, 3, 6, 20));
      [[NSColor blackColor] set];
      NSFrameRect(NSMakeRect(5, 3, 6, 20));
      NSFrameRect(NSMakeRect(15, 3, 6, 20));
      break;
    }
  [img unlockFocus];
  return [img autorelease];
}

static void setText(NSTextField *f, NSString *s)
{
  if (![[f stringValue] isEqual: s])
    [f setStringValue: s];
}

static void setEnabled(NSButton *b, BOOL flag)
{
  if ([b isEnabled] != flag)
    [b setEnabled: flag];
}

@implementation ConsolePanel

- (NSButton *) transportButton: (int)kind x: (float)x action: (SEL)a
                        parent: (NSView *)v
{
  NSButton *b = RSButton(v, @"", NSMakeRect(x, 36, 42, 54),
                         [AppController shared], a);
  [b setBezelStyle: NSRegularSquareBezelStyle];
  [b setImage: transportImage(kind)];
  [b setImagePosition: NSImageOnly];
  return b;
}

- (id) init
{
  if ((self = [super init]))
    {
      FlippedView *v;
      panel = RSMakePanel(@"Console", NSMakeSize(272, 98), &v);
      [panel setBecomesKeyOnlyIfNeeded: YES];
      [panel setFloatingPanel: YES];
      {
        NSRect sf = [[NSScreen mainScreen] visibleFrame];
        [panel setFrameTopLeftPoint: NSMakePoint(NSMaxX(sf) - 290, NSMaxY(sf) - 4)];
        [panel setFrameUsingName: @"ResoundConsole"];
        [panel setFrameAutosaveName: @"ResoundConsole"];
      }

      meter = [[RSMeterView alloc] initWithFrame: NSMakeRect(4, 4, 264, 26)];
      [v addSubview: meter];
      [meter release];

      posField = RSField(v, @"0", NSMakeRect(4, 38, 92, 22));
      [posField setAlignment: NSRightTextAlignment];
      [posField setTarget: self];
      [posField setAction: @selector(positionEdited:)];
      units = RSPopup(v, [NSArray arrayWithObjects: @"Samples", @"Seconds", nil],
                      NSMakeRect(4, 66, 92, 24), self, @selector(unitsChanged:));
      [units selectItemAtIndex: [[NSUserDefaults standardUserDefaults]
                                  integerForKey: @"RSConsoleUnits"]];

      recordButton = [self transportButton: 0 x: 100 action: @selector(record:)
                                    parent: v];
      playButton = [self transportButton: 1 x: 142
                                  action: @selector(startPlayback:) parent: v];
      stopButton = [self transportButton: 2 x: 184
                                  action: @selector(stopTransport:) parent: v];
      pauseButton = [self transportButton: 3 x: 226
                                   action: @selector(pauseTransport:) parent: v];
      [pauseButton setButtonType: NSPushOnPushOffButton];
      [recordButton setToolTip: @"Record (see Record Format)"];
      [playButton setToolTip: @"Play selection or from cursor"];
      [stopButton setToolTip: @"Stop"];
      [pauseButton setToolTip: @"Pause"];
    }
  return self;
}

- (void) show
{
  [panel orderFront: nil];
  [self refresh];
}

- (BOOL) showsSeconds
{
  return [units indexOfSelectedItem] == 1;
}

- (NSString *) formatFrame: (long)f rate: (double)r
{
  if ([self showsSeconds])
    return [NSString stringWithFormat: @"%.4f", f / r];
  return [NSString stringWithFormat: @"%ld", f];
}

- (void) refresh
{
  SoundEngine *e = [SoundEngine sharedEngine];
  SoundDocument *d = [[AppController shared] currentDocument];
  int st = [e state];
  NSText *editor = [panel fieldEditor: NO forObject: posField];
  BOOL editing = editor != nil && [panel firstResponder] == editor;

  if (![panel isVisible])
    return;
  if (st == RSEngineIdle)
    [meter reset];
  else
    [meter setLevel: [e isPaused] ? 0 : [e peak]];
  if (!editing)
    {
      if (st == RSEngineRecording)
        setText(posField, [self formatFrame: [e position]
                                       rate: [e recordRate]]);
      else if (st == RSEnginePlaying && [e owner])
        setText(posField, [self formatFrame: [e startFrame] + [e position]
                                       rate: [(SoundDocument *)[e owner] rate]]);
      else if (d)
        setText(posField, [self formatFrame: [d selectionStart]
                                       rate: [d rate]]);
      else
        setText(posField, @"");
    }
  setEnabled(recordButton, st == RSEngineIdle);
  setEnabled(playButton, st == RSEngineIdle && d != nil && [d frames] > 0);
  setEnabled(stopButton, st != RSEngineIdle);
  setEnabled(pauseButton, st != RSEngineIdle);
  if ([pauseButton state] != ([e isPaused] ? NSOnState : NSOffState))
    [pauseButton setState: [e isPaused] ? NSOnState : NSOffState];
}

- (void) positionEdited: (id)sender
{
  SoundDocument *d = [[AppController shared] currentDocument];
  long f;
  if (d == nil)
    return;
  f = [self showsSeconds] ? (long)llrint([posField doubleValue] * [d rate])
                          : (long)[posField doubleValue];
  [d setSelectionStart: f end: f];
  [[d view] scrollFrameToVisible: [d selectionStart]];
  [[d window] makeKeyAndOrderFront: nil];
}

- (void) unitsChanged: (id)sender
{
  [[NSUserDefaults standardUserDefaults]
    setInteger: [units indexOfSelectedItem] forKey: @"RSConsoleUnits"];
  [self refresh];
}

@end
