/* BLStyles - named paragraph styles ("Normal", "Heading 1", ...) */
#import <AppKit/AppKit.h>

extern NSString *BLStyleAttributeName;
extern NSString *BLCustomStyleName;

@interface BLStyles : NSObject
+ (NSArray *) styleNames;
+ (NSFont *) serifFontOfSize: (CGFloat)size traits: (NSFontTraitMask)t;
+ (NSFont *) sansFontOfSize: (CGFloat)size traits: (NSFontTraitMask)t;
+ (NSFont *) monoFontOfSize: (CGFloat)size traits: (NSFontTraitMask)t;
+ (NSFont *) defaultFont;
+ (NSDictionary *) attributesForStyle: (NSString *)name;
+ (NSString *) styleNameForAttributes: (NSDictionary *)attrs;
+ (BOOL) isRedefined: (NSString *)name;
+ (void) redefineStyle: (NSString *)name fromAttributes: (NSDictionary *)a;
+ (void) resetStyle: (NSString *)name;
/* re-apply a (changed) style to every paragraph that used it */
+ (void) restyleParagraphsIn: (NSTextView *)tv
                       from: (NSDictionary *)oldAttrs
                         to: (NSString *)name;
+ (void) applyStyle: (NSString *)name toTextView: (NSTextView *)tv;
@end
