/* BLFields - special text attachments: page breaks and page-number fields */
#import <AppKit/AppKit.h>

enum { BLNumArabic = 0, BLNumLowerAlpha, BLNumUpperAlpha,
       BLNumLowerRoman, BLNumUpperRoman };
enum { BLFieldCurrentPage = 0, BLFieldFirstPage, BLFieldLastPage,
       BLFieldPageCount };

NSString *BLFormatNumber(NSUInteger n, int format);

/* fills the rest of the page so following text starts a new page */
@interface BLPageBreakCell : NSTextAttachmentCell
@end

/* draws the number of the page it sits on (or first/last/count) */
@interface BLPageNumberCell : NSTextAttachmentCell
{
  int format;
  int kind;
  NSFont *font;
}
- (id) initWithFormat: (int)f kind: (int)k;
@end

NSAttributedString *BLPageBreakString(NSDictionary *attrs);
NSAttributedString *BLPageNumberString(int format, int kind,
                                       NSDictionary *attrs);
/* give attachments loaded from disk / the pasteboard their live cells */
void BLRestoreFieldCells(NSTextStorage *ts);
/* turn form feeds of plain text into page breaks */
void BLConvertFormFeeds(NSTextStorage *ts);
/* plain text of a storage, page breaks as form feeds */
NSString *BLPlainString(NSAttributedString *as);
BOOL BLMarkersVisible(NSView *textView);
