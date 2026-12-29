/* BLDocument - one BunchLetters document and its window */
#import <AppKit/AppKit.h>

@class BLPagesView;

/* cached +[NSPrintInfo sizeForPaperName:] */
NSSize BLPaperSize(NSString *name);

enum { BLParaLineHeight = 0, BLParaIndent, BLParaHanging };

@interface BLDocument : NSDocument
{
  NSTextStorage *textStorage;
  NSDictionary *headerFooter;
  NSWindow *window;
  BLPagesView *pagesView;
  NSScrollView *scrollView;
  NSView *formatBar;
  NSPopUpButton *stylePopup;
  NSPopUpButton *familyPopup;
  NSTextField *sizeField;
  NSMutableArray *alignButtons;
  NSButton *boldButton, *italicButton, *underlineButton;
  NSButton *markersButton;
  NSTextField *pageField;
  NSTextField *pageCountField;
  NSPopUpButton *zoomPopup;
  NSTextField *zoomField;
}
+ (BLDocument *) currentDocument;
- (NSTextStorage *) textStorage;
- (BLPagesView *) pagesView;
- (NSTextView *) textView;
- (NSWindow *) window;
- (void) applyStyleNamed: (NSString *)name;
- (void) setZoom: (CGFloat)z;
- (void) updateStatus;
- (NSDictionary *) headerFooter;
- (void) setHeaderFooter: (NSDictionary *)hf;
- (void) insertAttributedString: (NSAttributedString *)as;
- (void) insertAttachmentImage: (NSImage *)img
                          data: (NSData *)data
                      filename: (NSString *)fname
                ownParagraph: (BOOL)para;
- (void) insertPageBreak;
- (void) modifyParagraphs: (int)op amount: (CGFloat)v;
/* Display menu */
- (BOOL) isRulerVisible;
- (void) toggleRulerVisible;
- (BOOL) isFormattingBarVisible;
- (void) toggleFormattingBar;
- (BOOL) isHeaderFooterVisible;
- (void) toggleHeaderFooter;
- (BOOL) areMarkersVisible;
- (void) toggleMarkers;
/* Go to menu */
- (void) goToCharacter: (NSUInteger)loc;
@end
