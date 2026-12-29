/* Resound.app - a GNUstep recreation of Sean Luke's Resound 2.5,
 * "A Modular Sound Editor" for NeXTSTEP/OPENSTEP.
 *
 * Panels (as in the original): Info, Console, Sound Inspector,
 * Record Format, Preferences; one window per sound document.
 */
#import "AppController.h"
#import "SoundDocument.h"
#import "SoundView.h"
#import "SoundEngine.h"
#import "SoundFile.h"
#import "ConsolePanel.h"
#import "InspectorPanel.h"
#import "PrefsPanel.h"
#import "RecordFormatPanel.h"
#import "UIUtil.h"
#include <alsa/asoundlib.h>

NSString *RSPrefDisplayMode = @"RSDisplayMode";
NSString *RSPrefBeginZoomedIn = @"RSBeginZoomedIn";
NSString *RSPrefShowTicks = @"RSShowTicks";
NSString *RSPrefShowZeroLine = @"RSShowZeroLine";
NSString *RSPrefShowAmplitude = @"RSShowAmplitude";
NSString *RSPrefMinorTick = @"RSMinorTick";
NSString *RSPrefTickUnits = @"RSTickUnits";
NSString *RSPrefMajorTick = @"RSMajorTick";
NSString *RSPrefAmplitudeSpacing = @"RSAmplitudeSpacing";
NSString *RSPrefOpenAction = @"RSOpenAction";
NSString *RSPrefAutoScroll = @"RSAutoScroll";
NSString *RSRecFormat = @"RSRecFormat";
NSString *RSRecRate = @"RSRecRate";
NSString *RSRecRateIndex = @"RSRecRateIndex";
NSString *RSRecGainL = @"RSRecGainL";
NSString *RSRecGainR = @"RSRecGainR";
NSString *RSRecChannels = @"RSRecChannels";
NSString *RSRecSource = @"RSRecSource";
NSString *RSRecMaxSeconds = @"RSRecMaxSeconds";

static AppController *sharedController = nil;

/* ---------------- Info panel logo ------------------------------------ */

@interface RSLogoView : NSView
@end

@implementation RSLogoView
- (BOOL) isFlipped { return YES; }
- (void) drawRect: (NSRect)r
{
  NSBezierPath *p;
  float s = 20, g = 4;
  [[NSColor whiteColor] set];
  NSRectFill(NSMakeRect(0, 0, s, s));
  [[NSColor blackColor] set];
  NSFrameRect(NSMakeRect(0, 0, s, s));
  p = [NSBezierPath bezierPath];
  [p moveToPoint: NSMakePoint(s + g, 0)];
  [p lineToPoint: NSMakePoint(2 * s + g, s / 2)];
  [p lineToPoint: NSMakePoint(s + g, s)];
  [p closePath];
  [[NSColor whiteColor] set];
  [p fill];
  [[NSColor blackColor] set];
  [p stroke];
  [[NSColor colorWithCalibratedWhite: 0.2 alpha: 1] set];
  NSRectFill(NSMakeRect(0, s + g, s, s));
  p = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(s + g, s + g, s, s)];
  [[NSColor whiteColor] set];
  [p fill];
  [[NSColor blackColor] set];
  [p stroke];
}
@end

/* ---------------- capture source (best effort via ALSA mixer) -------- */

static void setCaptureSource(int source)
{
  snd_mixer_t *m = NULL;
  snd_mixer_elem_t *e;
  const char *want = source == 0 ? "mic" : "line";

  if (snd_mixer_open(&m, 0) < 0)
    return;
  if (snd_mixer_attach(m, "default") < 0
      || snd_mixer_selem_register(m, NULL, NULL) < 0
      || snd_mixer_load(m) < 0)
    {
      snd_mixer_close(m);
      return;
    }
  for (e = snd_mixer_first_elem(m); e; e = snd_mixer_elem_next(e))
    {
      int n, i;
      if (!snd_mixer_selem_is_enumerated(e)
          || !(snd_mixer_selem_is_enum_capture(e)
               || strcasestr(snd_mixer_selem_get_name(e), "source")))
        continue;
      n = snd_mixer_selem_get_enum_items(e);
      for (i = 0; i < n; i++)
        {
          char name[64];
          if (snd_mixer_selem_get_enum_item_name(e, i, sizeof(name), name) == 0
              && strcasestr(name, want))
            {
              snd_mixer_selem_set_enum_item(e, SND_MIXER_SCHN_MONO, i);
              break;
            }
        }
    }
  snd_mixer_close(m);
}

