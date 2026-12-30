/* MPListView — list of heterogeneous items (the sidebar content), drawn with
   standard AppKit cells and system colours; lives inside an NSScrollView. */
#import <AppKit/AppKit.h>

typedef enum {
  MPItemTitle, MPItemSection, MPItemRow, MPItemChips, MPItemActions, MPItemText,
  MPItemImage, MPItemDetail, MPItemRoute, MPItemStep, MPItemNote, MPItemButton,
  MPItemSpacer, MPItemHours, MPItemElevation, MPItemSegments
} MPItemType;

@interface MPItem : NSObject
{
@public
  MPItemType type;
  NSString *title, *subtitle, *detail, *glyph, *accessory, *footer;
  NSColor *color, *textColor;
  NSImage *image;
  NSArray *chips;          /* NSArray of NSDictionary {title, glyph, color(NSColor), filled} */
  id target; SEL action;
  id object;
  int tag, clicked, selectedIndex;
  BOOL selected, link, disabled, closeButton, expanded, destructive, wrapTitle;
  NSData *values;          /* elevation: doubles */
  NSArray *lines;          /* hours: 7 strings */
  CGFloat cachedW, cachedH;
  NSRect frame;
  NSRect hit[12];
  int nhit;
}
+ (MPItem *)type:(MPItemType)t;
+ (MPItem *)title:(NSString *)t subtitle:(NSString *)s;
+ (MPItem *)section:(NSString *)t link:(NSString *)l;
+ (MPItem *)row:(NSString *)t subtitle:(NSString *)s glyph:(NSString *)g color:(NSColor *)c;
+ (MPItem *)note:(NSString *)t;
+ (MPItem *)text:(NSString *)t;
+ (MPItem *)detail:(NSString *)label value:(NSString *)v link:(BOOL)l;
+ (MPItem *)button:(NSString *)t;
+ (MPItem *)spacer:(int)h;
- (MPItem *)target:(id)t action:(SEL)a object:(id)o;
@end

@interface MPListView : NSView
{
  NSMutableArray *items;
  CGFloat contentHeight;
  MPItem *pressed;
  int pressedSub;
  CGFloat laidOutWidth;
}
- (void)setItems:(NSArray *)a;
- (void)setItems:(NSArray *)a keepOffset:(BOOL)keep;
- (NSArray *)items;
- (void)reload;              /* re-layout after items changed */
- (void)scrollToTop;
- (void)scrollItemVisible:(MPItem *)it;
- (CGFloat)contentHeight;
- (void)fitToClip;           /* call after the enclosing scroll view resized */
@end
