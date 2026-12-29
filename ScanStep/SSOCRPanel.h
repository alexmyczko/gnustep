/* SSOCRPanel - OCR settings: languages, page segmentation, engine,
 * free Tesseract variables, and "OCR every new page". */
#import <AppKit/AppKit.h>

@interface SSOCRPanel : NSObject
{
  NSPanel *panel;
  NSTableView *table;
  NSTextField *filter, *aptField, *status;
  NSPopUpButton *psm, *oem;
  NSTextView *vars;
  NSButton *autoSwitch;
  NSArray *shown;              /* filtered SSLanguage list */
}
+ (SSOCRPanel *) shared;
- (NSPanel *) panel;
- (void) show: (id)sender;
- (NSDictionary *) settings;   /* for SSOCR */
- (BOOL) autoOCR;
- (void) setAutoOCR: (BOOL)f;
- (void) setLanguages: (NSArray *)codes;
- (NSArray *) languages;
@end
