/* SSOCR - Tesseract (libtesseract C API) recognition.
 *
 * settings dictionary (see SSOCRPanel):
 *   languages  NSArray of codes ("eng", "deu", "script/Latin")
 *   psm        NSNumber page segmentation mode (default 3 = auto)
 *   oem        NSNumber engine mode (default 3 = default)
 *   variables  NSString, "name value" per line (any Tesseract variable)
 */
#import <AppKit/AppKit.h>

@interface SSOCR : NSObject
+ (NSString *) languageString: (NSDictionary *)settings;   /* "eng+deu" */
+ (NSString *) tesseractVersion;

/* synchronous; returns text, hocr, confidence (NSNumber) or nil + *err */
+ (NSDictionary *) recognize: (NSBitmapImageRep *)rep dpi: (int)dpi
                    settings: (NSDictionary *)s error: (NSString **)err;

/* Run over several images on a worker thread.  The target gets
 *   [target action: dict]  on the main thread for every page with keys
 *   index, count, text, hocr, confidence, error, context
 * and once more with done = YES at the end. */
+ (void) recognizeImages: (NSArray *)reps dpis: (NSArray *)dpis
                settings: (NSDictionary *)s
                  target: (id)t action: (SEL)a context: (id)c;
+ (void) cancelAll;

/* synchronous; image + invisible text layer, one page per image.
   jpeg: embed pages as JPEG (smaller) instead of lossless.  nil = ok */
+ (NSString *) writeSearchablePDF: (NSString *)path images: (NSArray *)reps
                             dpis: (NSArray *)dpis title: (NSString *)title
                         settings: (NSDictionary *)s jpeg: (BOOL)jpeg
                         progress: (id)t action: (SEL)a;
@end
