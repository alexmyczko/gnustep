/* MPGlyphs — vector icons drawn in code (flipped coordinates) */
#import <AppKit/AppKit.h>

@interface MPGlyphs : NSObject
/* Draw a named glyph inside r (flipped view assumed) with colour c. */
+ (void)draw:(NSString *)name inRect:(NSRect)r color:(NSColor *)c;
/* Coloured circle with white glyph (POI badge) */
+ (void)drawBadge:(NSString *)glyph inRect:(NSRect)r color:(NSColor *)bg;
+ (BOOL)hasGlyph:(NSString *)name;
+ (NSImage *)appIconOfSize:(CGFloat)s;
@end
