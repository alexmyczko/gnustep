#import "PrefsPanel.h"
#import "AppController.h"
#import "UIUtil.h"

static int ampValues[] = { 4, 8, 16, 32, 64 };

@interface PrefsPanel (Private)
- (void) revert: (id)sender;
@end

@implementation PrefsPanel

- (id) init
{
  if ((self = [super init]))
    {
      FlippedView *v;
      NSButton *b;

      panel = RSMakePanel(@"Preferences", NSMakeSize(540, 356), &v);

      RSBox(v, @"Attributes", NSMakeRect(10, 6, 256, 74));
      displayRadios = RSRadioMatrix(v, [NSArray arrayWithObjects:
        @"Min/Max Display", @"Oscilloscopic Display", nil],
        NSMakeRect(22, 30, 150, 40), nil, NULL);
      RSSmallLabel(v, @"Skips samples when zoomed out!",
                   NSMakeRect(180, 28, 82, 46));

      RSBox(v, @"Zoom", NSMakeRect(274, 6, 256, 74));
      zoomRadios = RSRadioMatrix(v, [NSArray arrayWithObjects:
        @"Begin Zoomed In", @"Begin Zoomed Out", nil],
        NSMakeRect(320, 30, 180, 40), nil, NULL);

      RSBox(v, @"Default Tick Display", NSMakeRect(10, 84, 256, 56));
      ticksSwitch = RSSwitch(v, @"Ticks", NSMakeRect(22, 110, 60, 18), nil, NULL);
      zeroSwitch = RSSwitch(v, @"Zero Line", NSMakeRect(86, 110, 86, 18), nil, NULL);
      ampSwitch = RSSwitch(v, @"Amplitude", NSMakeRect(172, 110, 90, 18), nil, NULL);

      RSBox(v, @"Default Tick Spacing", NSMakeRect(274, 84, 256, 112));
      RSLabel(v, @"Minor Tick  =", NSMakeRect(286, 116, 84, 18));
      minorField = RSField(v, @"", NSMakeRect(372, 114, 70, 22));
      unitsPopup = RSPopup(v, [NSArray arrayWithObjects: @"Samples",
                                       @"Seconds", nil],
                           NSMakeRect(448, 113, 76, 24), nil, NULL);
      RSLabel(v, @"Major Tick  =", NSMakeRect(286, 154, 84, 18));
      majorField = RSField(v, @"", NSMakeRect(372, 152, 70, 22));
      RSLabel(v, @"Minor Ticks", NSMakeRect(448, 154, 80, 18));

      RSBox(v, @"Default Amplitude Spacing", NSMakeRect(10, 144, 256, 56));
      ampPopup = RSPopup(v, [NSArray arrayWithObjects: @"4-Point", @"8-Point",
                                     @"16-Point", @"32-Point", @"64-Point", nil],
                         NSMakeRect(88, 168, 100, 24), nil, NULL);

      RSBox(v, @"Opening", NSMakeRect(10, 204, 256, 56));
      openPopup = RSPopup(v, [NSArray arrayWithObjects: @"Do Nothing",
                                      @"Show Inspector", @"Play Sound", nil],
                          NSMakeRect(68, 228, 140, 24), nil, NULL);

      RSBox(v, @"Window Scrolling", NSMakeRect(274, 200, 256, 60));
      autoScrollSwitch = RSSwitch(v, @"Auto-Scroll to Reflect Playing",
                                  NSMakeRect(300, 228, 220, 18), nil, NULL);
      [autoScrollSwitch setImagePosition: NSImageRight];

      [RSLabel(v, @"Attribute prefs apply to new sound windows",
               NSMakeRect(14, 270, 516, 18)) setAlignment: NSRightTextAlignment];
      RSButton(v, @"Revert", NSMakeRect(338, 316, 90, 26), self,
               @selector(revert:));
      b = RSButton(v, @"Okay", NSMakeRect(436, 316, 90, 26), self,
                   @selector(okay:));
      [b setKeyEquivalent: @"\r"];
      [b setImage: [NSImage imageNamed: @"common_ret"]];
      [b setImagePosition: NSImageRight];
      [self revert: nil];
    }
  return self;
}

- (void) revert: (id)sender
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  int amp = [u integerForKey: RSPrefAmplitudeSpacing], i, sel = 2;
  [displayRadios selectCellAtRow: [u integerForKey: RSPrefDisplayMode] column: 0];
  [zoomRadios selectCellAtRow: [u boolForKey: RSPrefBeginZoomedIn] ? 0 : 1 column: 0];
  [ticksSwitch setState: [u boolForKey: RSPrefShowTicks]];
  [zeroSwitch setState: [u boolForKey: RSPrefShowZeroLine]];
  [ampSwitch setState: [u boolForKey: RSPrefShowAmplitude]];
  [minorField setStringValue:
     [NSString stringWithFormat: @"%g", [u doubleForKey: RSPrefMinorTick]]];
  [unitsPopup selectItemAtIndex: [u integerForKey: RSPrefTickUnits]];
  [majorField setStringValue:
     [NSString stringWithFormat: @"%d", (int)[u integerForKey: RSPrefMajorTick]]];
  for (i = 0; i < 5; i++)
    if (ampValues[i] == amp)
      sel = i;
  [ampPopup selectItemAtIndex: sel];
  [openPopup selectItemAtIndex: [u integerForKey: RSPrefOpenAction]];
  [autoScrollSwitch setState: [u boolForKey: RSPrefAutoScroll]];
}

- (void) okay: (id)sender
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  double minor = [minorField doubleValue];
  int major = [majorField intValue];
  if (minor <= 0 || major < 2)
    {
      NSRunAlertPanel(@"Preferences", @"The minor tick must be positive and "
                      @"the major tick at least 2 minor ticks.",
                      @"OK", nil, nil);
      return;
    }
  [u setInteger: [displayRadios selectedRow] forKey: RSPrefDisplayMode];
  [u setBool: [zoomRadios selectedRow] == 0 forKey: RSPrefBeginZoomedIn];
  [u setBool: [ticksSwitch state] == NSOnState forKey: RSPrefShowTicks];
  [u setBool: [zeroSwitch state] == NSOnState forKey: RSPrefShowZeroLine];
  [u setBool: [ampSwitch state] == NSOnState forKey: RSPrefShowAmplitude];
  [u setDouble: minor forKey: RSPrefMinorTick];
  [u setInteger: [unitsPopup indexOfSelectedItem] forKey: RSPrefTickUnits];
  [u setInteger: major forKey: RSPrefMajorTick];
  [u setInteger: ampValues[[ampPopup indexOfSelectedItem]]
         forKey: RSPrefAmplitudeSpacing];
  [u setInteger: [openPopup indexOfSelectedItem] forKey: RSPrefOpenAction];
  [u setBool: [autoScrollSwitch state] == NSOnState forKey: RSPrefAutoScroll];
  [u synchronize];
  [panel orderOut: nil];
}

- (void) show
{
  [self revert: nil];
  if (![panel isVisible])
    [panel center];
  [panel makeKeyAndOrderFront: nil];
}

@end
