/* SSUnpaper - every option of unpaper(1) 7.x as data, an argv builder,
 * and an asynchronous runner over a batch of page images.
 */
#import <AppKit/AppKit.h>

typedef enum {
  SSUPText,      /* free text, e.g. "10,20" or a size name */
  SSUPNumber,    /* single number */
  SSUPEnum,      /* popup of fixed values ("" = unpaper default) */
  SSUPFlag,      /* option without argument */
  SSUPSheetOff   /* --no-xxx[=sheet-range]: switch + optional range */
} SSUPKind;

@interface SSUPOption : NSObject
{
@public
  NSString *key;       /* long option name without "--" */
  NSString *title;
  SSUPKind kind;
  NSArray *values;     /* SSUPEnum */
  NSString *hint;      /* format / default */
  NSString *help;
  NSString *group;
  BOOL repeatable;     /* several values separated by ';' */
}
- (NSString *) key;
- (NSString *) title;
- (SSUPKind) kind;
- (NSArray *) values;
- (NSString *) hint;
- (NSString *) help;
- (NSString *) group;
- (BOOL) repeatable;
@end

@interface SSUnpaper : NSObject
+ (NSArray *) options;                     /* SSUPOption, man page order */
+ (NSArray *) groups;                      /* (id, title) pairs */
+ (NSArray *) optionsInGroup: (NSString *)g;
+ (NSString *) program;                    /* path or nil */
+ (NSString *) version;
/* settings: key -> NSString ("" = not given); sheet-off ranges are
   stored under "<key>.range" */
+ (NSArray *) argumentsForSettings: (NSDictionary *)s;
+ (NSString *) commandLineForSettings: (NSDictionary *)s;

/* Run unpaper over the images (NSBitmapImageRep) in one batch, so sheet
 * ranges, --input-pages 2 etc. work as on the command line.  The callback
 * gets a dictionary: images (NSArray, possibly a different count),
 * output, status, args, context. */
/* stop the running unpaper (also stopped after SSUnpaperTimeout s, 300) */
+ (void) cancel;
+ (BOOL) isRunning;
+ (void) runOnImages: (NSArray *)images dpi: (int)dpi
            settings: (NSDictionary *)s
              target: (id)t action: (SEL)a context: (id)c;
@end
