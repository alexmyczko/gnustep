/* SSDocument - a multi-page scan document (.scanstep bundle) */
#import <AppKit/AppKit.h>

@class SSPage, SSPageStrip, SSPageView;

@interface SSDocument : NSDocument
{
  NSMutableArray *pages;
  int current;
  NSWindow *window;
  SSPageStrip *strip;
  SSPageView *pageView;
  NSTextView *textView;
  NSSplitView *split;
  NSTextField *pageLabel, *statusLabel;
  NSPopUpButton *zoomPopup;
  NSBitmapImageRep *previewRep;   /* unpaper preview, not committed */
  NSMutableArray *queue;          /* pages waiting for auto unpaper/OCR */
  BOOL busy;                      /* an unpaper or OCR job is running */
  int ocrRunning;
}
- (NSArray *) pages;
- (SSPage *) currentPage;
- (int) currentIndex;
- (void) selectPage: (int)i;
- (NSWindow *) window;
- (SSPageView *) pageView;
- (NSTextView *) textView;
- (BOOL) isBusy;

- (void) addScannedImage: (NSBitmapImageRep *)rep dpi: (int)dpi;
- (void) addPages: (NSArray *)p;
- (void) insertPages: (NSArray *)p at: (int)i;
- (void) movePage: (int)from to: (int)to;

/* menu actions */
- (void) importImage: (id)sender;
- (void) exportDocument: (id)sender;
- (void) deletePage: (id)sender;
- (void) movePageUp: (id)sender;
- (void) movePageDown: (id)sender;
- (void) rotateLeft: (id)sender;
- (void) rotateRight: (id)sender;
- (void) revertPageToOriginal: (id)sender;
- (void) previousPage: (id)sender;
- (void) nextPage: (id)sender;
- (void) unpaperPreview: (id)sender;
- (void) endUnpaperPreview: (id)sender;
- (void) unpaperPage: (id)sender;
- (void) unpaperAllPages: (id)sender;
- (void) ocrPage: (id)sender;
- (void) ocrAllPages: (id)sender;
- (void) copy: (id)sender;
- (void) paste: (id)sender;
@end
