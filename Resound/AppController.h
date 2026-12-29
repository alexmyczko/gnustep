/* AppController - menus, document list, Info panel and shared panels. */
#import <AppKit/AppKit.h>

@class SoundDocument, ConsolePanel, InspectorPanel, PrefsPanel,
       RecordFormatPanel;

/* preference keys */
extern NSString *RSPrefDisplayMode, *RSPrefBeginZoomedIn, *RSPrefShowTicks,
  *RSPrefShowZeroLine, *RSPrefShowAmplitude, *RSPrefMinorTick,
  *RSPrefTickUnits, *RSPrefMajorTick, *RSPrefAmplitudeSpacing,
  *RSPrefOpenAction, *RSPrefAutoScroll;
extern NSString *RSRecFormat, *RSRecRate, *RSRecRateIndex, *RSRecGainL,
  *RSRecGainR, *RSRecChannels, *RSRecSource, *RSRecMaxSeconds;

@interface AppController : NSObject
{
  NSMutableArray *documents;
  SoundDocument *current;           /* not retained */
  NSPanel *infoPanel;
  ConsolePanel *console;
  InspectorPanel *inspector;
  PrefsPanel *prefs;
  RecordFormatPanel *recordFormat;
  NSTimer *timer;
  int untitledCount;
  NSPoint cascade;
}
+ (AppController *) shared;

- (SoundDocument *) currentDocument;
- (void) setCurrentDocument: (SoundDocument *)d;
- (void) addDocument: (SoundDocument *)d;
- (void) removeDocument: (SoundDocument *)d;
- (NSString *) nextUntitledName;
- (NSPoint) nextWindowOrigin;

- (ConsolePanel *) console;
- (InspectorPanel *) inspector;

- (void) newDocument: (id)sender;
- (void) openDocument: (id)sender;
- (BOOL) openFile: (NSString *)path;
- (void) showInfoPanel: (id)sender;
- (void) showPreferences: (id)sender;
- (void) showConsole: (id)sender;
- (void) showInspector: (id)sender;
- (void) showRecordFormat: (id)sender;

/* transport (used by the Console) */
- (void) engineStarted;    /* called after playback/recording starts */
- (void) record: (id)sender;
- (void) startPlayback: (id)sender;
- (void) stopTransport: (id)sender;
- (void) pauseTransport: (id)sender;
@end
