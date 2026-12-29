/* BLPanels - Insert Date/Time, Page Number, Header & Footer,
 * Document Layout and Styles panels */
#import <AppKit/AppKit.h>

@interface BLPanels : NSObject
{
  /* date / time */
  NSPanel *datePanel;
  NSMatrix *dateMatrix;
  /* page number */
  NSPanel *numberPanel;
  NSMatrix *numberFormat, *numberKind;
  /* header & footer */
  NSPanel *hfPanel;
  NSTextField *headerField, *footerField;
  NSPopUpButton *headerAlign, *footerAlign;
  NSButton *hfShow, *hfSkipFirst, *hfMirror;
  /* document layout */
  NSPanel *layoutPanel;
  NSPopUpButton *paperPopup, *orientPopup, *unitsPopup;
  NSTextField *paperW, *paperH, *marginL, *marginR, *marginT, *marginB;
  /* styles */
  NSPanel *stylePanel;
  NSTableView *styleTable;
  NSTextField *styleSample, *styleInfo;
}
+ (BLPanels *) sharedPanels;
- (void) showDateTime;
- (void) showPageNumber;
- (void) showHeaderFooter: (BOOL)footer;
- (void) showDocumentLayout;
- (void) showStyles: (BOOL)changeMode;
- (void) refreshForCurrentDocument;
@end

/* units helpers shared with the inspector */
CGFloat BLUnitFactor(void);       /* points per unit */
NSString *BLUnitName(void);
