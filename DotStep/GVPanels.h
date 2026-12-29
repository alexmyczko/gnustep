/* Shared panels: Inspector (navigator + attribute editor), galleries,
   preferences. */

#import <AppKit/AppKit.h>
#import "GVGraphView.h"

@class GVDocument;

@interface GVInspector : NSObject
{
  NSPanel *panel;
  NSTableView *objectTable, *attrTable;
  NSPopUpButton *filterPopup;
  NSTextField *titleField;
  NSComboBox *nameCombo, *valueCombo;
  NSTextField *helpField;
  GVDocument *doc;
  NSMutableArray *objects;
  NSArray *attrKeys;
  GVObject *current;
  BOOL updating;
}
+ (GVInspector *) sharedInspector;
- (void) show;
@end

@interface GVGallery : NSObject <GVGraphViewDelegate>
{
  NSPanel *panel;
  GVGraphView *view;
  NSString *attribute;
  NSTextField *info;
}
+ (void) showShapes;
+ (void) showArrows;
+ (void) showStyles;
+ (void) showColors;
@end

@interface GVPrefs : NSObject
{
  NSPanel *panel;
  NSTextField *binDir, *delay, *fontSize, *dpi, *defArgs;
  NSPopUpButton *engine, *mode;
  NSButton *live;
}
+ (GVPrefs *) sharedPrefs;
- (void) show;
@end
