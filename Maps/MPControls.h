/* MPControls — map controls built from standard AppKit buttons */
#import <AppKit/AppKit.h>
#import "MPGeo.h"

/* vertical stack of square image buttons (map style, location, zoom) */
@interface MPButtonGroup : NSView
{
  NSMutableArray *buttons;
  id target;
}
- (id)initWithFrame:(NSRect)f target:(id)t;
- (void)addGlyph:(NSString *)g action:(SEL)a tip:(NSString *)tip;
- (void)setActive:(int)i;      /* button i shown pushed in; -1 for none */
- (void)setGlyph:(NSString *)g at:(int)i;
- (NSButton *)buttonAt:(int)i;
+ (CGFloat)buttonSize;
@end

/* plain push button floating over the map ("Search This Area") */
@interface MPPillButton : NSButton
- (id)initWithTitle:(NSString *)t glyph:(NSString *)g target:(id)tg action:(SEL)a;
- (void)setFilled:(BOOL)f;
- (void)sizeToFitTitle;
@end