@implementation AppController

+ (void) initialize
{
  NSDictionary *d = [NSDictionary dictionaryWithObjectsAndKeys:
    [NSNumber numberWithInt: RSDisplayMinMax], RSPrefDisplayMode,
    [NSNumber numberWithBool: NO], RSPrefBeginZoomedIn,
    [NSNumber numberWithBool: YES], RSPrefShowTicks,
    [NSNumber numberWithBool: YES], RSPrefShowZeroLine,
    [NSNumber numberWithBool: NO], RSPrefShowAmplitude,
    [NSNumber numberWithDouble: 1000], RSPrefMinorTick,
    [NSNumber numberWithInt: 0], RSPrefTickUnits,
    [NSNumber numberWithInt: 10], RSPrefMajorTick,
    [NSNumber numberWithInt: 16], RSPrefAmplitudeSpacing,
    [NSNumber numberWithInt: 0], RSPrefOpenAction,
    [NSNumber numberWithBool: YES], RSPrefAutoScroll,
    [NSNumber numberWithInt: RSFormatLinear16], RSRecFormat,
    [NSNumber numberWithInt: 44100], RSRecRate,
    [NSNumber numberWithInt: 6], RSRecRateIndex,
    [NSNumber numberWithFloat: 1.0], RSRecGainL,
    [NSNumber numberWithFloat: 1.0], RSRecGainR,
    [NSNumber numberWithInt: 2], RSRecChannels,
    [NSNumber numberWithInt: 0], RSRecSource,
    [NSNumber numberWithDouble: 300], RSRecMaxSeconds,
    nil];
  [[NSUserDefaults standardUserDefaults] registerDefaults: d];
}

+ (AppController *) shared
{
  return sharedController;
}

- (id) init
{
  if ((self = [super init]))
    {
      sharedController = self;
      documents = [NSMutableArray new];
    }
  return self;
}

- (void) dealloc
{
  [documents release];
  [infoPanel release];
  [console release];
  [inspector release];
  [prefs release];
  [recordFormat release];
  [super dealloc];
}

/* ---------------- menus ----------------------------------------------- */

static NSMenuItem *add(NSMenu *m, NSString *title, SEL a, NSString *key)
{
  return [m addItemWithTitle: title action: a keyEquivalent: key ? key : @""];
}

static NSMenu *submenu(NSMenu *parent, NSString *title)
{
  NSMenu *m = [[[NSMenu alloc] initWithTitle: title] autorelease];
  NSMenuItem *it = add(parent, title, NULL, nil);
  [parent setSubmenu: m forItem: it];
  return m;
}

