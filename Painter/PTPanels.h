/* PTPanels - Tool Box, Palette and Layers panels */
#import <AppKit/AppKit.h>
#import "PTImage.h"
@class PTDocument;

NSImage *PTToolIcon(int tool);

@interface PTColorWell : NSView      /* FG/BG swatches, GrafX2/GIMP style */
@end

@interface PTToolPalette : NSObject  /* slim icon strip + colour well */
{
  NSPanel *panel;
  NSMatrix *tools;
  PTColorWell *well;
}
+ (PTToolPalette *) shared;
- (NSPanel *) panel;
- (id) well;
- (void) sync;
@end

@interface PTBrushPreview : NSView
@end

@interface PTToolInspector : NSObject
{
  NSPanel *panel;
  NSTextField *title;
  PTBrushPreview *preview;
  PTColorWell *well;
  NSSlider *sizeSlider, *fadeSlider, *opacitySlider, *densitySlider, *tolSlider;
  NSTextField *sizeField, *fadeField, *opacityField, *densityField, *tolField;
  NSPopUpButton *shapePopup;
  NSButton *brushColorBox, *filledBox, *contiguousBox, *mergedBox;
  NSButton *ditherBox, *radialBox, *mirrorXBox, *mirrorYBox;
}
+ (PTToolInspector *) shared;
- (NSPanel *) panel;
- (void) sync;
@end

@interface PTPaletteView : NSView
{
  int cell;
  int rangeStart;   /* shift-click range for Spread */
}
- (int) rangeStart;
@end

@interface PTPalettePanel : NSObject
{
  NSPanel *panel;
  PTPaletteView *view;
  NSPopUpButton *presets;
  NSTextField *info;
}
+ (PTPalettePanel *) shared;
- (NSPanel *) panel;
- (void) sync;
@end

@interface PTLayersPanel : NSObject
{
  NSPanel *panel;
  NSTableView *table;
  NSSlider *opacity;
  NSPopUpButton *mode;
  PTDocument *doc;
}
+ (PTLayersPanel *) shared;
- (NSPanel *) panel;
- (void) sync;
@end
