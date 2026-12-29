/* BLPagesView - lays a text storage out on a stack of paper pages.
 * Every page holds its own NSTextView / NSTextContainer, all sharing a
 * single NSLayoutManager, so text flows from page to page. */
#import <AppKit/AppKit.h>

extern NSString *BLPagesViewDidPaginateNotification;

@interface BLPagesView : NSView
{
  NSTextStorage *textStorage;
  NSLayoutManager *layoutManager;
  NSMutableArray *textViews;
  NSPrintInfo *printInfo;
  id textDelegate;
  CGFloat zoom;
  BOOL paginating;
  BOOL showRuler;
  BOOL showMarkers;
  NSDictionary *headerFooter;
  NSString *title;
}
- (id) initWithTextStorage: (NSTextStorage *)ts printInfo: (NSPrintInfo *)pi;
- (void) setTextDelegate: (id)d;
- (void) setPrintInfo: (NSPrintInfo *)pi;
- (NSPrintInfo *) printInfo;
- (void) setZoom: (CGFloat)z;
- (CGFloat) zoom;
- (NSUInteger) pageCount;
- (NSArray *) textViews;
- (NSTextView *) firstTextView;
- (NSTextView *) activeTextView;
- (NSRect) pageRect: (NSUInteger)index;
- (NSRect) textRectForPage: (NSUInteger)index;
- (NSUInteger) visiblePage;
- (void) scrollToPage: (NSUInteger)index;
- (void) paginate;
- (void) setNeedsPagination;
- (void) relayout;
- (BOOL) showsMarkers;
- (void) setShowsMarkers: (BOOL)f;
/* keys: Header, Footer (strings with #p #n #d #t), HeaderAlign,
 * FooterAlign (0 left 1 centre 2 right), Show, SkipFirst, Mirror */
- (void) setHeaderFooter: (NSDictionary *)d;
- (void) setTitle: (NSString *)t;
- (NSRange) characterRangeOfPage: (NSUInteger)index;
- (NSUInteger) pageOfCharacter: (NSUInteger)index;
- (void) scrollToCharacterRange: (NSRange)r select: (BOOL)sel;
@end