- (void) buildMenus
{
  NSMenu *main = [[[NSMenu alloc] initWithTitle: @"Resound"] autorelease];
  NSMenu *m, *sub;

  m = submenu(main, @"Info");
  add(m, @"Info Panel...", @selector(showInfoPanel:), nil);
  add(m, @"Preferences...", @selector(showPreferences:), nil);

  m = submenu(main, @"Document");
  add(m, @"Open...", @selector(openDocument:), @"o");
  add(m, @"New", @selector(newDocument:), @"n");
  add(m, @"Save", @selector(saveDocument:), @"s");
  add(m, @"Save As...", @selector(saveDocumentAs:), @"S");
  add(m, @"Revert to Saved", @selector(revertDocumentToSaved:), @"u");
  add(m, @"Close", @selector(closeDocument:), @"w");

  m = submenu(main, @"Edit");
  add(m, @"Undo", @selector(undoEdit:), @"z");
  add(m, @"Redo", @selector(redoEdit:), @"Z");
  add(m, @"Cut", @selector(cut:), @"x");
  add(m, @"Copy", @selector(copy:), @"c");
  add(m, @"Paste", @selector(paste:), @"v");
  add(m, @"Delete", @selector(delete:), nil);
  add(m, @"Select All", @selector(selectAll:), @"a");
  add(m, @"Select None", @selector(selectNone:), nil);
  add(m, @"Crop to Selection", @selector(cropToSelection:), @"k");

  m = submenu(main, @"Tools");
  add(m, @"Console...", @selector(showConsole:), @"1");
  add(m, @"Inspector...", @selector(showInspector:), @"3");
  add(m, @"Record Format...", @selector(showRecordFormat:), @"2");
  add(m, @"Play / Stop", @selector(togglePlay:), @"y");
  add(m, @"Record", @selector(record:), @"R");
  sub = submenu(m, @"Zoom");
  add(sub, @"Zoom In", @selector(zoomIn:), @"=");
  add(sub, @"Zoom Out", @selector(zoomOut:), @"-");
  add(sub, @"Zoom to Selection", @selector(zoomToSelection:), @"e");
  add(sub, @"Show Entire Sound", @selector(showEntireSound:), @"0");
  sub = submenu(m, @"Display");
  add(sub, @"Min/Max or Oscilloscopic", @selector(toggleDisplayMode:), nil);
  add(sub, @"Ticks", @selector(toggleTicks:), nil);
  add(sub, @"Zero Line", @selector(toggleZeroLine:), nil);
  add(sub, @"Amplitude", @selector(toggleAmplitude:), nil);

  m = submenu(main, @"Modules");
  add(m, @"Amplify...", @selector(amplify:), nil);
  add(m, @"Normalize", @selector(normalize:), nil);
  add(m, @"Fade In", @selector(fadeIn:), nil);
  add(m, @"Fade Out", @selector(fadeOut:), nil);
  add(m, @"Reverse", @selector(reverse:), nil);
  add(m, @"Invert", @selector(invert:), nil);
  add(m, @"Silence", @selector(silence:), nil);
  add(m, @"Remove DC Offset", @selector(removeDCOffset:), nil);
  add(m, @"Echo...", @selector(echo:), nil);
  add(m, @"Insert Silence...", @selector(insertSilence:), nil);
  add(m, @"Generate Tone...", @selector(generateTone:), nil);
  add(m, @"Change Sampling Rate...", @selector(changeSamplingRate:), nil);
  add(m, @"Mix to Mono", @selector(mixToMono:), nil);
  add(m, @"Make Stereo", @selector(makeStereo:), nil);
  add(m, @"Swap Channels", @selector(swapChannels:), nil);

  m = submenu(main, @"Windows");
  add(m, @"Arrange in Front", @selector(arrangeInFront:), nil);
  add(m, @"Miniaturize Window", @selector(performMiniaturize:), @"m");
  add(m, @"Close Window", @selector(performClose:), @"W");
  [NSApp setWindowsMenu: m];

  add(main, @"Print...", @selector(print:), @"p");
  add(main, @"Page Layout...", @selector(runPageLayout:), @"P");
  m = submenu(main, @"Services");
  [NSApp setServicesMenu: m];
  add(main, @"Hide", @selector(hide:), @"h");
  add(main, @"Quit", @selector(terminate:), @"q");

  [NSApp setMainMenu: main];
}

/* ---------------- application delegate -------------------------------- */

- (void) applicationWillFinishLaunching: (NSNotification *)n
{
  [self buildMenus];
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserver: self selector: @selector(documentChanged:)
             name: RSDocumentChangedNotification object: nil];
  [nc addObserver: self selector: @selector(engineStopped:)
             name: RSEngineDidStopNotification object: nil];
  console = [ConsolePanel new];
  inspector = [InspectorPanel new];
  recordFormat = [RecordFormatPanel new];   /* sets the engine gains */
  [console show];
  if ([documents count] == 0)
    [self showInfoPanel: nil];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)file
{
  return [self openFile: file];
}

- (NSApplicationTerminateReply) applicationShouldTerminate: (NSApplication *)a
{
  NSArray *docs = [[documents copy] autorelease];
  NSUInteger i;
  for (i = 0; i < [docs count]; i++)
    if (![[docs objectAtIndex: i] closeAskingToSave])
      return NSTerminateCancel;
  [[SoundEngine sharedEngine] stop];
  return NSTerminateNow;
}

- (BOOL) validateMenuItem: (id)item
{
  SEL a = [item action];
  int st = [[SoundEngine sharedEngine] state];
  if (sel_isEqual(a, @selector(record:)))
    return st == RSEngineIdle;
  return YES;
}

/* ---------------- documents ------------------------------------------- */

- (SoundDocument *) currentDocument
{
  return current;
}

- (void) setCurrentDocument: (SoundDocument *)d
{
  if (d == current)
    return;
  current = d;
  [console refresh];
  [inspector refresh];
}

- (void) addDocument: (SoundDocument *)d
{
  [documents addObject: d];
}

- (void) removeDocument: (SoundDocument *)d
{
  if (d == current)
    current = nil;
  [[d retain] autorelease];
  [documents removeObject: d];
  [console refresh];
  [inspector refresh];
}

