/* BLPreferences - Launch / Misc / Undo/Redo / Fonts / Autosave panel */
#import <AppKit/AppKit.h>

extern NSString *BLPreferencesChangedNotification;

@interface BLPreferences : NSObject
{
  NSPanel *panel;
  NSBox *paneBox;
  NSMutableArray *paneButtons;
  NSMutableArray *panes;
  NSFont *pendingFont;
  /* launch */
  NSButton *openToolBox, *openInspector, *createNew;
  NSTextField *startupDoc;
  /* misc */
  NSPopUpButton *paperPopup, *zoomPopup;
  NSButton *showRuler, *pageNumbers;
  /* undo */
  NSButton *undoEnabled;
  NSTextField *undoLevels;
  /* fonts */
  NSTextField *fontSample;
  /* autosave */
  NSButton *autosave;
  NSTextField *autosaveMinutes;
}
+ (BLPreferences *) sharedPreferences;
+ (void) registerDefaults;
- (void) show;
@end
