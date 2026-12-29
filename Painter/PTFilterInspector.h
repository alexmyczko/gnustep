/* PTFilterInspector - non-modal filter panel: a strip of thumbnail
 * buttons (each filter applied to a sample swatch), parameter controls,
 * live preview on the image, and Apply. */
#import <AppKit/AppKit.h>
#import "PTImage.h"

@class PTDocument;

enum {
  PTFilterInvertID = 0, PTFilterDesaturateID, PTFilterBrightnessID, PTFilterHueID,
  PTFilterPosterizeID, PTFilterThresholdID, PTFilterBlurID, PTFilterSharpenID,
  PTFilterPixelateID, PTFilterOutlineID, PTFilterNoiseID, PTFilterReduceID,
  PTFilterReplaceID, PTFilterCountID
};

NSString *PTFilterName(int f);
/* run filter f with up to 3 integer parameters on a layer region */
void PTRunFilter(int f, const int *params, PTLayer *l, PTRect r);

@interface PTFilterInspector : NSObject
{
  NSPanel *panel;
  NSMatrix *strip;
  NSTextField *title, *scope;
  NSTextField *labels[3], *fields[3];
  NSSlider *sliders[3];
  NSButton *check;
  NSPopUpButton *popup;
  NSButton *previewBox;
  int current;
  int params[3];
  /* live preview state */
  PTDocument *previewDoc;
  NSMutableData *previewBase;
  int previewLayer;
  BOOL applying;
}
+ (PTFilterInspector *) shared;
- (NSPanel *) panel;
- (void) showFilter: (int)f;
- (int) currentFilter;
- (void) apply: (id)sender;
- (void) revertPreview;
- (void) updatePreview;
@end