- (NSString *) nextUntitledName
{
  return [NSString stringWithFormat: @"UNTITLED%d.snd", ++untitledCount];
}

- (NSPoint) nextWindowOrigin
{
  NSRect s = [[NSScreen mainScreen] visibleFrame];
  if (cascade.x == 0 || cascade.y < NSMinY(s) + 80)
    cascade = NSMakePoint(NSMinX(s) + 300, NSMaxY(s) - 330);
  else
    cascade = NSMakePoint(cascade.x + 24, cascade.y - 24);
  if (cascade.x > NSMaxX(s) - 640)
    cascade.x = NSMinX(s) + 300;
  return cascade;
}

- (void) presentDocument: (SoundDocument *)d
{
  int action = [[NSUserDefaults standardUserDefaults]
                 integerForKey: RSPrefOpenAction];
  [self addDocument: d];
  [d showWindow];
  [self setCurrentDocument: d];
  if (action == 1)
    [self showInspector: nil];
  else if (action == 2)
    [d playSound: nil];
}

- (void) newDocument: (id)sender
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  SoundDocument *d = [[SoundDocument alloc]
    initWithSamples: nil channels: [u integerForKey: RSRecChannels]
               rate: [u integerForKey: RSRecRate]
             format: [u integerForKey: RSRecFormat]];
  [self presentDocument: d];
  [d release];
}

- (BOOL) openFile: (NSString *)path
{
  NSString *err = nil;
  SoundDocument *d;
  NSUInteger i;

  path = [path stringByStandardizingPath];
  for (i = 0; i < [documents count]; i++)
    if ([[[documents objectAtIndex: i] path] isEqual: path])
      {
        [[[documents objectAtIndex: i] window] makeKeyAndOrderFront: nil];
        return YES;
      }
  d = [[SoundDocument alloc] initWithContentsOfFile: path error: &err];
  if (d == nil)
    {
      NSRunAlertPanel(@"Open", @"Could not open %@:\n%@", @"OK", nil, nil,
                      path, err ? err : @"unknown error");
      return NO;
    }
  [self presentDocument: d];
  [d release];
  return YES;
}

- (void) openDocument: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  NSArray *files;
  NSUInteger i;
  [op setAllowsMultipleSelection: YES];
  [op setTitle: @"Open Sound"];
  if ([op runModalForDirectory: nil file: nil
                         types: RSSoundFileExtensions()] != NSOKButton)
    return;
  files = [op filenames];
  for (i = 0; i < [files count]; i++)
    [self openFile: [files objectAtIndex: i]];
}

/* ---------------- notifications / timer ------------------------------- */

- (void) documentChanged: (NSNotification *)n
{
  if ([n object] == current)
    {
      [inspector refresh];
      [console refresh];
    }
}

/* The meter/playhead timer only runs while playing or recording: constant
 * redrawing while idle can starve key event delivery in the X backend. */
- (void) startTimer
{
  if (timer == nil)
    timer = [[NSTimer scheduledTimerWithTimeInterval: 1.0 / 30
                                              target: self
                                            selector: @selector(tick:)
                                            userInfo: nil
                                             repeats: YES] retain];
}

- (void) stopTimer
{
  [timer invalidate];
  [timer release];
  timer = nil;
}

- (void) tick: (NSTimer *)t
{
  SoundEngine *e = [SoundEngine sharedEngine];
  if ([e state] == RSEnginePlaying)
    [[e owner] updatePlayhead];
  [console refresh];
}

- (void) engineStopped: (NSNotification *)n
{
  SoundEngine *e = [SoundEngine sharedEngine];
  NSData *rec = [e takeRecordedSamples];
  NSUInteger i;

  [self stopTimer];
  for (i = 0; i < [documents count]; i++)
    [(SoundView *)[[documents objectAtIndex: i] view] setPlayhead: -1];
  if ([e lastError])
    {
      NSString *err = [[[e lastError] retain] autorelease];
      [e clearError];
      NSRunAlertPanel(@"Resound", @"%@", @"OK", nil, nil, err);
    }
  if (rec && [rec length] > 0)
    {
      NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
      SoundDocument *d = [[SoundDocument alloc]
        initWithSamples: rec channels: [e recordChannels]
                   rate: [e recordRate]
                 format: [u integerForKey: RSRecFormat]];
      [self presentDocument: d];
      [[d window] setDocumentEdited: YES];
      [d release];
    }
  [console refresh];
}

/* ---------------- transport ------------------------------------------- */

