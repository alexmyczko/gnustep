#import "RecordFormatPanel.h"
#import "AppController.h"
#import "SoundEngine.h"
#import "SoundFile.h"
#import "UIUtil.h"

#define MIN_RATE 5000
#define MAX_RATE 96000

static int rates[] = { 8000, 8012, 11025, 16000, 22050, 32000, 44100, 48000,
                       96000 };
#define NRATES 9

@interface RecordFormatPanel (Private)
- (void) load;
- (void) store;
@end

@implementation RecordFormatPanel

- (id) init
{
  if ((self = [super init]))
    {
      FlippedView *v;
      NSMutableArray *rateNames = [NSMutableArray array];
      int i;

      for (i = 0; i < NRATES; i++)
        [rateNames addObject: [NSString stringWithFormat: @"%d Hz", rates[i]]];
      [rateNames addObject: @"User-Defined"];

      panel = RSMakePanel(@"Record Format", NSMakeSize(268, 366), &v);
      {
        NSRect sf = [[NSScreen mainScreen] visibleFrame];
        [panel setFrameTopLeftPoint: NSMakePoint(NSMinX(sf) + 140, NSMaxY(sf) - 4)];
        [panel setFrameUsingName: @"ResoundRecordFormat"];
        [panel setFrameAutosaveName: @"ResoundRecordFormat"];
      }

      RSBox(v, @"Data Format", NSMakeRect(8, 4, 252, 52));
      formatPopup = RSPopup(v, RSFormatNames(), NSMakeRect(22, 26, 224, 24),
                            self, @selector(changed:));

      RSBox(v, @"Sampling Rate", NSMakeRect(8, 58, 252, 84));
      ratePopup = RSPopup(v, rateNames, NSMakeRect(22, 80, 128, 24),
                          self, @selector(ratePopupChanged:));
      rateField = RSField(v, @"", NSMakeRect(156, 81, 90, 22));
      [rateField setTarget: self];
      [rateField setAction: @selector(changed:)];
      RSSmallLabel(v, [NSString stringWithFormat: @"Min: %d", MIN_RATE],
                   NSMakeRect(22, 110, 100, 14));
      RSSmallLabel(v, [NSString stringWithFormat: @"Max: %d.000000", MAX_RATE],
                   NSMakeRect(156, 110, 100, 14));

      RSBox(v, @"Input Gain", NSMakeRect(8, 144, 252, 88));
      RSLabel(v, @"Left", NSMakeRect(18, 166, 52, 18));
      RSLabel(v, @"Right", NSMakeRect(18, 186, 52, 18));
      RSLabel(v, @"Both", NSMakeRect(18, 206, 52, 18));
      leftSlider = RSSlider(v, NSMakeRect(74, 166, 172, 16), 0, 2, 1, self,
                            @selector(gainChanged:));
      rightSlider = RSSlider(v, NSMakeRect(74, 186, 172, 16), 0, 2, 1, self,
                             @selector(gainChanged:));
      bothSlider = RSSlider(v, NSMakeRect(74, 206, 172, 16), 0, 2, 1, self,
                            @selector(bothChanged:));

      RSBox(v, @"Channels", NSMakeRect(8, 236, 122, 64));
      channelRadios = RSRadioMatrix(v, [NSArray arrayWithObjects: @"Mono",
        @"Stereo", nil], NSMakeRect(30, 258, 90, 36), self, @selector(changed:));
      RSBox(v, @"Source", NSMakeRect(138, 236, 122, 64));
      sourceRadios = RSRadioMatrix(v, [NSArray arrayWithObjects: @"Microphone",
        @"Line", nil], NSMakeRect(144, 258, 112, 36), self, @selector(changed:));

      RSBox(v, @"Maximum Recording Length", NSMakeRect(8, 304, 252, 56));
      RSLabel(v, @"Seconds:", NSMakeRect(20, 330, 64, 18));
      maxField = RSField(v, @"", NSMakeRect(86, 328, 160, 22));
      [maxField setTarget: self];
      [maxField setAction: @selector(changed:)];

      [self load];
    }
  return self;
}

- (void) load
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  int idx = [u integerForKey: RSRecRateIndex];
  [formatPopup selectItemAtIndex: [u integerForKey: RSRecFormat]];
  if (idx < 0 || idx > NRATES)
    idx = 6;
  [ratePopup selectItemAtIndex: idx];
  [rateField setStringValue: [NSString stringWithFormat: @"%d",
                                       (int)[u integerForKey: RSRecRate]]];
  [rateField setEnabled: idx == NRATES];
  [leftSlider setFloatValue: [u floatForKey: RSRecGainL]];
  [rightSlider setFloatValue: [u floatForKey: RSRecGainR]];
  [bothSlider setFloatValue: ([u floatForKey: RSRecGainL]
                              + [u floatForKey: RSRecGainR]) / 2];
  [channelRadios selectCellAtRow: [u integerForKey: RSRecChannels] == 2 ? 1 : 0
                         column: 0];
  [sourceRadios selectCellAtRow: [u integerForKey: RSRecSource] column: 0];
  [maxField setStringValue: [NSString stringWithFormat: @"%g",
                                      [u doubleForKey: RSRecMaxSeconds]]];
  [self applyGain];
}

- (void) store
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  int idx = [ratePopup indexOfSelectedItem];
  int r = idx < NRATES ? rates[idx] : [rateField intValue];
  double max = [maxField doubleValue];
  if (r < MIN_RATE) r = MIN_RATE;
  if (r > MAX_RATE) r = MAX_RATE;
  if (max <= 0) max = 300;
  [rateField setStringValue: [NSString stringWithFormat: @"%d", r]];
  [maxField setStringValue: [NSString stringWithFormat: @"%g", max]];
  [u setInteger: [formatPopup indexOfSelectedItem] forKey: RSRecFormat];
  [u setInteger: idx forKey: RSRecRateIndex];
  [u setInteger: r forKey: RSRecRate];
  [u setFloat: [leftSlider floatValue] forKey: RSRecGainL];
  [u setFloat: [rightSlider floatValue] forKey: RSRecGainR];
  [u setInteger: [channelRadios selectedRow] == 1 ? 2 : 1
         forKey: RSRecChannels];
  [u setInteger: [sourceRadios selectedRow] forKey: RSRecSource];
  [u setDouble: max forKey: RSRecMaxSeconds];
}

- (void) applyGain
{
  [[SoundEngine sharedEngine] setGainLeft: [leftSlider floatValue]
                                    right: [rightSlider floatValue]];
}

- (void) changed: (id)sender
{
  [self store];
}

- (void) ratePopupChanged: (id)sender
{
  int idx = [ratePopup indexOfSelectedItem];
  [rateField setEnabled: idx == NRATES];
  if (idx < NRATES)
    [rateField setStringValue: [NSString stringWithFormat: @"%d", rates[idx]]];
  [self store];
}

- (void) gainChanged: (id)sender
{
  [bothSlider setFloatValue: ([leftSlider floatValue]
                              + [rightSlider floatValue]) / 2];
  [self applyGain];
  [self store];
}

- (void) bothChanged: (id)sender
{
  float delta = [bothSlider floatValue]
    - ([leftSlider floatValue] + [rightSlider floatValue]) / 2;
  [leftSlider setFloatValue: [leftSlider floatValue] + delta];
  [rightSlider setFloatValue: [rightSlider floatValue] + delta];
  [self applyGain];
  [self store];
}

- (void) show
{
  [self load];
  [panel makeKeyAndOrderFront: nil];
}

@end
