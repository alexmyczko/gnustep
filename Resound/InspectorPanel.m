#import "InspectorPanel.h"
#import "AppController.h"
#import "SoundDocument.h"
#import "SoundFile.h"
#import "UIUtil.h"
#include <math.h>

#define W 270
#define H 360

@implementation InspectorPanel

- (id) init
{
  if ((self = [super init]))
    {
      FlippedView *v, *a, *s;
      panel = RSMakePanel(@"Sound Inspector", NSMakeSize(W, H), &v);
      [panel setBecomesKeyOnlyIfNeeded: YES];
      {
        NSRect sf = [[NSScreen mainScreen] visibleFrame];
        [panel setFrameTopLeftPoint: NSMakePoint(NSMaxX(sf) - 290, NSMaxY(sf) - 140)];
        [panel setFrameUsingName: @"ResoundInspector"];
        [panel setFrameAutosaveName: @"ResoundInspector"];
      }

      modePopup = RSPopup(v, [NSArray arrayWithObjects: @"Attributes",
                                      @"Selection", nil],
                          NSMakeRect(W / 2 - 50, 8, 100, 24), self,
                          @selector(modeChanged:));
      RSBox(v, nil, NSMakeRect(-2, 38, W + 4, 2));

      /* Attributes */
      a = [[FlippedView alloc] initWithFrame: NSMakeRect(0, 42, W, H - 42)];
      RSLabel(a, @"Format", NSMakeRect(16, 10, 200, 18));
      formatPopup = RSPopup(a, RSFormatNames(), NSMakeRect(16, 30, 238, 24),
                            self, @selector(formatChanged:));
      RSLabel(a, @"Rate", NSMakeRect(16, 62, 150, 18));
      RSLabel(a, @"Channels", NSMakeRect(190, 62, 70, 18));
      rateField = RSReadOnlyField(a, @"", NSMakeRect(16, 82, 160, 22));
      channelsField = RSReadOnlyField(a, @"", NSMakeRect(190, 82, 64, 22));
      RSLabel(a, @"Total Samples Per Channel", NSMakeRect(16, 114, 238, 18));
      samplesField = RSReadOnlyField(a, @"", NSMakeRect(16, 134, 238, 22));
      RSLabel(a, @"Total Seconds", NSMakeRect(16, 166, 238, 18));
      secondsField = RSReadOnlyField(a, @"", NSMakeRect(16, 186, 238, 22));
      RSLabel(a, @"Info", NSMakeRect(16, 218, 238, 18));
      infoField = RSReadOnlyField(a, @"", NSMakeRect(16, 238, 238, 22));
      RSLabel(a, @"File", NSMakeRect(16, 270, 238, 18));
      fileField = RSReadOnlyField(a, @"", NSMakeRect(16, 290, 238, 22));
      attrView = a;

      /* Selection */
      s = [[FlippedView alloc] initWithFrame: NSMakeRect(0, 42, W, H - 42)];
      RSLabel(s, @"Start", NSMakeRect(16, 10, 110, 18));
      RSLabel(s, @"End", NSMakeRect(144, 10, 110, 18));
      startField = RSReadOnlyField(s, @"", NSMakeRect(16, 30, 110, 22));
      endField = RSReadOnlyField(s, @"", NSMakeRect(144, 30, 110, 22));
      RSLabel(s, @"Length (Samples)", NSMakeRect(16, 62, 238, 18));
      lenField = RSReadOnlyField(s, @"", NSMakeRect(16, 82, 238, 22));
      RSLabel(s, @"Length (Seconds)", NSMakeRect(16, 114, 238, 18));
      lenSecField = RSReadOnlyField(s, @"", NSMakeRect(16, 134, 238, 22));
      RSLabel(s, @"Peak Amplitude", NSMakeRect(16, 166, 238, 18));
      peakField = RSReadOnlyField(s, @"", NSMakeRect(16, 186, 238, 22));
      RSLabel(s, @"RMS Level", NSMakeRect(16, 218, 238, 18));
      rmsField = RSReadOnlyField(s, @"", NSMakeRect(16, 238, 238, 22));
      RSSmallLabel(s, @"With no selection, values are for the whole sound.",
                   NSMakeRect(16, 270, 238, 30));
      selView = s;

      [v addSubview: attrView];
    }
  return self;
}

- (void) show
{
  [panel orderFront: nil];
  [self refresh];
}

- (void) modeChanged: (id)sender
{
  NSView *v = [panel contentView];
  [attrView removeFromSuperview];
  [selView removeFromSuperview];
  [v addSubview: [modePopup indexOfSelectedItem] == 0 ? attrView : selView];
  [v setNeedsDisplay: YES];
  [self refresh];
}

- (void) formatChanged: (id)sender
{
  SoundDocument *d = [[AppController shared] currentDocument];
  [d setFormat: [formatPopup indexOfSelectedItem]];
}

static NSString *dB(double v)
{
  if (v <= 0)
    return @"-inf dBFS";
  return [NSString stringWithFormat: @"%.2f dBFS  (%.4f)", 20 * log10(v), v];
}

- (void) refresh
{
  SoundDocument *d = [[AppController shared] currentDocument];
  NSArray *all = [NSArray arrayWithObjects: rateField, channelsField,
    samplesField, secondsField, infoField, fileField, startField, endField,
    lenField, lenSecField, peakField, rmsField, nil];
  NSUInteger i;

  if (![panel isVisible])
    return;
  if (d == nil)
    {
      for (i = 0; i < [all count]; i++)
        [[all objectAtIndex: i] setStringValue: @""];
      [formatPopup setEnabled: NO];
      return;
    }
  [formatPopup setEnabled: YES];
  if ([modePopup indexOfSelectedItem] == 0)
    {
      [formatPopup selectItemAtIndex: [d format]];
      [rateField setStringValue:
         [NSString stringWithFormat: @"%.6f KHz", [d rate] / 1000.0]];
      [channelsField setStringValue:
         [NSString stringWithFormat: @"%d", [d channels]]];
      [samplesField setStringValue:
         [NSString stringWithFormat: @"%ld", [d frames]]];
      [secondsField setStringValue: RSFormatSeconds([d frames] / [d rate])];
      [infoField setStringValue: [d info] ? [d info] : @""];
      [fileField setStringValue: [d path] ? [d path] : @"(not saved)"];
    }
  else
    {
      long a = [d selectionStart], b = [d selectionEnd], f;
      const float *s = [d samples];
      int ch = [d channels];
      double pk = 0, sum = 0;
      if (b <= a)
        {
          a = 0;
          b = [d frames];
        }
      for (f = a * ch; f < b * ch; f++)
        {
          double v = s[f];
          if (fabs(v) > pk)
            pk = fabs(v);
          sum += v * v;
        }
      [startField setStringValue: [NSString stringWithFormat: @"%ld",
                                            [d selectionStart]]];
      [endField setStringValue: [NSString stringWithFormat: @"%ld",
                                          [d selectionEnd]]];
      [lenField setStringValue: [NSString stringWithFormat: @"%ld", b - a]];
      [lenSecField setStringValue: RSFormatSeconds((b - a) / [d rate])];
      [peakField setStringValue: dB(pk)];
      [rmsField setStringValue: dB(b > a ? sqrt(sum / ((b - a) * ch)) : 0)];
    }
}

@end
