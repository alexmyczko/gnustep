/* AppController - GMTMap.app main window: an inspector (tabbed) on the left
   that edits a settings dictionary, a live preview of the rendered map on
   the right, plus Script and Console panels. */
#import <AppKit/AppKit.h>
#import "GMTRunner.h"

@interface AppController : NSObject <GMTRunnerDelegate>
{
  NSWindow *window;
  NSTabView *tabs;
  NSScrollView *previewScroll;
  id imageView;
  NSImage *mapImage;
  NSTextField *statusField;
  NSProgressIndicator *progress;
  NSPopUpButton *zoomPopup;
  NSButton *autoSwitch;

  /* inspector state */
  NSMutableDictionary *settings;
  NSMutableDictionary *controls;       /* settings key -> control */
  NSMutableDictionary *layerControls;  /* layer key -> control */
  NSPopUpButton *presetPopup;
  NSTableView *layerTable, *labelTable;
  NSBox *layerDetail;
  BOOL syncing;

  /* panels */
  NSPanel *scriptPanel;
  NSTextView *scriptView;
  NSTextField *scriptNote;
  NSScrollView *scriptScroll;
  NSButton *scriptRunButton, *scriptRegenButton, *scriptSaveButton;
  BOOL scriptEdited;
  NSPanel *consolePanel;
  NSTextView *consoleView;

  GMTRunner *runner;
  NSTimer *renderTimer;
  NSDate *renderStart;
  NSString *documentPath;
  NSPopUpButton *exportFormatPopup;
}
- (void) settingsChanged;
- (void) scheduleRender;
- (void) render: (id)sender;
- (void) saveDocument: (id)sender;
@end

@interface AppController (Inspector)
- (void) buildInspectorInView: (NSView *)parent frame: (NSRect)frame;
- (void) syncControlsFromSettings;
- (void) readSettingsFromControls;
- (void) updateEnabledState;
- (void) layerDetailChanged: (id)sender;
- (void) tableViewSelectionDidChange: (NSNotification *)n;
@end