- (void) record: (id)sender
{
  NSUserDefaults *u = [NSUserDefaults standardUserDefaults];
  SoundEngine *e = [SoundEngine sharedEngine];
  double r = [u integerForKey: RSRecRate];
  if ([e state] != RSEngineIdle)
    return;
  setCaptureSource([u integerForKey: RSRecSource]);
  [recordFormat applyGain];
  [e recordWithChannels: [u integerForKey: RSRecChannels] == 2 ? 2 : 1
                   rate: r
              maxFrames: (long)([u doubleForKey: RSRecMaxSeconds] * r)];
  [self startTimer];
  [console show];
}

- (void) startPlayback: (id)sender
{
  [current playSound: sender];
}

- (void) engineStarted
{
  [self startTimer];
  [console refresh];
}

- (void) stopTransport: (id)sender
{
  [[SoundEngine sharedEngine] stop];
}

- (void) pauseTransport: (id)sender
{
  SoundEngine *e = [SoundEngine sharedEngine];
  if ([e state] != RSEngineIdle)
    [e setPaused: ![e isPaused]];
  [console refresh];
}

/* ---------------- panels ---------------------------------------------- */

- (ConsolePanel *) console { return console; }
- (InspectorPanel *) inspector { return inspector; }

- (void) showConsole: (id)sender { [console show]; }
- (void) showInspector: (id)sender { [inspector show]; }
- (void) showRecordFormat: (id)sender { [recordFormat show]; }

- (void) showPreferences: (id)sender
{
  if (prefs == nil)
    prefs = [PrefsPanel new];
  [prefs show];
}

- (void) showInfoPanel: (id)sender
{
  if (infoPanel == nil)
    {
      FlippedView *v;
      NSTextField *t;
      RSLogoView *logo;
      NSMutableAttributedString *title;
      NSFont *big = [NSFont boldSystemFontOfSize: 36];

      infoPanel = RSMakePanel(@"Info", NSMakeSize(460, 330), &v);
      logo = [[RSLogoView alloc] initWithFrame: NSMakeRect(20, 16, 46, 46)];
      [v addSubview: logo];
      [logo release];

      title = [[[NSMutableAttributedString alloc] initWithString: @"Resound "
        attributes: [NSDictionary dictionaryWithObjectsAndKeys:
                        big, NSFontAttributeName,
                        [NSColor blackColor], NSForegroundColorAttributeName,
                        nil]] autorelease];
      [title appendAttributedString:
        [[[NSAttributedString alloc] initWithString: @"2.5"
          attributes: [NSDictionary dictionaryWithObjectsAndKeys:
                         big, NSFontAttributeName,
                         [NSColor colorWithCalibratedRed: 0.1 green: 0.1
                                                    blue: 0.85 alpha: 1],
                         NSForegroundColorAttributeName, nil]] autorelease]];
      t = RSLabel(v, @"", NSMakeRect(80, 14, 360, 50));
      [t setAttributedStringValue: title];

      t = RSLabel(v, @"A Modular Sound Editor", NSMakeRect(20, 84, 420, 20));
      [t setFont: [NSFont systemFontOfSize: 15]];
      t = RSLabel(v, @"GNUstep Edition", NSMakeRect(20, 104, 420, 20));
      [t setFont: [NSFont systemFontOfSize: 15]];

      RSSmallLabel(v,
        @"A recreation of Resound, the NeXTSTEP sound editor originally "
        @"written by Sean Luke (1997), whose code was later donated to the "
        @"MiscKit as the MiscSoundPalette.",
        NSMakeRect(20, 140, 420, 40));
      RSSmallLabel(v,
        @"This version is written from scratch for GNUstep. It reads and "
        @"writes NeXT/Sun .snd/.au, WAVE and AIFF sounds (mu-law, A-law, "
        @"8/16/24/32-bit linear and floating point data) and plays and "
        @"records through ALSA.",
        NSMakeRect(20, 186, 420, 52));
      RSSmallLabel(v,
        @"Click or drag in a sound to select; shift-click extends. Space "
        @"plays or stops. Modules act on the selection, or on the whole "
        @"sound when nothing is selected.",
        NSMakeRect(20, 244, 420, 40));
      RSSmallLabel(v, [NSString stringWithFormat: @"ALSA library %s",
                                snd_asoundlib_version()],
                   NSMakeRect(20, 296, 420, 16));
    }
  [infoPanel center];
  [infoPanel makeKeyAndOrderFront: nil];
}

@end
